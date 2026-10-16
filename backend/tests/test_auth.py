"""Phase 4 auth + RBAC tests — isolated temp DB, fictional data only."""

from datetime import datetime, timedelta, timezone

import jwt

from config import Config
from extensions import db
from models import Role, User
from services.auth import hash_password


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


def _make_user(email, password, role_name, active=True):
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
    return client.post(
        "/api/auth/login", json={"email": email, "password": password}
    )


def _headers(token):
    return {"Authorization": f"Bearer {token}"}


def test_register_resident_ok(app_ctx):
    _seed_roles()
    client = app_ctx.test_client()
    res = client.post(
        "/api/auth/register",
        json={
            "email": "new.resident@example.com",
            "password": "Password123",
            "full_name": "New Resident",
            "address": "1 Test St.",
            "contact_number": "09000000000",
        },
    )
    assert res.status_code == 201, res.get_json()
    body = res.get_json()["data"]
    assert body["user"]["role"] == "resident"
    assert body["user"]["profile"]["full_name"] == "New Resident"
    assert body["token"]
    # Stored hash is not the plaintext.
    user = User.query.filter_by(email="new.resident@example.com").first()
    assert user.password_hash != "Password123"


def test_register_duplicate_and_validation(app_ctx):
    _seed_roles()
    client = app_ctx.test_client()
    payload = {
        "email": "dup@example.com",
        "password": "Password123",
        "full_name": "Dup",
        "address": "Addr",
    }
    assert client.post("/api/auth/register", json=payload).status_code == 201
    assert client.post("/api/auth/register", json=payload).status_code == 409
    weak = dict(payload, email="weak@example.com", password="short")
    assert client.post("/api/auth/register", json=weak).status_code == 422
    bad = dict(payload, email="not-an-email", password="Password123")
    assert client.post("/api/auth/register", json=bad).status_code == 422
    missing = {"email": "x@example.com", "password": "Password123"}
    assert client.post("/api/auth/register", json=missing).status_code == 422


def test_login_ok_and_failures(app_ctx):
    _make_user("r@example.com", "Password123", "resident")
    _make_user("inactive@example.com", "Password123", "resident", active=False)
    client = app_ctx.test_client()
    ok = _login(client, "r@example.com", "Password123")
    assert ok.status_code == 200, ok.get_json()
    assert ok.get_json()["data"]["token"]
    assert _login(client, "r@example.com", "WrongPass1").status_code == 401
    assert _login(client, "nobody@example.com", "Password123").status_code == 401
    assert _login(client, "inactive@example.com", "Password123").status_code == 403


def test_me_and_update_me(app_ctx):
    _make_user("me@example.com", "Password123", "resident")
    client = app_ctx.test_client()
    assert client.get("/api/auth/me").status_code == 401
    assert client.get(
        "/api/auth/me", headers={"Authorization": "Bearer junk"}
    ).status_code == 401

    token = _login(client, "me@example.com", "Password123").get_json()["data"][
        "token"
    ]
    # Token carries the server-side role used for RBAC.
    payload = jwt.decode(
        token, Config.JWT_SECRET_KEY, algorithms=["HS256"]
    )
    assert payload["role"] == "resident"
    me = client.get("/api/auth/me", headers=_headers(token))
    assert me.status_code == 200
    assert me.get_json()["data"]["email"] == "me@example.com"

    upd = client.put(
        "/api/auth/me",
        headers=_headers(token),
        json={"address": "99 New St.", "contact_number": "09110000000"},
    )
    assert upd.status_code == 200, upd.get_json()
    assert upd.get_json()["data"]["profile"]["address"] == "99 New St."
    bad = client.put(
        "/api/auth/me", headers=_headers(token), json={"full_name": "  "}
    )
    assert bad.status_code == 422


def test_expired_token_rejected(app_ctx):
    roles = _seed_roles()
    user = User(
        email="exp@example.com",
        password_hash=hash_password("Password123"),
        role_id=roles["resident"].id,
    )
    db.session.add(user)
    db.session.commit()
    now = datetime.now(timezone.utc)
    token = jwt.encode(
        {
            "sub": str(user.id),
            "role": "resident",
            "iat": now - timedelta(hours=2),
            "exp": now - timedelta(hours=1),
        },
        Config.JWT_SECRET_KEY,
        algorithm="HS256",
    )
    client = app_ctx.test_client()
    res = client.get("/api/auth/me", headers=_headers(token))
    assert res.status_code == 401


def test_admin_staff_provisioning_rbac(app_ctx):
    _make_user("admin@example.com", "Admin123!", "admin")
    _make_user("staff@example.com", "Staff123!", "staff")
    _make_user("res@example.com", "Password123", "resident")
    client = app_ctx.test_client()
    admin_t = _login(client, "admin@example.com", "Admin123!").get_json()[
        "data"
    ]["token"]
    staff_t = _login(client, "staff@example.com", "Staff123!").get_json()[
        "data"
    ]["token"]
    res_t = _login(client, "res@example.com", "Password123").get_json()[
        "data"
    ]["token"]

    payload = {
        "email": "new.staff@example.com",
        "password": "Staff123!",
        "role": "staff",
    }
    # Resident and staff are forbidden; unauthenticated is unauthorized.
    assert (
        client.post("/api/admin/staff", json=payload, headers=_headers(res_t)).status_code
        == 403
    )
    assert (
        client.post("/api/admin/staff", json=payload, headers=_headers(staff_t)).status_code
        == 403
    )
    assert client.post("/api/admin/staff", json=payload).status_code == 401

    created = client.post(
        "/api/admin/staff", json=payload, headers=_headers(admin_t)
    )
    assert created.status_code == 201, created.get_json()
    # New staff can sign in.
    assert (
        _login(client, "new.staff@example.com", "Staff123!").status_code == 200
    )
    # Invalid role rejected; duplicate rejected.
    bad_role = dict(payload, email="other@example.com", role="resident")
    assert (
        client.post(
            "/api/admin/staff", json=bad_role, headers=_headers(admin_t)
        ).status_code
        == 422
    )
    assert (
        client.post("/api/admin/staff", json=payload, headers=_headers(admin_t)).status_code
        == 409
    )
    # Admin can list provisioned staff.
    listed = client.get("/api/admin/staff", headers=_headers(admin_t))
    assert listed.status_code == 200
    emails = [u["email"] for u in listed.get_json()["data"]]
    assert "new.staff@example.com" in emails
    # Resident cannot list staff.
    assert (
        client.get("/api/admin/staff", headers=_headers(res_t)).status_code == 403
    )
    # Provisioning writes an audit log.
    from models import AuditLog

    assert AuditLog.query.filter_by(action="staff.create").count() >= 1
