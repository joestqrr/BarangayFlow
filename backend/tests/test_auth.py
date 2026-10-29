"""Auth + RBAC tests — isolated temp DB, fictional data only."""

from datetime import datetime, timedelta, timezone

import jwt

from config import Config
from models import Role, User
from services.auth import hash_password
from tests.factories import default_barangay, make_user, seed_roles


def _seed_roles(db):
    return seed_roles(db)


def _make_user(db, email, password, role_name, active=True):
    return make_user(db, email, password, role_name, is_active=active)


def _login(client, email, password):
    return client.post(
        "/api/auth/login", json={"email": email, "password": password}
    )


def _headers(token):
    return {"Authorization": f"Bearer {token}"}


def test_register_resident_ok(client, db):
    _seed_roles(db)
    barangay = default_barangay(db)
    res = client.post(
        "/api/auth/register",
        json={
            "email": "new.resident@example.com",
            "password": "Password123",
            "full_name": "New Resident",
            "address": "1 Test St.",
            "contact_number": "09000000000",
            "barangay_id": barangay.id,
        },
    )
    assert res.status_code == 201, res.json()
    body = res.json()["data"]
    assert body["user"]["role"] == "resident"
    assert body["user"]["profile"]["full_name"] == "New Resident"
    assert body["user"]["barangay"]["id"] == barangay.id
    assert body["token"]
    # Stored hash is not the plaintext.
    user = db.query(User).filter_by(email="new.resident@example.com").first()
    assert user.password_hash != "Password123"
    # Phase A: the account is owned by the selected barangay.
    assert user.barangay_id == barangay.id


def test_register_duplicate_and_validation(client, db):
    _seed_roles(db)
    barangay = default_barangay(db)
    payload = {
        "email": "dup@example.com",
        "password": "Password123",
        "full_name": "Dup",
        "address": "Addr",
        "barangay_id": barangay.id,
    }
    assert client.post("/api/auth/register", json=payload).status_code == 201
    assert client.post("/api/auth/register", json=payload).status_code == 409
    weak = dict(payload, email="weak@example.com", password="short")
    assert client.post("/api/auth/register", json=weak).status_code == 422
    bad = dict(payload, email="not-an-email", password="Password123")
    assert client.post("/api/auth/register", json=bad).status_code == 422
    missing = {"email": "x@example.com", "password": "Password123"}
    assert client.post("/api/auth/register", json=missing).status_code == 422


def test_login_ok_and_failures(client, db):
    _make_user(db, "r@example.com", "Password123", "resident")
    _make_user(db, "inactive@example.com", "Password123", "resident", active=False)
    ok = _login(client, "r@example.com", "Password123")
    assert ok.status_code == 200, ok.json()
    assert ok.json()["data"]["token"]
    assert _login(client, "r@example.com", "WrongPass1").status_code == 401
    assert _login(client, "nobody@example.com", "Password123").status_code == 401
    assert _login(client, "inactive@example.com", "Password123").status_code == 403


def test_me_and_update_me(client, db):
    _make_user(db, "me@example.com", "Password123", "resident")
    assert client.get("/api/auth/me").status_code == 401
    assert client.get(
        "/api/auth/me", headers={"Authorization": "Bearer junk"}
    ).status_code == 401

    token = _login(client, "me@example.com", "Password123").json()["data"][
        "token"
    ]
    # Token carries the server-side role used for RBAC.
    payload = jwt.decode(
        token, Config.JWT_SECRET_KEY, algorithms=["HS256"]
    )
    assert payload["role"] == "resident"
    me = client.get("/api/auth/me", headers=_headers(token))
    assert me.status_code == 200
    assert me.json()["data"]["email"] == "me@example.com"

    upd = client.put(
        "/api/auth/me",
        headers=_headers(token),
        json={"address": "99 New St.", "contact_number": "09110000000"},
    )
    assert upd.status_code == 200, upd.json()
    assert upd.json()["data"]["profile"]["address"] == "99 New St."
    bad = client.put(
        "/api/auth/me", headers=_headers(token), json={"full_name": "  "}
    )
    assert bad.status_code == 422


def test_expired_token_rejected(client, db):
    roles = _seed_roles(db)
    user = User(
        email="exp@example.com",
        password_hash=hash_password("Password123"),
        role_id=roles["resident"].id,
        barangay_id=default_barangay(db).id,
    )
    db.add(user)
    db.commit()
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
    res = client.get("/api/auth/me", headers=_headers(token))
    assert res.status_code == 401


def test_admin_staff_provisioning_rbac(client, db):
    _make_user(db, "admin@example.com", "Admin123!", "admin")
    _make_user(db, "staff@example.com", "Staff123!", "staff")
    _make_user(db, "res@example.com", "Password123", "resident")
    admin_t = _login(client, "admin@example.com", "Admin123!").json()[
        "data"
    ]["token"]
    staff_t = _login(client, "staff@example.com", "Staff123!").json()[
        "data"
    ]["token"]
    res_t = _login(client, "res@example.com", "Password123").json()[
        "data"
    ]["token"]

    payload = {
        "email": "new.staff@example.com",
        "password": "Staff123!",
        "role": "staff",
    }
    # Phase A: provisioning always lands in the admin's barangay.
    admin_row = db.query(User).filter_by(email="admin@example.com").first()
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
    assert created.status_code == 201, created.json()
    assert created.json()["data"]["barangay_id"] == admin_row.barangay_id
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
    emails = [u["email"] for u in listed.json()["data"]]
    assert "new.staff@example.com" in emails
    # Resident cannot list staff.
    assert (
        client.get("/api/admin/staff", headers=_headers(res_t)).status_code == 403
    )
    # Provisioning writes an audit log.
    from models import AuditLog

    assert db.query(AuditLog).filter_by(action="staff.create").count() >= 1
