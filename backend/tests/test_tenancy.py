"""Phase A tenant-isolation proof.

Every test here tries to reach Barangay B data while authenticated as a
Barangay A actor. Cross-tenant reads must be 404 (existence is never
disclosed), and no client-supplied id, body field, or JWT claim may widen
access.

Fictional data only.
"""

import jwt

from config import Config
from models import AuditLog, DocumentRequest, Notification, User
from services.auth import create_token, hash_password
from tests.factories import (
    closed_barangay,
    default_barangay,
    make_document_type,
    make_resident,
    make_user,
    second_barangay,
)

PASSWORD = "Password123"


# --------------------------------------------------------------------------
# helpers
# --------------------------------------------------------------------------

def _login(client, email, password=PASSWORD):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.json()
    return {"Authorization": f"Bearer {res.json()['data']['token']}"}


def _two_tenants(client, db, tmp_path=None):
    """Barangay A (default) and Barangay B (La Union) with full staff sets."""
    a = default_barangay(db)
    b = second_barangay(db)
    make_resident(db, "a.resident@example.com", PASSWORD, "Ana Reyes", barangay=a)
    make_resident(db, "b.resident@example.com", PASSWORD, "Ben Cruz", barangay=b)
    make_user(db, "a.staff@example.com", PASSWORD, "staff", barangay=a)
    make_user(db, "b.staff@example.com", PASSWORD, "staff", barangay=b)
    make_user(db, "a.admin@example.com", PASSWORD, "admin", barangay=a)
    make_user(db, "b.admin@example.com", PASSWORD, "admin", barangay=b)
    doc_a = make_document_type(db, "Barangay Clearance", barangay=a)
    doc_b = make_document_type(db, "Barangay Clearance", barangay=b)
    headers = {
        "a.resident": _login(client, "a.resident@example.com"),
        "b.resident": _login(client, "b.resident@example.com"),
        "a.staff": _login(client, "a.staff@example.com"),
        "b.staff": _login(client, "b.staff@example.com"),
        "a.admin": _login(client, "a.admin@example.com"),
        "b.admin": _login(client, "b.admin@example.com"),
    }
    return a, b, doc_a, doc_b, headers


def _submit(client, headers, doc_id, purpose="Tenant check", **extra):
    body = {"document_type_id": doc_id, "purpose": purpose, **extra}
    return client.post("/api/requests", headers=headers, json=body)


def _request_row(db, reference_or_id):
    if isinstance(reference_or_id, int):
        return db.get(DocumentRequest, reference_or_id)
    return db.query(DocumentRequest).filter_by(reference_number=reference_or_id).first()


# --------------------------------------------------------------------------
# document-type catalog
# --------------------------------------------------------------------------

def test_document_type_catalog_is_scoped(client, db):
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)

    listed = client.get("/api/document-types", headers=headers["a.resident"])
    assert listed.status_code == 200
    ids = [d["id"] for d in listed.json()["data"]]
    assert ids == [doc_a.id]
    assert doc_b.id not in ids

    other = client.get(f"/api/document-types/{doc_b.id}", headers=headers["a.resident"])
    assert other.status_code == 404

    # The owning barangay still sees it.
    own = client.get(f"/api/document-types/{doc_a.id}", headers=headers["a.staff"])
    assert own.status_code == 200

    # An admin of A cannot edit B's type.
    patched = client.patch(
        f"/api/document-types/{doc_b.id}",
        headers=headers["a.admin"],
        json={"fee_note": "Hijacked"},
    )
    assert patched.status_code == 404
    # Nothing on B's side changed: no new draft, published terms untouched.
    from models import DocumentType, DocumentTypeVersion

    db.expire_all()
    fresh = db.get(DocumentType, doc_b.id)
    assert fresh.published_version.fee_note != "Hijacked"
    assert (
        db.query(DocumentTypeVersion)
        .filter_by(document_type_id=doc_b.id, status="draft")
        .count()
        == 0
    )

    # Both barangays may use the same name (per-tenant uniqueness).
    same = client.post(
        "/api/document-types",
        headers=headers["a.admin"],
        json={"name": "Barangay Clearance"},
    )
    assert same.status_code == 409  # duplicate inside A
    created = client.post(
        "/api/document-types",
        headers=headers["a.admin"],
        json={"name": "Certificate of Residency"},
    )
    assert created.status_code == 201, created.json()
    assert created.json()["data"]["id"] != doc_b.id
    owner = db.get(type(doc_a), created.json()["data"]["id"])
    assert owner.barangay_id == a.id


