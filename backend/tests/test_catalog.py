"""Phase B catalog proof: schemas, drafts, publishing, and tenant scoping.

Two barangays publish materially different requirements for the same service
name with no code changes, invalid schemas can never go live, and every admin
route stays inside its tenant.

Fictional data only.
"""

from models import AuditLog, DocumentTypeVersion
from tests.factories import (
    default_barangay,
    make_document_type,
    make_resident,
    make_user,
    second_barangay,
)

PASSWORD = "Password123"

# Barangay A: a select, free text, a number, a date and a checkbox.
CLEARANCE_A = {
    "version": 1,
    "fields": [
        {
            "key": "purpose",
            "type": "select",
            "label": "Purpose",
            "required": True,
            "options": ["Employment", "Scholarship"],
        },
        {
            "key": "full_name",
            "type": "text",
            "label": "Full name",
            "required": True,
            "max_length": 80,
        },
        {"key": "years_of_residency", "type": "number", "label": "Years", "required": False},
        {"key": "birthdate", "type": "date", "label": "Birthdate", "required": False},
        {"key": "notes", "type": "textarea", "label": "Notes", "required": False},
        {
            "key": "information_is_true",
            "type": "checkbox",
            "label": "I certify this is true",
            "required": True,
        },
    ],
    "attachments": [
        {
            "key": "valid_id",
            "label": "Valid ID",
            "required": True,
            "max_mb": 5,
            "accept": ["jpg", "png", "pdf"],
        },
        {
            "key": "proof_of_residency",
            "label": "Proof of residency",
            "required": False,
            "max_mb": 5,
            "accept": ["jpg", "png", "pdf"],
        },
    ],
}

# Barangay B: same service name, different answers and different slots.
CLEARANCE_B = {
    "version": 1,
    "fields": [
        {
            "key": "contact_number",
            "type": "text",
            "label": "Contact number",
            "required": True,
            "max_length": 30,
        },
        {
            "key": "release_mode",
            "type": "select",
            "label": "How will you claim it?",
            "required": True,
            "options": ["Pick up at barangay hall", "Authorized representative"],
        },
    ],
    "attachments": [
        {
            "key": "cedula_copy",
            "label": "Copy of cedula",
            "required": True,
            "max_mb": 2,
            "accept": ["jpg", "png"],
        }
    ],
}


def _login(client, email, password=PASSWORD):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.json()
    return {"Authorization": f"Bearer {res.json()['data']['token']}"}


def _setup(client, db):
    """Two tenants, each with a published Barangay Clearance."""
    a = default_barangay(db)
    b = second_barangay(db)
    make_resident(db, "a.resident@example.com", PASSWORD, "Ana Reyes", barangay=a)
    make_resident(db, "b.resident@example.com", PASSWORD, "Ben Cruz", barangay=b)
    make_user(db, "a.admin@example.com", PASSWORD, "admin", barangay=a)
    make_user(db, "b.admin@example.com", PASSWORD, "admin", barangay=b)
    # A staff member with only review rights: no catalog.edit / .publish.
    make_user(
        db,
        "a.staff@example.com",
        PASSWORD,
        "staff",
        barangay=a,
        permissions=["requests.review"],
    )
    doc_a = make_document_type(db, "Barangay Clearance", barangay=a, schema=CLEARANCE_A)
    doc_b = make_document_type(db, "Barangay Clearance", barangay=b, schema=CLEARANCE_B)
    headers = {
        "a.resident": _login(client, "a.resident@example.com"),
        "b.resident": _login(client, "b.resident@example.com"),
        "a.admin": _login(client, "a.admin@example.com"),
        "b.admin": _login(client, "b.admin@example.com"),
        "a.staff": _login(client, "a.staff@example.com"),
    }
    return a, b, doc_a, doc_b, headers


# --------------------------------------------------------------------------
# two tenants, two catalogs
# --------------------------------------------------------------------------

