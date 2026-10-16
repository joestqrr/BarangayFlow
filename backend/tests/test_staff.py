"""Phase 7 staff-support tests — resident lookup, audit logs, doc-type admin.

Isolated temp DB, fictional data only. Every test re-asserts the core
rule: residents can never reach staff/admin routes (403/404, never data).
"""

from extensions import db
from models import AuditLog, DocumentType, ResidentProfile, Role, User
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


def _user(email, password, role_name):
    roles = _seed_roles()
    user = User(
        email=email, password_hash=hash_password(password), role_id=roles[role_name].id
    )
    db.session.add(user)
    db.session.commit()
    return user


def _resident(email, password, full_name, address="1 Test St."):
    user = _user(email, password, "resident")
    db.session.add(
        ResidentProfile(user_id=user.id, full_name=full_name, address=address)
    )
    db.session.commit()
    return user


def _login(client, email, password):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.get_json()
    return res.get_json()["data"]["token"]


def _auth(client, email, password):
    return {"Authorization": f"Bearer {_login(client, email, password)}"}


def _setup(app_ctx):
    _resident("maria@example.com", "Password123", "Maria Santos")
    _resident("paolo@example.com", "Password123", "Paolo Reyes")
    _user("staff@example.com", "Staff123!", "staff")
    _user("admin@example.com", "Admin123!", "admin")
    doc = DocumentType(name="Barangay Clearance")
    db.session.add(doc)
    db.session.commit()
    client = app_ctx.test_client()
    return (
        client,
        _auth(client, "maria@example.com", "Password123"),
        _auth(client, "staff@example.com", "Staff123!"),
        _auth(client, "admin@example.com", "Admin123!"),
        doc.id,
    )


def test_resident_lookup_rbac(app_ctx):
    client, maria, staff, admin, _ = _setup(app_ctx)
    # Unauthenticated is unauthorized; residents are forbidden (never data).
    assert client.get("/api/staff/residents").status_code == 401
    assert client.get("/api/staff/residents", headers=maria).status_code == 403
    assert client.get("/api/staff/residents/1", headers=maria).status_code == 403

    for headers in (staff, admin):
        res = client.get("/api/staff/residents", headers=headers)
        assert res.status_code == 200, res.get_json()
        body = res.get_json()["data"]
        assert body["total"] == 2
        emails = [r["email"] for r in body["items"]]
        assert "maria@example.com" in emails
        assert "staff@example.com" not in emails
        # Permitted fields only — never password hashes.
        assert "password_hash" not in body["items"][0]

    # Search by name and by email.
    found = client.get(
        "/api/staff/residents", headers=staff, query_string={"search": "paolo"}
    ).get_json()["data"]
    assert found["total"] == 1
    assert found["items"][0]["full_name"] == "Paolo Reyes"
    found = client.get(
        "/api/staff/residents",
        headers=staff,
        query_string={"search": "maria@example.com"},
    ).get_json()["data"]
    assert found["total"] == 1


def test_resident_detail_and_requests(app_ctx):
    client, maria, staff, admin, doc_id = _setup(app_ctx)
    me = User.query.filter_by(email="maria@example.com").first()
    detail = client.get(f"/api/staff/residents/{me.id}", headers=staff)
    assert detail.status_code == 200, detail.get_json()
    assert detail.get_json()["data"]["full_name"] == "Maria Santos"
    assert detail.get_json()["data"]["requests"] == []

    # After Maria submits, staff see her request summary; she still can't.
    sub = client.post(
        "/api/requests",
        headers=maria,
        json={"document_type_id": doc_id, "purpose": "Employment requirement"},
    )
    assert sub.status_code == 201
    detail = client.get(f"/api/staff/residents/{me.id}", headers=admin)
    data = detail.get_json()["data"]
    assert data["request_total"] == 1
    assert data["requests"][0]["status"] == "Submitted"

    assert client.get("/api/staff/residents/9999", headers=staff).status_code == 404
    staff_user = User.query.filter_by(email="staff@example.com").first()
    assert (
        client.get(f"/api/staff/residents/{staff_user.id}", headers=staff).status_code
        == 404
    )


def test_audit_logs_admin_only(app_ctx):
    client, maria, staff, admin, _ = _setup(app_ctx)
    assert client.get("/api/admin/audit-logs").status_code == 401
    assert client.get("/api/admin/audit-logs", headers=maria).status_code == 403
    assert client.get("/api/admin/audit-logs", headers=staff).status_code == 403

    # Writes exist first: provision a staff account, then read it back.
    created = client.post(
        "/api/admin/staff",
        headers=admin,
        json={"email": "new.staff@example.com", "password": "Staff123!"},
    )
    assert created.status_code == 201
    logs = client.get("/api/admin/audit-logs", headers=admin)
    assert logs.status_code == 200, logs.get_json()
    items = logs.get_json()["data"]["items"]
    assert any(r["action"] == "staff.create" for r in items)
    entry = next(r for r in items if r["action"] == "staff.create")
    assert entry["actor_email"] == "admin@example.com"
    assert AuditLog.query.count() >= 1

    filtered = client.get(
        "/api/admin/audit-logs", headers=admin, query_string={"action": "staff"}
    ).get_json()["data"]
    assert filtered["total"] >= 1


def test_doc_type_admin_crud(app_ctx):
    client, maria, staff, admin, _ = _setup(app_ctx)
    payload = {
        "name": "Certificate of Residency",
        "description": "Certifies residency.",
        "requirements": [{"label": "Valid ID", "detail": "Photo copy"}],
    }
    # Residents and staff cannot manage catalog types.
    assert client.post("/api/document-types", json=payload).status_code == 401
    assert client.post("/api/document-types", json=payload, headers=maria).status_code == 403
    assert client.post("/api/document-types", json=payload, headers=staff).status_code == 403

    created = client.post("/api/document-types", json=payload, headers=admin)
    assert created.status_code == 201, created.get_json()
    data = created.get_json()["data"]
    assert data["name"] == "Certificate of Residency"
    assert len(data["requirements"]) == 1
    doc_id = data["id"]
    # Duplicate names rejected.
    assert (
        client.post("/api/document-types", json=payload, headers=admin).status_code
        == 409
    )

    # Staff/resident patch attempts are forbidden too.
    assert (
        client.patch(
            f"/api/document-types/{doc_id}",
            json={"fee_note": "Free"},
            headers=staff,
        ).status_code
        == 403
    )
    upd = client.patch(
        f"/api/document-types/{doc_id}",
        json={"fee_note": "Free", "is_active": False},
        headers=admin,
    )
    assert upd.status_code == 200, upd.get_json()
    assert upd.get_json()["data"]["fee_note"] == "Free"

    # Deactivated types disappear from the public catalog but stay editable.
    catalog = client.get("/api/document-types", headers=maria).get_json()["data"]
    assert all(d["name"] != "Certificate of Residency" for d in catalog)
    assert client.get(f"/api/document-types/{doc_id}", headers=maria).status_code == 404

    # Reactivate + replace requirements.
    upd = client.patch(
        f"/api/document-types/{doc_id}",
        json={
            "is_active": True,
            "requirements": [{"label": "Valid ID"}, {"label": "Proof of stay"}],
        },
        headers=admin,
    )
    assert upd.status_code == 200
    assert len(upd.get_json()["data"]["requirements"]) == 2
    assert (
        client.patch(
            f"/api/document-types/9999", json={"fee_note": "x"}, headers=admin
        ).status_code
        == 404
    )
    assert (
        client.patch(
            f"/api/document-types/{doc_id}", json={"name": "  "}, headers=admin
        ).status_code
        == 422
    )
