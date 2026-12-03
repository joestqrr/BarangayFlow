"""Phase A public directory + barangay-aware registration.

Fictional data only.
"""

from models import Barangay, User
from tests.factories import (
    closed_barangay,
    default_barangay,
    make_document_type,
    make_resident,
    second_barangay,
    seed_roles,
)

PASSWORD = "Password123"

PUBLIC_FIELDS = {
    "id",
    "name",
    "slug",
    "city_municipality",
    "province",
    "psgc_code",
    "accepting_registrations",
    "purok_count",
}


def _register(client, email, barangay_id, **extra):
    body = {
        "email": email,
        "password": PASSWORD,
        "full_name": "Test Resident",
        "address": "1 Test St.",
        **extra,
    }
    if barangay_id is not None:
        body["barangay_id"] = barangay_id
    return client.post("/api/auth/register", json=body)


def _inactive_barangay(db):
    from tests.factories import make_barangay

    return make_barangay(
        db,
        name="Tolosa",
        slug="tolosa-cabadbaran",
        psgc_code="160203040",
        is_active=False,
    )


def test_public_directory_needs_no_auth_and_hides_configuration(client, db):
    open_one = default_barangay(db)
    pitched_closed = closed_barangay(db)
    hidden = _inactive_barangay(db)

    res = client.get("/api/barangays")
    assert res.status_code == 200, res.json()
    body = res.json()
    assert body["success"] is True
    items = body["data"]

    ids = {b["id"] for b in items}
    assert open_one.id in ids
    assert pitched_closed.id in ids  # listed, but closed to signup
    assert hidden.id not in ids  # inactive tenants are not published

    for item in items:
        assert set(item) == PUBLIC_FIELDS, item
        # Never expose policy, workflow config, contacts, or staff.
        assert "verification_policy" not in item
        assert "workflow_config" not in item
        assert "public_contact" not in item
        assert "reference_prefix" not in item
    assert "staff" not in res.text.lower()

    closed = next(b for b in items if b["id"] == pitched_closed.id)
    assert closed["accepting_registrations"] is False


def test_directory_fields_are_cabadbaran(client, db):
    default_barangay(db)
    item = client.get("/api/barangays").json()["data"][0]
    assert item["city_municipality"] == "Cabadbaran City"
    assert item["province"] == "Agusan del Norte"


def test_registration_requires_an_open_barangay(client, db):
    seed_roles(db)
    open_one = default_barangay(db)
    closed = closed_barangay(db)
    inactive = _inactive_barangay(db)

    missing = _register(client, "missing@example.com", None)
    assert missing.status_code == 422
    assert "barangay" in missing.json()["message"].lower()

    unknown = _register(client, "unknown@example.com", 99999)
    assert unknown.status_code == 422

    not_open = _register(client, "closed@example.com", closed.id)
    assert not_open.status_code == 409
    assert not_open.json()["success"] is False

    off = _register(client, "inactive@example.com", inactive.id)
    assert off.status_code == 409

    # None of the rejected attempts created an account.
    assert db.query(User).filter(User.email.like("%@example.com")).count() == 0

    ok = _register(client, "ok@example.com", open_one.id)
    assert ok.status_code == 201, ok.json()
    user = db.query(User).filter_by(email="ok@example.com").first()
    assert user.barangay_id == open_one.id


def test_register_and_login_return_barangay_and_permissions(client, db):
    seed_roles(db)
    barangay = default_barangay(db)
    created = _register(client, "new@example.com", barangay.id)
    assert created.status_code == 201, created.json()
    data = created.json()["data"]
    assert data["user"]["barangay"] == {
        "id": barangay.id,
        "name": barangay.name,
        "slug": barangay.slug,
    }
    assert data["user"]["permissions"] == []

    login = client.post(
        "/api/auth/login", json={"email": "new@example.com", "password": PASSWORD}
    )
    assert login.status_code == 200
    assert login.json()["data"]["user"]["barangay"]["id"] == barangay.id

    me = client.get(
        "/api/auth/me",
        headers={"Authorization": f"Bearer {login.json()['data']['token']}"},
    )
    assert me.status_code == 200
    assert me.json()["data"]["barangay"]["id"] == barangay.id


def test_super_admin_login_reports_no_barangay(client, db):
    from tests.factories import make_user

    make_user(db, "platform@example.com", PASSWORD, "super_admin")
    res = client.post(
        "/api/auth/login", json={"email": "platform@example.com", "password": PASSWORD}
    )
    assert res.status_code == 200
    data = res.json()["data"]["user"]
    assert data["role"] == "super_admin"
    assert data["barangay"] is None
    assert data["permissions"] == []


def test_selected_document_type_must_match_resident_barangay(client, db):
    a = default_barangay(db)
    b = second_barangay(db)
    doc_b = make_document_type(db, "Barangay Clearance", barangay=b)
    make_resident(db, "a.resident@example.com", PASSWORD, "Ana Reyes", barangay=a)

    token = client.post(
        "/api/auth/login", json={"email": "a.resident@example.com", "password": PASSWORD}
    ).json()["data"]["token"]
    headers = {"Authorization": f"Bearer {token}"}

    res = client.post(
        "/api/requests",
        headers=headers,
        json={"document_type_id": doc_b.id, "purpose": "Cross-tenant attempt"},
    )
    assert res.status_code == 404
    assert db.query(Barangay).count() == 2

    own = make_document_type(db, "Certificate of Indigency", barangay=a)
    ok = client.post(
        "/api/requests",
        headers=headers,
        json={"document_type_id": own.id, "purpose": "Own tenant"},
    )
    assert ok.status_code == 201, ok.json()