# --------------------------------------------------------------------------
# resident requests
# --------------------------------------------------------------------------

def test_resident_cannot_reach_other_barangay_requests(client, db, tmp_path):
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)

    created = _submit(client, headers["b.resident"], doc_b.id, "Ben's request")
    assert created.status_code == 201, created.json()
    rid = created.json()["data"]["id"]
    ref = created.json()["data"]["reference_number"]

    # A resident of A cannot guess B's ids: no list, detail, history, cancel.
    assert client.get(f"/api/requests/{rid}", headers=headers["a.resident"]).status_code == 404
    assert (
        client.get(f"/api/requests/{rid}/history", headers=headers["a.resident"]).status_code
        == 404
    )
    assert (
        client.post(f"/api/requests/{rid}/cancel", headers=headers["a.resident"]).status_code
        == 404
    )
    assert (
        client.post(f"/api/requests/{rid}/resubmit", headers=headers["a.resident"]).status_code
        == 404
    )
    # Search by the exact reference number still yields nothing.
    found = client.get(
        "/api/requests", headers=headers["a.resident"], params={"search": ref}
    ).json()["data"]
    assert found["total"] == 0
    # And the foreign document type cannot be selected at all.
    assert _submit(client, headers["a.resident"], doc_b.id).status_code == 404
    assert _submit(client, headers["a.resident"], doc_a.id).status_code == 201


def test_body_supplied_barangay_id_is_ignored(client, db):
    """A client cannot file a request into another barangay."""
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)

    res = _submit(
        client,
        headers["a.resident"],
        doc_a.id,
        "Spoofed tenant",
        barangay_id=b.id,
    )
    assert res.status_code == 201, res.json()
    row = _request_row(db, res.json()["data"]["id"])
    assert row.barangay_id == a.id


def test_attachment_download_is_tenant_scoped(client, db, tmp_path):
    import services.requests as req_svc

    a, b, doc_a, doc_b, headers = _two_tenants(client, db)
    rid = _submit(client, headers["a.resident"], doc_a.id).json()["data"]["id"]

    old = req_svc.upload_dir
    req_svc.upload_dir = lambda: str(tmp_path)
    try:
        uploaded = client.post(
            f"/api/requests/{rid}/attachments",
            headers=headers["a.resident"],
            files={"file": ("id.png", b"\x89PNG\r\n\x1a\n" + b"0" * 20, "image/png")},
        )
        assert uploaded.status_code == 201, uploaded.json()
        aid = uploaded.json()["data"]["id"]

        # Barangay B staff cannot list, fetch, or download the file.
        assert (
            client.get(f"/api/requests/{rid}/attachments", headers=headers["b.staff"]).status_code
            == 404
        )
        assert (
            client.get(
                f"/api/requests/{rid}/attachments/{aid}/download",
                headers=headers["b.staff"],
            ).status_code
            == 404
        )
        # A real attachment id belonging to another request is also 404.
        assert (
            client.get(
                f"/api/requests/{rid}/attachments/{aid}/download",
                headers=headers["a.resident"],
            ).status_code
            == 200
        )
        assert (
            client.get(
                f"/api/requests/{rid}/attachments/{aid + 999}/download",
                headers=headers["a.resident"],
            ).status_code
            == 404
        )
    finally:
        req_svc.upload_dir = old


# --------------------------------------------------------------------------
# staff queue, resident lookup, reports
# --------------------------------------------------------------------------

def test_staff_queue_is_scoped(client, db):
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)
    _submit(client, headers["a.resident"], doc_a.id, "A only")
    _submit(client, headers["b.resident"], doc_b.id, "B only")

    queue_a = client.get("/api/requests", headers=headers["a.staff"]).json()["data"]
    assert queue_a["total"] == 1
    assert queue_a["items"][0]["purpose"] == "A only"
    queue_b = client.get("/api/requests", headers=headers["b.staff"]).json()["data"]
    assert queue_b["total"] == 1
    assert queue_b["items"][0]["purpose"] == "B only"

    # Staff of A cannot open, review, or cancel B's request.
    rid_b = queue_b["items"][0]["id"]
    assert client.get(f"/api/requests/{rid_b}", headers=headers["a.staff"]).status_code == 404
    assert (
        client.patch(
            f"/api/requests/{rid_b}/status",
            headers=headers["a.staff"],
            json={"status": "Under Review"},
        ).status_code
        == 404
    )
    assert (
        client.post(f"/api/requests/{rid_b}/cancel", headers=headers["a.staff"]).status_code
        == 404
    )
    # The owning staff member still can.
    assert (
        client.patch(
            f"/api/requests/{rid_b}/status",
            headers=headers["b.staff"],
            json={"status": "Under Review"},
        ).status_code
        == 200
    )


