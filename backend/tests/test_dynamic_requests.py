"""Phase B request proof: server-side schema validation, frozen terms, slots.

The backend is authoritative for form answers and attachments; the Flutter
client only mirrors these checks for UX. Every error here is a field-level
``errors`` map or a stable ``code``, never prose parsing.

Fictional data only.
"""

import services.requests as req_svc
from models import DocumentRequest
from tests.factories import (
    default_barangay,
    make_document_type,
    make_resident,
    make_user,
)
from tests.test_catalog import CLEARANCE_A, PASSWORD, _login

# A version 2 that asks for different answers and a different file.
CLEARANCE_A_V2 = {
    "version": 1,
    "fields": [
        {
            "key": "purpose",
            "type": "select",
            "label": "Purpose",
            "required": True,
            "options": ["Employment", "Scholarship", "Business permit"],
        },
        {
            "key": "full_name",
            "type": "text",
            "label": "Full name",
            "required": True,
            "max_length": 80,
        },
        {"key": "purok", "type": "text", "label": "Purok", "required": True, "max_length": 60},
    ],
    "attachments": [
        {
            "key": "cedula_copy",
            "label": "Copy of cedula",
            "required": True,
            "max_mb": 5,
            "accept": ["jpg", "png", "pdf"],
        }
    ],
}


def _setup(client, db):
    a = default_barangay(db)
    make_resident(db, "ana@example.com", PASSWORD, "Ana Reyes", barangay=a)
    make_user(db, "staff@example.com", PASSWORD, "staff", barangay=a)
    make_user(db, "admin@example.com", PASSWORD, "admin", barangay=a)
    doc = make_document_type(db, "Barangay Clearance", barangay=a, schema=CLEARANCE_A)
    return (
        doc,
        _login(client, "ana@example.com"),
        _login(client, "staff@example.com"),
        _login(client, "admin@example.com"),
    )


def _valid_answers(**overrides):
    answers = {
        "purpose": "Employment",
        "full_name": "Ana Reyes",
        "information_is_true": True,
    }
    answers.update(overrides)
    return answers


def _submit(client, headers, doc_id, form_data=None, **extra):
    body = {"document_type_id": doc_id, "form_data": form_data, **extra}
    return client.post("/api/requests", headers=headers, json=body)


def _png(size=64):
    return b"\x89PNG\r\n\x1a\n" + b"0" * size


# --------------------------------------------------------------------------
# submission validation
# --------------------------------------------------------------------------

def test_submission_validates_form_data(client, db):
    doc, ana, staff, admin = _setup(client, db)

    missing = _submit(client, ana, doc.id, {"purpose": "Employment"})
    assert missing.status_code == 422, missing.json()
    body = missing.json()
    assert body["success"] is False
    assert set(body["errors"]) == {"full_name", "information_is_true"}

    unknown = _submit(
        client, ana, doc.id, _valid_answers(favourite_color="blue")
    )
    assert unknown.status_code == 422
    assert "favourite_color" in unknown.json()["errors"]

    bad_select = _submit(client, ana, doc.id, _valid_answers(purpose="Not an option"))
    assert bad_select.status_code == 422
    assert "purpose" in bad_select.json()["errors"]

    bad_date = _submit(client, ana, doc.id, _valid_answers(birthdate="16/10/2026"))
    assert bad_date.status_code == 422
    assert "birthdate" in bad_date.json()["errors"]

    wrong_type = _submit(client, ana, doc.id, _valid_answers(years_of_residency="many"))
    assert wrong_type.status_code == 422
    assert "years_of_residency" in wrong_type.json()["errors"]

    too_long = _submit(client, ana, doc.id, _valid_answers(full_name="x" * 81))
    assert too_long.status_code == 422
    assert "full_name" in too_long.json()["errors"]

    # A checkbox answer must be a real boolean.
    bad_checkbox = _submit(client, ana, doc.id, _valid_answers(information_is_true="yes"))
    assert bad_checkbox.status_code == 422
    assert "information_is_true" in bad_checkbox.json()["errors"]

    # Nothing was created by any rejected attempt.
    assert db.query(DocumentRequest).count() == 0


