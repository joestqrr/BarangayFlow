"""Staff-support tests — resident lookup, audit logs, doc-type admin.

Isolated temp DB, fictional data only. Every test re-asserts the core
rule: residents can never reach staff/admin routes (403/404, never data).
"""

from models import AuditLog, DocumentType, User
from tests.factories import make_document_type, make_resident, make_user


def _user(db, email, password, role_name):
    return make_user(db, email, password, role_name)


def _resident(db, email, password, full_name, address="1 Test St."):
    return make_resident(db, email, password, full_name, address=address)


def _login(client, email, password):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.json()
    return res.json()["data"]["token"]


def _auth(client, email, password):
    return {"Authorization": f"Bearer {_login(client, email, password)}"}


def _setup(client, db):
    _resident(db, "maria@example.com", "Password123", "Maria Santos")
    _resident(db, "paolo@example.com", "Password123", "Paolo Reyes")
    _user(db, "staff@example.com", "Staff123!", "staff")
    _user(db, "admin@example.com", "Admin123!", "admin")
    doc = make_document_type(db, "Barangay Clearance")
    return (
        client,
        _auth(client, "maria@example.com", "Password123"),
        _auth(client, "staff@example.com", "Staff123!"),
        _auth(client, "admin@example.com", "Admin123!"),
        doc.id,
    )


def test_resident_lookup_rbac(client, db):
    client, maria, staff, admin, _ = _setup(client, db)
    # Unauthenticated is unauthorized; residents are forbidden (never data).
    assert client.get("/api/staff/residents").status_code == 401
    assert client.get("/api/staff/residents", headers=maria).status_code == 403
    assert client.get("/api/staff/residents/1", headers=maria).status_code == 403

    for headers in (staff, admin):
        res = client.get("/api/staff/residents", headers=headers)
        assert res.status_code == 200, res.json()
        body = res.json()["data"]
        assert body["total"] == 2
        emails = [r["email"] for r in body["items"]]
        assert "maria@example.com" in emails
        assert "staff@example.com" not in emails
        # Permitted fields only — never password hashes.
        assert "password_hash" not in body["items"][0]

    # Search by name and by email.
    found = client.get(
        "/api/staff/residents", headers=staff, params={"search": "paolo"}
    ).json()["data"]
    assert found["total"] == 1
    assert found["items"][0]["full_name"] == "Paolo Reyes"
    found = client.get(
        "/api/staff/residents",
        headers=staff,
        params={"search": "maria@example.com"},
    ).json()["data"]
    assert found["total"] == 1


def test_resident_detail_and_requests(client, db):
    client, maria, staff, admin, doc_id = _setup(client, db)
    me = db.query(User).filter_by(email="maria@example.com").first()
    detail = client.get(f"/api/staff/residents/{me.id}", headers=staff)
    assert detail.status_code == 200, detail.json()
    assert detail.json()["data"]["full_name"] == "Maria Santos"
    assert detail.json()["data"]["requests"] == []

    # After Maria submits, staff see her request summary; she still can't.
    sub = client.post(
        "/api/requests",
        headers=maria,
        json={"document_type_id": doc_id, "purpose": "Employment requirement"},
    )
    assert sub.status_code == 201
    detail = client.get(f"/api/staff/residents/{me.id}", headers=admin)
    data = detail.json()["data"]
    assert data["request_total"] == 1
    assert data["requests"][0]["status"] == "Submitted"

    assert client.get("/api/staff/residents/9999", headers=staff).status_code == 404
    staff_user = db.query(User).filter_by(email="staff@example.com").first()
    assert (
        client.get(f"/api/staff/residents/{staff_user.id}", headers=staff).status_code
        == 404
    )