def test_two_barangays_publish_different_requirements(client, db):
    a, b, doc_a, doc_b, headers = _setup(client, db)

    cat_a = client.get("/api/document-types", headers=headers["a.resident"]).json()["data"]
    cat_b = client.get("/api/document-types", headers=headers["b.resident"]).json()["data"]
    assert [d["id"] for d in cat_a] == [doc_a.id]
    assert [d["id"] for d in cat_b] == [doc_b.id]

    detail_a = client.get(
        f"/api/document-types/{doc_a.id}", headers=headers["a.resident"]
    ).json()["data"]
    detail_b = client.get(
        f"/api/document-types/{doc_b.id}", headers=headers["b.resident"]
    ).json()["data"]

    keys_a = [f["key"] for f in detail_a["schema"]["fields"]]
    keys_b = [f["key"] for f in detail_b["schema"]["fields"]]
    assert keys_a != keys_b
    assert "purpose" in keys_a and "purpose" not in keys_b
    assert detail_a["schema"]["attachments"][0]["key"] == "valid_id"
    assert detail_b["schema"]["attachments"][0]["key"] == "cedula_copy"
    # Slot policy differs too (B is stricter on size and type).
    assert detail_b["schema"]["attachments"][0]["max_mb"] == 2
    assert detail_b["schema"]["attachments"][0]["accept"] == ["jpg", "png"]

    # Cross-tenant detail is 404, not a leak.
    assert (
        client.get(f"/api/document-types/{doc_b.id}", headers=headers["a.resident"]).status_code
        == 404
    )


def test_public_barangay_catalog_is_published_only_and_minimal(client, db):
    a, b, doc_a, doc_b, headers = _setup(client, db)

    public = client.get(f"/api/barangays/{a.id}/document-types")
    assert public.status_code == 200, public.json()
    data = public.json()["data"]
    assert data["barangay"]["id"] == a.id
    assert [entry["name"] for entry in data["document_types"]] == ["Barangay Clearance"]
    entry = data["document_types"][0]
    for leaked in ("schema", "draft", "published_version_id", "requirements", "workflow_config"):
        assert leaked not in entry, leaked

    # A draft-only type never appears publicly.
    created = client.post(
        "/api/document-types",
        headers=headers["a.admin"],
        json={"name": "Draft Only Service", "schema": CLEARANCE_A},
    )
    assert created.status_code == 201, created.json()
    names = [
        e["name"]
        for e in client.get(f"/api/barangays/{a.id}/document-types").json()["data"][
            "document_types"
        ]
    ]
    assert "Draft Only Service" not in names
    assert client.get("/api/barangays/9999/document-types").status_code == 404


# --------------------------------------------------------------------------
# invalid schemas cannot be published
# --------------------------------------------------------------------------

BAD_SCHEMAS = {
    "unknown_field_type": {
        "version": 1,
        "fields": [{"key": "x", "type": "javascript", "label": "X", "required": True}],
        "attachments": [],
    },
    "duplicate_field_keys": {
        "version": 1,
        "fields": [
            {"key": "a", "type": "text", "label": "A", "required": True},
            {"key": "a", "type": "text", "label": "B", "required": True},
        ],
        "attachments": [],
    },
    "empty_options": {
        "version": 1,
        "fields": [{"key": "s", "type": "select", "label": "S", "required": True, "options": []}],
        "attachments": [],
    },
    "malformed_attachment_slot": {
        "version": 1,
        "fields": [],
        "attachments": [{"key": "id", "label": "ID", "required": True, "accept": ["exe"]}],
    },
    "non_snake_case_key": {
        "version": 1,
        "fields": [{"key": "Full Name", "type": "text", "label": "Full", "required": True}],
        "attachments": [],
    },
    "field_and_slot_key_collision": {
        "version": 1,
        "fields": [{"key": "valid_id", "type": "text", "label": "ID", "required": True}],
        "attachments": [
            {"key": "valid_id", "label": "ID", "required": True, "accept": ["jpg"]}
        ],
    },
    "show_if_is_not_supported": {
        "version": 1,
        "fields": [
            {
                "key": "other",
                "type": "text",
                "label": "Other",
                "required": True,
                "show_if": {"key": "purpose", "equals": "Other"},
            }
        ],
        "attachments": [],
    },
    "unknown_top_level_key": {
        "version": 1,
        "fields": [],
        "attachments": [],
        "on_submit": "curl http://example.com",
    },
}