def test_submission_normalizes_and_freezes_terms(client, db):
    doc, ana, staff, admin = _setup(client, db)
    answers = _valid_answers(
        birthdate="2026-01-05",
        years_of_residency="3",
        notes="  Please process this week.  ",
    )
    res = _submit(client, ana, doc.id, answers)
    assert res.status_code == 201, res.json()
    data = res.json()["data"]

    # Normalized answers: ISO date, numeric number, trimmed text.
    assert data["form_data"]["birthdate"] == "2026-01-05"
    assert data["form_data"]["years_of_residency"] == 3
    assert data["form_data"]["notes"] == "Please process this week."
    assert data["form_data"]["information_is_true"] is True

    # The legacy purpose column is filled from the schema's own purpose field.
    assert data["purpose"] == "Employment"

    # The snapshot freezes what the resident saw.
    snapshot = data["terms"]
    assert snapshot["document_type_version_id"] == doc.published_version_id
    assert snapshot["version_number"] == 1
    assert snapshot["name"] == "Barangay Clearance"
    assert snapshot["schema"]["fields"] == CLEARANCE_A["fields"]
    assert [slot["key"] for slot in snapshot["attachments"]] == [
        "valid_id",
        "proof_of_residency",
    ]
    assert snapshot["schema_version"] == 1
    assert snapshot["published_at"]
    assert snapshot["submitted_at"]
    # No profile data is copied into the snapshot.
    assert "resident" not in snapshot
    assert "email" not in str(snapshot)

    # Requirements start incomplete because a required slot exists.
    assert data["requirements_complete"] is False
    assert data["requirements"] == [
        {
            "key": "valid_id",
            "label": "Valid ID",
            "required": True,
            "fulfilled": False,
            "attachment_id": None,
        },
        {
            "key": "proof_of_residency",
            "label": "Proof of residency",
            "required": False,
            "fulfilled": False,
            "attachment_id": None,
        },
    ]


def test_legacy_type_without_slots_needs_no_attachments(client, db):
    """A type with an empty schema behaves exactly like Phase A."""
    a = default_barangay(db)
    make_resident(db, "legacy@example.com", PASSWORD, "Legacy Resident", barangay=a)
    make_user(db, "legacy.staff@example.com", PASSWORD, "staff", barangay=a)
    doc = make_document_type(db, "Barangay Certificate", barangay=a)
    resident = _login(client, "legacy@example.com")
    staff = _login(client, "legacy.staff@example.com")

    res = client.post(
        "/api/requests",
        headers=resident,
        json={"document_type_id": doc.id, "purpose": "Employment"},
    )
    assert res.status_code == 201, res.json()
    data = res.json()["data"]
    assert data["requirements"] == []
    assert data["requirements_complete"] is True
    assert data["form_data"] == {}

    # Staff can move it forward straight away.
    moved = client.patch(
        f"/api/requests/{data['id']}/status",
        headers=staff,
        json={"status": "Under Review"},
    )
    assert moved.status_code == 200, moved.json()


# --------------------------------------------------------------------------
# snapshot invariance
# --------------------------------------------------------------------------