def test_audit_logs_admin_only(client, db):
    client, maria, staff, admin, _ = _setup(client, db)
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
    assert logs.status_code == 200, logs.json()
    items = logs.json()["data"]["items"]
    assert any(r["action"] == "staff.create" for r in items)
    entry = next(r for r in items if r["action"] == "staff.create")
    assert entry["actor_email"] == "admin@example.com"
    assert db.query(AuditLog).count() >= 1

    filtered = client.get(
        "/api/admin/audit-logs", headers=admin, params={"action": "staff"}
    ).json()["data"]
    assert filtered["total"] >= 1


def test_doc_type_admin_crud(client, db):
    """Creating and editing a type writes a draft; publishing makes it live.

    Phase B replaced v0.1's free-text ``requirements`` with a validated schema
    of attachment slots (plan sections 5.3 and 6.1), so this test now drives
    the draft/publish lifecycle instead of a direct requirements replace.
    """
    client, maria, staff, admin, _ = _setup(client, db)
    payload = {
        "name": "Certificate of Residency",
        "description": "Certifies residency.",
        "schema": {
            "version": 1,
            "fields": [],
            "attachments": [
                {
                    "key": "valid_id",
                    "label": "Valid ID",
                    "required": True,
                    "max_mb": 5,
                    "accept": ["jpg", "png", "pdf"],
                }
            ],
        },
    }
    # Residents and staff cannot manage catalog types.
    assert client.post("/api/document-types", json=payload).status_code == 401
    assert client.post("/api/document-types", json=payload, headers=maria).status_code == 403
    assert client.post("/api/document-types", json=payload, headers=staff).status_code == 403

    created = client.post("/api/document-types", json=payload, headers=admin)
    assert created.status_code == 201, created.json()
    data = created.json()["data"]
    assert data["name"] == "Certificate of Residency"
    assert data["draft"]["schema"]["attachments"][0]["key"] == "valid_id"
    assert data["published"] is None  # a draft is not resident-visible yet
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
        json={"fee_note": "Free"},
        headers=admin,
    )
    assert upd.status_code == 200, upd.json()
    assert upd.json()["data"]["draft"]["fee_note"] == "Free"

    # Publish it, then residents see it.
    pub = client.post(f"/api/admin/document-types/{doc_id}/publish", headers=admin)
    assert pub.status_code == 200, pub.json()
    assert pub.json()["data"]["published"]["version_number"] == 1

    # Deactivated types disappear from the public catalog but stay editable.
    assert (
        client.patch(
            f"/api/document-types/{doc_id}", json={"is_active": False}, headers=admin
        ).status_code
        == 200
    )
    catalog = client.get("/api/document-types", headers=maria).json()["data"]
    assert all(d["name"] != "Certificate of Residency" for d in catalog)
    assert client.get(f"/api/document-types/{doc_id}", headers=maria).status_code == 404

    # Reactivate and change the schema (a new draft, then publish).
    assert (
        client.patch(
            f"/api/document-types/{doc_id}", json={"is_active": True}, headers=admin
        ).status_code
        == 200
    )
    new_schema = {
        "version": 1,
        "fields": [],
        "attachments": [
            {"key": "valid_id", "label": "Valid ID", "required": True,
             "max_mb": 5, "accept": ["jpg", "png"]},
            {"key": "proof_of_stay", "label": "Proof of stay", "required": True,
             "max_mb": 5, "accept": ["jpg", "png", "pdf"]},
        ],
    }
    draft = client.put(
        f"/api/admin/document-types/{doc_id}/draft",
        json={"schema": new_schema},
        headers=admin,
    )
    assert draft.status_code == 200, draft.json()
    assert len(draft.json()["data"]["draft"]["schema"]["attachments"]) == 2
    pub2 = client.post(f"/api/admin/document-types/{doc_id}/publish", headers=admin)
    assert pub2.status_code == 200, pub2.json()
    assert len(pub2.json()["data"]["published"]["schema"]["attachments"]) == 2

    assert (
        client.patch(
            "/api/document-types/9999", json={"fee_note": "x"}, headers=admin
        ).status_code
        == 404
    )
    assert (
        client.patch(
            f"/api/document-types/{doc_id}", json={"name": "  "}, headers=admin
        ).status_code
        == 422
    )