def test_invalid_schemas_are_rejected_by_the_draft_endpoint(client, db):
    a, b, doc_a, doc_b, headers = _setup(client, db)

    for label, schema in BAD_SCHEMAS.items():
        res = client.put(
            f"/api/admin/document-types/{doc_a.id}/draft",
            headers=headers["a.admin"],
            json={"schema": schema},
        )
        assert res.status_code == 422, (label, res.status_code, res.json())
        body = res.json()
        assert body["success"] is False
        assert body["errors"], label
        assert isinstance(body["errors"], dict), label

    # The published version was never touched by a rejected draft.
    detail = client.get(
        f"/api/document-types/{doc_a.id}", headers=headers["a.resident"]
    ).json()["data"]
    assert detail["schema"]["fields"][0]["key"] == "purpose"
    db.expire_all()
    assert (
        db.query(DocumentTypeVersion)
        .filter_by(document_type_id=doc_a.id, status="draft")
        .count()
        == 0
    )


def test_invalid_stored_schema_cannot_be_published(client, db):
    """Even a row written outside the API is validated at publish time."""
    a, b, doc_a, doc_b, headers = _setup(client, db)

    assert (
        client.put(
            f"/api/admin/document-types/{doc_a.id}/draft",
            headers=headers["a.admin"],
            json={"name": "Barangay Clearance", "schema": CLEARANCE_A, "fee_note": "PHP 10"},
        ).status_code
        == 200
    )
    draft = (
        db.query(DocumentTypeVersion)
        .filter_by(document_type_id=doc_a.id, status="draft")
        .one()
    )
    # Simulate a hand-edited/broken schema (or a future bug).
    draft.schema = {"version": 1, "fields": [{"key": "x", "type": "formula"}]}
    original_published = doc_a.published_version_id
    db.commit()

    res = client.post(
        f"/api/admin/document-types/{doc_a.id}/publish", headers=headers["a.admin"]
    )
    assert res.status_code == 422, res.json()
    assert res.json()["errors"]

    db.expire_all()
    from models import DocumentType

    fresh = db.get(DocumentType, doc_a.id)
    assert fresh.published_version_id == original_published
    assert db.get(DocumentTypeVersion, draft.id).status == "draft"


# --------------------------------------------------------------------------
# draft / publish lifecycle
# --------------------------------------------------------------------------

def test_draft_publish_retires_previous_and_keeps_history(client, db):
    a, b, doc_a, doc_b, headers = _setup(client, db)

    # One draft at a time: two PUTs replace the same draft row.
    for fee in ("PHP 10", "PHP 20"):
        res = client.put(
            f"/api/admin/document-types/{doc_a.id}/draft",
            headers=headers["a.admin"],
            json={"schema": CLEARANCE_A, "fee_note": fee},
        )
        assert res.status_code == 200, res.json()
    drafts = (
        db.query(DocumentTypeVersion)
        .filter_by(document_type_id=doc_a.id, status="draft")
        .all()
    )
    assert len(drafts) == 1
    assert drafts[0].fee_note == "PHP 20"
    assert drafts[0].version_number == 2

    published = client.post(
        f"/api/admin/document-types/{doc_a.id}/publish", headers=headers["a.admin"]
    )
    assert published.status_code == 200, published.json()
    assert published.json()["data"]["published"]["version_number"] == 2

    db.expire_all()
    versions = (
        db.query(DocumentTypeVersion)
        .filter_by(document_type_id=doc_a.id)
        .order_by(DocumentTypeVersion.version_number)
        .all()
    )
    assert [(v.version_number, v.status) for v in versions] == [
        (1, "retired"),
        (2, "published"),
    ]
    # The original version row is untouched (immutable history).
    assert versions[0].fee_note is None

    history = client.get(
        f"/api/admin/document-types/{doc_a.id}/versions", headers=headers["a.admin"]
    )
    assert history.status_code == 200, history.json()
    numbers = [v["version_number"] for v in history.json()["data"]["versions"]]
    assert numbers == [1, 2]
    assert history.json()["data"]["published_version_id"] == versions[1].id

    # Publication is audited.
    actions = [row.action for row in db.query(AuditLog).all()]
    assert "catalog.published" in actions
    audited = db.query(AuditLog).filter_by(action="catalog.published").all()
    assert any("version 2" in (row.details or "") for row in audited)

    # Publishing again with no draft left is a clean 422, not a 500.
    again = client.post(
        f"/api/admin/document-types/{doc_a.id}/publish", headers=headers["a.admin"]
    )
    assert again.status_code == 422
    assert "draft" in again.json()["message"].lower()


