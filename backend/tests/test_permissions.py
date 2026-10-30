"""Phase A permission checks.

Roles only provide defaults; the backend checks permission keys. A staff
member is not automatically allowed to verify IDs, publish configuration, or
manage staff. Fictional data only.
"""

from models import User
from tests.factories import default_barangay, make_document_type, make_user

PASSWORD = "Password123"


def _login(client, email, password=PASSWORD):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.json()
    return {"Authorization": f"Bearer {res.json()['data']['token']}"}


def _setup(client, db):
    barangay = default_barangay(db)
    make_user(db, "staff@example.com", PASSWORD, "staff", barangay=barangay)
    make_user(db, "admin@example.com", PASSWORD, "admin", barangay=barangay)
    # A staff member explicitly stripped of every permission.
    make_user(
        db,
        "limited.staff@example.com",
        PASSWORD,
        "staff",
        barangay=barangay,
        permissions=[],
    )
    # A staff member given only the review permission.
    make_user(
        db,
        "reviewer.staff@example.com",
        PASSWORD,
        "staff",
        barangay=barangay,
        permissions=["requests.review"],
    )
    return barangay, {
        "staff": _login(client, "staff@example.com"),
        "admin": _login(client, "admin@example.com"),
        "limited": _login(client, "limited.staff@example.com"),
        "reviewer": _login(client, "reviewer.staff@example.com"),
    }


def test_staff_default_permissions_cover_queue_not_configuration(client, db):
    barangay, h = _setup(client, db)
    assert client.get("/api/requests", headers=h["staff"]).status_code == 200
    assert client.get("/api/staff/residents", headers=h["staff"]).status_code == 200

    # Staff cannot edit the catalog, read audit logs, or manage staff.
    assert (
        client.post(
            "/api/document-types",
            headers=h["staff"],
            json={"name": "Sneaky Type"},
        ).status_code
        == 403
    )
    assert client.get("/api/admin/audit-logs", headers=h["staff"]).status_code == 403
    assert client.get("/api/admin/staff", headers=h["staff"]).status_code == 403
    assert client.get("/api/admin/settings", headers=h["staff"]).status_code == 403

    # Admin holds every barangay permission by default.
    assert (
        client.post(
            "/api/document-types", headers=h["admin"], json={"name": "Admin Type"}
        ).status_code
        == 201
    )
    assert client.get("/api/admin/audit-logs", headers=h["admin"]).status_code == 200
    assert client.get("/api/admin/settings", headers=h["admin"]).status_code == 200


def test_explicit_permission_list_revokes_staff_capabilities(client, db):
    barangay, h = _setup(client, db)
    assert client.get("/api/requests", headers=h["limited"]).status_code == 403
    assert client.get("/api/staff/residents", headers=h["limited"]).status_code == 403
    assert client.get("/api/reports/summary", headers=h["limited"]).status_code == 403
    # Reading the shared catalog is not permission-gated.
    assert client.get("/api/document-types", headers=h["limited"]).status_code == 200


def test_review_only_staff_cannot_decide(client, db):
    barangay, h = _setup(client, db)
    make_user(db, "resident@example.com", PASSWORD, "resident", barangay=barangay)
    doc = make_document_type(db, "Barangay Clearance", barangay=barangay)
    resident_h = _login(client, "resident@example.com")
    rid = client.post(
        "/api/requests",
        headers=resident_h,
        json={"document_type_id": doc.id, "purpose": "Permission check"},
    ).json()["data"]["id"]

    # Can review (see the queue and the detail)...
    assert client.get("/api/requests", headers=h["reviewer"]).status_code == 200
    assert client.get(f"/api/requests/{rid}", headers=h["reviewer"]).status_code == 200
    # ...but not decide.
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=h["reviewer"],
        json={"status": "Under Review"},
    )
    assert res.status_code == 403

    # A staff member with the default set can decide.
    assert (
        client.patch(
            f"/api/requests/{rid}/status",
            headers=h["staff"],
            json={"status": "Under Review"},
        ).status_code
        == 200
    )