def test_staff_resident_lookup_is_scoped(client, db):
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)
    ben = db.query(User).filter_by(email="b.resident@example.com").first()

    listed = client.get("/api/staff/residents", headers=headers["a.staff"]).json()["data"]
    emails = [r["email"] for r in listed["items"]]
    assert "a.resident@example.com" in emails
    assert "b.resident@example.com" not in emails

    assert (
        client.get(f"/api/staff/residents/{ben.id}", headers=headers["a.staff"]).status_code
        == 404
    )
    assert (
        client.get(f"/api/staff/residents/{ben.id}", headers=headers["b.staff"]).status_code
        == 200
    )


def test_reports_are_scoped(client, db):
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)
    _submit(client, headers["a.resident"], doc_a.id)
    _submit(client, headers["a.resident"], doc_a.id)
    _submit(client, headers["b.resident"], doc_b.id)

    report_a = client.get("/api/reports/summary", headers=headers["a.staff"]).json()["data"]
    report_b = client.get("/api/reports/summary", headers=headers["b.staff"]).json()["data"]
    assert report_a["received_total"] == 2
    assert report_a["outstanding_now"] == 2
    assert report_a["by_type"] == {"Barangay Clearance": 2}
    assert report_b["received_total"] == 1
    assert report_b["by_type"] == {"Barangay Clearance": 1}


# --------------------------------------------------------------------------
# audit log and notifications
# --------------------------------------------------------------------------

def test_audit_log_is_scoped(client, db):
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)
    # One audit row per tenant, written directly (no route can set a foreign id).
    db.add(
        AuditLog(
            barangay_id=a.id,
            actor_user_id=None,
            action="tenant.a.only",
            details="A",
        )
    )
    db.add(
        AuditLog(
            barangay_id=b.id,
            actor_user_id=None,
            action="tenant.b.only",
            details="B",
        )
    )
    db.commit()

    items = client.get("/api/admin/audit-logs", headers=headers["a.admin"]).json()["data"]["items"]
    actions = [i["action"] for i in items]
    assert "tenant.a.only" in actions
    assert "tenant.b.only" not in actions

    # Filtering by a known B action still returns nothing for A.
    filtered = client.get(
        "/api/admin/audit-logs",
        headers=headers["a.admin"],
        params={"action": "tenant.b.only"},
    ).json()["data"]
    assert filtered["total"] == 0


def test_notifications_are_scoped(client, db):
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)
    ben = db.query(User).filter_by(email="b.resident@example.com").first()
    note = Notification(
        barangay_id=b.id, user_id=ben.id, title="B only", body="secret"
    )
    db.add(note)
    db.commit()

    listed = client.get("/api/notifications", headers=headers["a.resident"]).json()["data"]
    assert all(n["title"] != "B only" for n in listed["items"])
    assert (
        client.patch(
            f"/api/notifications/{note.id}/read", headers=headers["a.resident"]
        ).status_code
        == 404
    )


# --------------------------------------------------------------------------
# admin staff provisioning
# --------------------------------------------------------------------------

