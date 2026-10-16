"""Phase 9 hardening tests — rate limits, headers, body cap, staff mgmt."""

from extensions import db
from models import AuditLog, Role, User
from services.auth import hash_password
from services.rate_limit import reset_limiter


def _seed_roles():
    roles = {}
    for name in ("resident", "staff", "admin"):
        role = Role.query.filter_by(name=name).first()
        if role is None:
            role = Role(name=name, description="test")
            db.session.add(role)
            db.session.flush()
        roles[name] = role
    return roles


def _user(email, password, role_name, active=True):
    roles = _seed_roles()
    user = User(
        email=email,
        password_hash=hash_password(password),
        role_id=roles[role_name].id,
        is_active=active,
    )
    db.session.add(user)
    db.session.commit()
    return user


def _login(client, email, password):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.get_json()
    return {"Authorization": f"Bearer {res.get_json()['data']['token']}"}


def _setup(app_ctx):
    _user("res@example.com", "Password123", "resident")
    _user("staff@example.com", "Staff123!", "staff")
    _user("admin@example.com", "Admin123!", "admin")
    client = app_ctx.test_client()
    return (
        client,
        _login(client, "res@example.com", "Password123"),
        _login(client, "staff@example.com", "Staff123!"),
        _login(client, "admin@example.com", "Admin123!"),
    )


def test_auth_rate_limit(app_ctx):
    client, _, _, _ = _setup(app_ctx)
    app_ctx.config["RATELIMIT_AUTH_PER_MINUTE"] = 2
    reset_limiter()
    bad = {"email": "nobody@example.com", "password": "WrongPass1"}
    assert client.post("/api/auth/login", json=bad).status_code == 401
    assert client.post("/api/auth/login", json=bad).status_code == 401
    limited = client.post("/api/auth/login", json=bad)
    assert limited.status_code == 429
    assert limited.get_json()["success"] is False
    # Counter reset restores access (and other scopes are independent).
    reset_limiter()
    assert client.post("/api/auth/login", json=bad).status_code == 401
    app_ctx.config["RATELIMIT_AUTH_PER_MINUTE"] = 30


def test_security_headers_and_body_cap(app_ctx):
    client, res_h, _, _ = _setup(app_ctx)
    res = client.get("/api/health")
    assert res.headers.get("X-Content-Type-Options") == "nosniff"
    assert res.headers.get("X-Frame-Options") == "DENY"
    assert res.headers.get("Referrer-Policy") == "no-referrer"

    app_ctx.config["MAX_CONTENT_LENGTH"] = 100
    big = client.post(
        "/api/requests",
        headers=res_h,
        json={"document_type_id": 1, "purpose": "x" * 500},
    )
    assert big.status_code == 413
    assert big.get_json()["success"] is False


def test_staff_update_guards(app_ctx):
    client, res_h, staff_h, admin_h = _setup(app_ctx)
    staff = User.query.filter_by(email="staff@example.com").first()
    admin = User.query.filter_by(email="admin@example.com").first()
    resident = User.query.filter_by(email="res@example.com").first()

    # Callers: residents and staff are forbidden, anonymous unauthorized.
    assert (
        client.patch(
            f"/api/admin/staff/{staff.id}", json={"role": "admin"}, headers=res_h
        ).status_code
        == 403
    )
    assert (
        client.patch(
            f"/api/admin/staff/{staff.id}", json={"role": "admin"}, headers=staff_h
        ).status_code
        == 403
    )
    assert client.patch(f"/api/admin/staff/{staff.id}").status_code == 401

    # Residents are never managed here, even by admins.
    assert (
        client.patch(
            f"/api/admin/staff/{resident.id}", json={"role": "staff"}, headers=admin_h
        ).status_code
        == 404
    )
    assert client.patch("/api/admin/staff/9999", json={"role": "staff"},
                        headers=admin_h).status_code == 404

    # Validation.
    assert (
        client.patch(f"/api/admin/staff/{staff.id}", json={}, headers=admin_h).status_code
        == 422
    )
    assert (
        client.patch(
            f"/api/admin/staff/{staff.id}", json={"role": "super"}, headers=admin_h
        ).status_code
        == 422
    )

    # Self-guards: cannot change own role or deactivate self.
    assert (
        client.patch(
            f"/api/admin/staff/{admin.id}", json={"role": "staff"}, headers=admin_h
        ).status_code
        == 422
    )
    assert (
        client.patch(
            f"/api/admin/staff/{admin.id}", json={"is_active": False}, headers=admin_h
        ).status_code
        == 422
    )

    # Promote then deactivate the staff account.
    promo = client.patch(
        f"/api/admin/staff/{staff.id}", json={"role": "admin"}, headers=admin_h
    )
    assert promo.status_code == 200, promo.get_json()
    assert promo.get_json()["data"]["role"] == "admin"
    off = client.patch(
        f"/api/admin/staff/{staff.id}", json={"is_active": False}, headers=admin_h
    )
    assert off.status_code == 200
    assert off.get_json()["data"]["is_active"] is False
    assert (
        client.post(
            "/api/auth/login",
            json={"email": "staff@example.com", "password": "Staff123!"},
        ).status_code
        == 403
    )
    on = client.patch(
        f"/api/admin/staff/{staff.id}",
        json={"is_active": True, "role": "staff"},
        headers=admin_h,
    )
    assert on.status_code == 200
    assert AuditLog.query.filter_by(action="staff.update").count() >= 2


def test_admin_settings_readout(app_ctx):
    client, res_h, staff_h, admin_h = _setup(app_ctx)
    assert client.get("/api/admin/settings").status_code == 401
    assert client.get("/api/admin/settings", headers=res_h).status_code == 403
    assert client.get("/api/admin/settings", headers=staff_h).status_code == 403

    res = client.get("/api/admin/settings", headers=admin_h)
    assert res.status_code == 200, res.get_json()
    data = res.get_json()["data"]
    assert set(data) == {
        "max_upload_mb",
        "jwt_expires_hours",
        "cors_origins",
        "flask_env",
        "rate_limit_auth_per_minute",
    }
    assert "secret" not in res.get_data(as_text=True).lower()