def test_staff_permission_grants_are_validated(client, db):
    barangay, h = _setup(client, db)
    staff = db.query(User).filter_by(email="staff@example.com").first()

    # Unknown key rejected.
    assert (
        client.patch(
            f"/api/admin/staff/{staff.id}",
            headers=h["admin"],
            json={"permissions": ["catalog.publish", "not.a.permission"]},
        ).status_code
        == 422
    )
    # Not a list rejected.
    assert (
        client.patch(
            f"/api/admin/staff/{staff.id}",
            headers=h["admin"],
            json={"permissions": "catalog.edit"},
        ).status_code
        == 422
    )
    # A valid grant is stored and shows up in the staff listing.
    ok = client.patch(
        f"/api/admin/staff/{staff.id}",
        headers=h["admin"],
        json={"permissions": ["requests.review", "catalog.edit"]},
    )
    assert ok.status_code == 200, ok.json()
    assert ok.json()["data"]["permissions"] == ["catalog.edit", "requests.review"]
    assert ok.json()["data"]["permissions_custom"] is True

    staff_h = _login(client, "staff@example.com")
    assert (
        client.post(
            "/api/document-types", headers=staff_h, json={"name": "Granted Type"}
        ).status_code
        == 201
    )
    # But the grant did not include requests.decide.
    assert (
        client.get("/api/admin/audit-logs", headers=staff_h).status_code == 403
    )

    listed = client.get("/api/admin/staff", headers=h["admin"]).json()["data"]
    entry = next(u for u in listed if u["email"] == "staff@example.com")
    assert entry["permissions"] == ["catalog.edit", "requests.review"]

    # An admin cannot change their own permissions (self-lockout guard).
    admin = db.query(User).filter_by(email="admin@example.com").first()
    assert (
        client.patch(
            f"/api/admin/staff/{admin.id}",
            headers=h["admin"],
            json={"permissions": []},
        ).status_code
        == 422
    )


def test_grantor_cannot_grant_what_it_does_not_hold(client, db):
    """A staff.manage holder without catalog.edit cannot hand out catalog.edit."""
    barangay, h = _setup(client, db)
    manager = make_user(
        db,
        "manager@example.com",
        PASSWORD,
        "admin",
        barangay=barangay,
        permissions=["staff.manage", "requests.review"],
    )
    manager_h = _login(client, "manager@example.com")
    staff = db.query(User).filter_by(email="staff@example.com").first()

    res = client.patch(
        f"/api/admin/staff/{staff.id}",
        headers=manager_h,
        json={"permissions": ["catalog.edit"]},
    )
    assert res.status_code == 422
    assert "cannot grant" in res.json()["message"].lower()

    # Granting what it does hold is allowed.
    ok = client.patch(
        f"/api/admin/staff/{staff.id}",
        headers=manager_h,
        json={"permissions": ["requests.review"]},
    )
    assert ok.status_code == 200, ok.json()
    assert ok.json()["data"]["permissions"] == ["requests.review"]
    assert manager.id != staff.id


def test_provisioned_staff_requires_a_barangay(client, db):
    """Provisioning never creates an unowned account."""
    barangay, h = _setup(client, db)
    created = client.post(
        "/api/admin/staff",
        headers=h["admin"],
        json={"email": "new.staff@example.com", "password": PASSWORD, "role": "staff"},
    )
    assert created.status_code == 201, created.json()
    assert created.json()["data"]["barangay_id"] == barangay.id
    assert created.json()["data"]["permissions"] == [
        "requests.decide",
        "requests.review",
    ]

    row = db.query(User).filter_by(email="new.staff@example.com").first()
    assert row.barangay_id == barangay.id

    # super_admin is not a provisionable barangay role.
    assert (
        client.post(
            "/api/admin/staff",
            headers=h["admin"],
            json={
                "email": "another@example.com",
                "password": PASSWORD,
                "role": "super_admin",
            },
        ).status_code
        == 422
    )