def test_publishing_a_new_version_never_rewrites_old_requests(client, db, tmp_path):
    doc, ana, staff, admin = _setup(client, db)
    old = _submit(client, ana, doc.id, _valid_answers())
    assert old.status_code == 201, old.json()
    old_id = old.json()["data"]["id"]
    old_snapshot = old.json()["data"]["terms"]

    # Publish version 2 with different fields and a different attachment slot.
    saved = client.put(
        f"/api/admin/document-types/{doc.id}/draft",
        headers=admin,
        json={
            "name": "Barangay Clearance",
            "description": "Now needs a cedula.",
            "schema": CLEARANCE_A_V2,
        },
    )
    assert saved.status_code == 200, saved.json()
    published = client.post(f"/api/admin/document-types/{doc.id}/publish", headers=admin)
    assert published.status_code == 200, published.json()
    assert published.json()["data"]["published"]["version_number"] == 2

    # The old request keeps its own terms, name, answers and slots.
    detail = client.get(f"/api/requests/{old_id}", headers=ana).json()["data"]
    assert detail["terms"] == old_snapshot
    assert detail["terms"]["version_number"] == 1
    assert detail["document_type"] == "Barangay Clearance"
    assert [r["key"] for r in detail["requirements"]] == [
        "valid_id",
        "proof_of_residency",
    ]
    assert detail["form_data"] == old.json()["data"]["form_data"]

    # A new request uses version 2 (and therefore needs purok + cedula).
    rejects_v1_answers = _submit(client, ana, doc.id, _valid_answers())
    assert rejects_v1_answers.status_code == 422
    assert "purok" in rejects_v1_answers.json()["errors"]

    new = _submit(
        client,
        ana,
        doc.id,
        {"purpose": "Business permit", "full_name": "Ana Reyes", "purok": "Purok 3"},
    )
    assert new.status_code == 201, new.json()
    assert new.json()["data"]["terms"]["version_number"] == 2
    assert [r["key"] for r in new.json()["data"]["requirements"]] == ["cedula_copy"]
    assert new.json()["data"]["terms"]["description"] == "Now needs a cedula."

    # Old requests still validate uploads against their OWN snapshot.
    old_dir = req_svc.upload_dir
    req_svc.upload_dir = lambda: str(tmp_path)
    try:
        still_ok = client.post(
            f"/api/requests/{old_id}/attachments",
            headers=ana,
            files={"file": ("id.png", _png(), "image/png")},
            data={"requirement_key": "valid_id"},
        )
        assert still_ok.status_code == 201, still_ok.json()

        not_in_old_snapshot = client.post(
            f"/api/requests/{old_id}/attachments",
            headers=ana,
            files={"file": ("cedula.png", _png(), "image/png")},
            data={"requirement_key": "cedula_copy"},
        )
        assert not_in_old_snapshot.status_code == 422, not_in_old_snapshot.json()
        assert "requirement_key" in not_in_old_snapshot.json()["errors"]
    finally:
        req_svc.upload_dir = old_dir


# --------------------------------------------------------------------------
# attachments and completeness
# --------------------------------------------------------------------------