def test_admin_cannot_manage_another_barangays_staff(client, db):
    """Admin A cannot list, demote, deactivate, or re-permission B staff."""
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)
    a_staff = db.query(User).filter_by(email="a.staff@example.com").first()
    b_staff = db.query(User).filter_by(email="b.staff@example.com").first()

    listed = client.get("/api/admin/staff", headers=headers["a.admin"]).json()["data"]
    assert all(item["id"] != b_staff.id for item in listed)
    assert any(item["id"] == a_staff.id for item in listed)

    for payload in (
        {"role": "staff"},
        {"is_active": False},
        {"permissions": []},
    ):
        res = client.patch(
            f"/api/admin/staff/{b_staff.id}",
            json=payload,
            headers=headers["a.admin"],
        )
        assert res.status_code == 404, (payload, res.status_code, res.json())

    db.expire_all()
    untouched = db.get(User, b_staff.id)
    assert untouched.is_active is True
    assert untouched.role.name == "staff"
    assert untouched.permissions is None

    # A foreign barangay_id in the body is ignored: provisioning always uses
    # the actor's tenant, never a client-supplied one.
    created = client.post(
        "/api/admin/staff",
        json={
            "email": "new.staff@example.com",
            "password": PASSWORD,
            "role": "staff",
            "barangay_id": b.id,
        },
        headers=headers["a.admin"],
    )
    assert created.status_code == 201, created.json()
    assert created.json()["data"]["barangay_id"] == a.id


# --------------------------------------------------------------------------
# super_admin and unassigned accounts
# --------------------------------------------------------------------------

def test_super_admin_cannot_use_barangay_routes(client, db):
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)
    platform = make_user(db, "platform@example.com", PASSWORD, "super_admin")
    assert platform.barangay_id is None
    ph = _login(client, "platform@example.com")

    blocked = [
        ("get", "/api/document-types"),
        ("get", f"/api/document-types/{doc_a.id}"),
        ("get", "/api/requests"),
        ("get", "/api/staff/residents"),
        ("get", "/api/reports/summary"),
        ("get", "/api/admin/audit-logs"),
        ("get", "/api/admin/staff"),
    ]
    for method, path in blocked:
        res = getattr(client, method)(path, headers=ph)
        assert res.status_code == 403, (path, res.status_code, res.json())

    # Nor can it submit, review, or provision through barangay routes.
    assert _submit(client, ph, doc_a.id).status_code == 403
    assert (
        client.patch(
            f"/api/requests/{1}/status", headers=ph, json={"status": "Under Review"}
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/api/admin/staff",
            headers=ph,
            json={"email": "x@example.com", "password": PASSWORD, "role": "staff"},
        ).status_code
        == 403
    )


def test_account_without_barangay_cannot_act(client, db):
    """A stale/damaged row without a barangay is denied, not silently global."""
    from tests.factories import seed_roles

    roles = seed_roles(db)
    orphan = User(
        email="orphan.staff@example.com",
        password_hash=hash_password(PASSWORD),
        role_id=roles["staff"].id,
        barangay_id=None,
    )
    db.add(orphan)
    db.commit()
    assert orphan.barangay_id is None

    h = _login(client, "orphan.staff@example.com")
    assert client.get("/api/requests", headers=h).status_code == 403
    assert client.get("/api/document-types", headers=h).status_code == 403
    assert client.get("/api/staff/residents", headers=h).status_code == 403


# --------------------------------------------------------------------------
# stale / forged JWT claims
# --------------------------------------------------------------------------

def test_jwt_role_claim_is_not_authority(client, db):
    """Only the database row decides role and barangay."""
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)
    resident = db.query(User).filter_by(email="a.resident@example.com").first()

    forged = jwt.encode(
        {
            "sub": str(resident.id),
            "role": "admin",
            "barangay_id": b.id,
        },
        Config.JWT_SECRET_KEY,
        algorithm="HS256",
    )
    forged_headers = {"Authorization": f"Bearer {forged}"}

    me = client.get("/api/auth/me", headers=forged_headers)
    assert me.status_code == 200
    assert me.json()["data"]["role"] == "resident"
    assert me.json()["data"]["barangay"]["id"] == a.id

    # A forged elevation must not open staff routes.
    assert client.get("/api/staff/residents", headers=forged_headers).status_code == 403
    assert client.get("/api/admin/audit-logs", headers=forged_headers).status_code == 403
    # Nor borrow another barangay's queue.
    other = client.get("/api/requests", headers=forged_headers)
    assert other.status_code == 200  # a resident may list *their own*
    assert other.json()["data"]["total"] == 0


def test_token_role_claim_matches_database_role(client, db):
    a, b, doc_a, doc_b, headers = _two_tenants(client, db)
    staff = db.query(User).filter_by(email="a.staff@example.com").first()
    payload = jwt.decode(
        create_token(staff), Config.JWT_SECRET_KEY, algorithms=["HS256"]
    )
    assert payload["role"] == "staff"