def test_draft_endpoints_are_tenant_scoped(client, db):
    a, b, doc_a, doc_b, headers = _setup(client, db)

    # Admin A cannot read, write, publish, or list history of B's type.
    for method, path, kwargs in (
        ("get", f"/api/admin/document-types/{doc_b.id}/draft", {}),
        ("put", f"/api/admin/document-types/{doc_b.id}/draft", {"json": {"schema": CLEARANCE_A}}),
        ("post", f"/api/admin/document-types/{doc_b.id}/publish", {}),
        ("get", f"/api/admin/document-types/{doc_b.id}/versions", {}),
    ):
        res = getattr(client, method)(path, headers=headers["a.admin"], **kwargs)
        assert res.status_code == 404, (path, res.status_code, res.json())

    # And B's catalog is unchanged.
    db.expire_all()
    from models import DocumentType

    fresh = db.get(DocumentType, doc_b.id)
    assert fresh.published_version.version_number == 1
    assert (
        db.query(DocumentTypeVersion)
        .filter_by(document_type_id=doc_b.id, status="draft")
        .count()
        == 0
    )


def test_catalog_permissions_are_enforced(client, db):
    a, b, doc_a, doc_b, headers = _setup(client, db)

    # Staff without catalog.edit / catalog.publish is refused everywhere.
    for method, path, kwargs in (
        ("get", "/api/admin/document-types", {}),
        ("get", f"/api/admin/document-types/{doc_a.id}/draft", {}),
        ("put", f"/api/admin/document-types/{doc_a.id}/draft", {"json": {"schema": CLEARANCE_A}}),
        ("post", f"/api/admin/document-types/{doc_a.id}/publish", {}),
        ("get", f"/api/admin/document-types/{doc_a.id}/versions", {}),
        ("post", "/api/document-types", {"json": {"name": "Nope"}}),
        ("patch", f"/api/document-types/{doc_a.id}", {"json": {"is_active": False}}),
    ):
        res = getattr(client, method)(path, headers=headers["a.staff"], **kwargs)
        assert res.status_code == 403, (path, res.status_code, res.json())

    # Residents cannot reach the admin catalog at all.
    res = client.get("/api/admin/document-types", headers=headers["a.resident"])
    assert res.status_code == 403

    # An admin of A can still do the work.
    assert (
        client.get("/api/admin/document-types", headers=headers["a.admin"]).status_code
        == 200
    )


def test_admin_list_includes_draft_only_types(client, db):
    a, b, doc_a, doc_b, headers = _setup(client, db)
    created = client.post(
        "/api/document-types",
        headers=headers["a.admin"],
        json={"name": "New Service", "schema": CLEARANCE_A},
    )
    assert created.status_code == 201, created.json()

    listed = client.get("/api/admin/document-types", headers=headers["a.admin"]).json()["data"]
    names = {row["name"] for row in listed}
    assert names == {"Barangay Clearance", "New Service"}
    # Residents still see only the published one.
    resident_names = {
        row["name"]
        for row in client.get("/api/document-types", headers=headers["a.resident"]).json()["data"]
    }
    assert resident_names == {"Barangay Clearance"}