def test_attachments_are_validated_against_the_snapshot(client, db, tmp_path):
    doc, ana, staff, admin = _setup(client, db)
    rid = _submit(client, ana, doc.id, _valid_answers()).json()["data"]["id"]

    old_dir = req_svc.upload_dir
    req_svc.upload_dir = lambda: str(tmp_path)
    try:
        # Unknown slot.
        bad_key = client.post(
            f"/api/requests/{rid}/attachments",
            headers=ana,
            files={"file": ("id.png", _png(), "image/png")},
            data={"requirement_key": "no_such_slot"},
        )
        assert bad_key.status_code == 422, bad_key.json()
        assert "requirement_key" in bad_key.json()["errors"]

        # Staff cannot move it forward while the required slot is empty.
        blocked = client.patch(
            f"/api/requests/{rid}/status",
            headers=staff,
            json={"status": "Under Review"},
        )
        assert blocked.status_code == 422, blocked.json()
        assert blocked.json()["code"] == "requirements_incomplete"

        # Disallowed extension for this slot.
        bad_ext = client.post(
            f"/api/requests/{rid}/attachments",
            headers=ana,
            files={"file": ("id.exe", b"MZ" + b"0" * 40, "application/x-msdownload")},
            data={"requirement_key": "valid_id"},
        )
        assert bad_ext.status_code == 422

        # Oversized file (global cap is 5 MB).
        big = client.post(
            f"/api/requests/{rid}/attachments",
            headers=ana,
            files={"file": ("big.png", b"0" * (6 * 1024 * 1024), "image/png")},
            data={"requirement_key": "valid_id"},
        )
        assert big.status_code == 413

        # A valid upload fulfils the slot.
        ok = client.post(
            f"/api/requests/{rid}/attachments",
            headers=ana,
            files={"file": ("id.png", _png(), "image/png")},
            data={"requirement_key": "valid_id"},
        )
        assert ok.status_code == 201, ok.json()
        body = ok.json()["data"]
        assert body["requirement_key"] == "valid_id"
        assert body["requirements_complete"] is True
        fulfilled = {r["key"]: r for r in body["requirements"]}
        assert fulfilled["valid_id"]["fulfilled"] is True
        assert fulfilled["valid_id"]["attachment_id"] == body["id"]
        assert fulfilled["proof_of_residency"]["fulfilled"] is False

        # Flutter's http client sends every part as application/octet-stream.
        # The server must sniff the bytes, not trust the header, or the app's
        # attachments are silently rejected while still showing as "Attach".
        octet = client.post(
            f"/api/requests/{rid}/attachments",
            headers=ana,
            files={"file": ("proof.png", _png(), "application/octet-stream")},
            data={"requirement_key": "proof_of_residency"},
        )
        assert octet.status_code == 201, octet.json()
        assert octet.json()["data"]["mime_type"] == "image/png"
        assert octet.json()["data"]["requirement_key"] == "proof_of_residency"

        # Now staff can start the review.
        moved = client.patch(
            f"/api/requests/{rid}/status",
            headers=staff,
            json={"status": "Under Review"},
        )
        assert moved.status_code == 200, moved.json()
        assert moved.json()["data"]["requirements_complete"] is True

        # The detail endpoint reports the same checklist.
        detail = client.get(f"/api/requests/{rid}", headers=ana).json()["data"]
        assert detail["requirements"][0]["fulfilled"] is True
        assert detail["attachments"][0]["requirement_key"] == "valid_id"
    finally:
        req_svc.upload_dir = old_dir


def test_slot_size_limit_is_per_schema(client, db, tmp_path):
    """A slot's own max_mb is enforced, not just the global cap."""
    from tests.factories import second_barangay
    from tests.test_catalog import CLEARANCE_B

    b = second_barangay(db)
    make_resident(db, "ben@example.com", PASSWORD, "Ben Cruz", barangay=b)
    doc = make_document_type(db, "Barangay Clearance", barangay=b, schema=CLEARANCE_B)
    ben = _login(client, "ben@example.com")
    # This schema has no ``purpose`` field, so the legacy free-text purpose is
    # still required (v0.1 behaviour kept for every type).
    res = _submit(
        client,
        ben,
        doc.id,
        {"contact_number": "0917 000 0000", "release_mode": "Pick up at barangay hall"},
        purpose="Employment",
    )
    assert res.status_code == 201, res.json()
    rid = res.json()["data"]["id"]

    old_dir = req_svc.upload_dir
    req_svc.upload_dir = lambda: str(tmp_path)
    try:
        # Slot allows 2 MB; the global cap is 5 MB.
        over = client.post(
            f"/api/requests/{rid}/attachments",
            headers=ben,
            files={"file": ("cedula.png", b"0" * (3 * 1024 * 1024), "image/png")},
            data={"requirement_key": "cedula_copy"},
        )
        assert over.status_code == 413, over.json()
        assert "requirement_key" in over.json()["errors"]

        # A slot that only accepts jpg/png rejects a PDF (valid elsewhere).
        pdf = client.post(
            f"/api/requests/{rid}/attachments",
            headers=ben,
            files={"file": ("cedula.pdf", b"%PDF-1.4 test", "application/pdf")},
            data={"requirement_key": "cedula_copy"},
        )
        assert pdf.status_code == 422, pdf.json()
    finally:
        req_svc.upload_dir = old_dir
