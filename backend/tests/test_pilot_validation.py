"""Phase E — pilot validation matrix (plan section 15).

These tests use the **real seeded configuration**, not a synthetic fixture, so
they assert what the two pilot barangays actually ship: Poblacion 9 requires an
identity check for every request and renames two statuses; La Union requires
none, publishes different form fields and attachment slots, refuses
cancellation, and demands a remark on `Processing`.

`tools/pilot_walkthrough.py` runs the same journeys as a narrated transcript.
This module is the repeatable half: it fails a build if any of it regresses.

Fictional data only. Evidence bytes are a PNG/PDF magic number, never an image.
"""

from __future__ import annotations

import logging

import pytest

from config import Config
from models import AuditLog, Barangay, DocumentRequest, IdentityVerification, Notification, User
from seed import seed_all
from services import verification

PASSWORD = "PilotValidation1!"
PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 32
PDF = b"%PDF-1.4\n" + b"\x00" * 32
ID_NUMBER = "0000-0000-1234"
ID_DIGITS = "000000001234"

P9_FORM = {
    "purpose": "Employment",
    "complete_address": "24 Fictional St.",
    "years_of_residency": 5,
    "birthdate": "1990-01-01",
    "information_is_true": True,
}
LU_FORM = {
    "purpose": "Local employment",
    "contact_number": "0918 000 0000",
    "years_in_barangay": 3,
    "release_mode": "Pick up at barangay hall",
}


@pytest.fixture(autouse=True)
def _private_storage(tmp_path, monkeypatch):
    """Evidence never lands in the repository tree during a test."""
    monkeypatch.setattr(
        Config, "VERIFICATION_UPLOAD_DIR", str(tmp_path / "private"), raising=False
    )
    monkeypatch.setattr(
        Config, "VERIFICATION_HMAC_SECRET", "pilot-validation-secret", raising=False
    )


# --------------------------------------------------------------------------
# helpers
# --------------------------------------------------------------------------

def pilot_pair(db):
    """Seed the shipped configuration and return the two pilot tenants."""
    seed_all(db)
    p9 = db.query(Barangay).filter_by(name="Poblacion 9").one()
    lu = db.query(Barangay).filter_by(name="La Union").one()
    return p9, lu


def login(client, email, password=PASSWORD):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.json()
    return {"Authorization": f"Bearer {res.json()['data']['token']}"}


def register(client, email, barangay, full_name="Fictional Pilot Resident"):
    res = client.post(
        "/api/auth/register",
        json={
            "email": email,
            "password": PASSWORD,
            "full_name": full_name,
            "address": "24 Fictional St.",
            "barangay_id": barangay.id,
            "consent_version": "privacy-2026-01",
        },
    )
    assert res.status_code == 201, res.json()
    return {"Authorization": f"Bearer {res.json()['data']['token']}"}


def submit_evidence(client, auth, *, files=None):
    return client.post(
        "/api/verification/submissions",
        headers=auth,
        data={"id_type": "PhilID", "id_number": ID_NUMBER},
        files=files
        or {
            "id_front": ("id.png", PNG, "image/png"),
            "proof_of_residency": ("bill.pdf", PDF, "application/pdf"),
        },
    )


def p9_doc(db, p9, name="Barangay Clearance"):
    from models import DocumentType

    return db.query(DocumentType).filter_by(barangay_id=p9.id, name=name).one()


def lu_doc(db, lu, name="Barangay Clearance"):
    from models import DocumentType

    return db.query(DocumentType).filter_by(barangay_id=lu.id, name=name).one()


def attach(client, auth, request_id, key, name, payload, mime):
    return client.post(
        f"/api/requests/{request_id}/attachments",
        headers=auth,
        data={"requirement_key": key},
        files={"file": (name, payload, mime)},
    )


# --------------------------------------------------------------------------
# 1. The two configurations differ by data alone; the gate is policy-driven
# --------------------------------------------------------------------------

def test_two_pilot_configurations_differ_by_data_alone(db, client):
    p9, lu = pilot_pair(db)
    p9_auth = register(client, "p9.matrix.resident@example.com", p9)
    lu_auth = register(client, "lu.matrix.resident@example.com", lu)

    # Registration seeds the verification state from the policy, not a constant.
    p9_me = client.get("/api/auth/me", headers=p9_auth).json()["data"]
    lu_me = client.get("/api/auth/me", headers=lu_auth).json()["data"]
    assert p9_me["verification_status"] == "not_submitted"
    assert lu_me["verification_status"] == "not_required"

    # The public directory exposes no per-tenant configuration.
    from routes.barangays import PUBLIC_FIELDS

    directory = client.get("/api/barangays").json()["data"]
    row = next(b for b in directory if b["name"] == "Poblacion 9")
    assert set(row) == set(PUBLIC_FIELDS)
    assert "verification_policy" not in row and "workflow_config" not in row

    # Same three service names, materially different forms and slots.
    p9_catalog = client.get("/api/document-types", headers=p9_auth).json()["data"]
    lu_catalog = client.get("/api/document-types", headers=lu_auth).json()["data"]
    assert {d["name"] for d in p9_catalog} == {d["name"] for d in lu_catalog}
    p9_clearance = client.get(
        f"/api/document-types/{p9_doc(db, p9).id}", headers=p9_auth
    ).json()["data"]
    lu_clearance = client.get(
        f"/api/document-types/{lu_doc(db, lu).id}", headers=lu_auth
    ).json()["data"]
    p9_fields = [f["key"] for f in p9_clearance["schema"]["fields"]]
    lu_fields = [f["key"] for f in lu_clearance["schema"]["fields"]]
    assert p9_fields != lu_fields
    assert [a["key"] for a in p9_clearance["schema"]["attachments"]] == [
        "valid_id", "proof_of_residency"
    ]
    assert [a["key"] for a in lu_clearance["schema"]["attachments"]] == [
        "barangay_id_photo", "cedula_copy"
    ]

    # Same endpoint, two outcomes: gated vs accepted.
    gated = client.post(
        "/api/requests",
        headers=p9_auth,
        json={"document_type_id": p9_doc(db, p9).id, "form_data": P9_FORM},
    )
    assert gated.status_code == 403, gated.json()
    assert gated.json()["code"] == "verification_required"
    accepted = client.post(
        "/api/requests",
        headers=lu_auth,
        json={"document_type_id": lu_doc(db, lu).id, "form_data": LU_FORM},
    )
    assert accepted.status_code == 201, accepted.json()
    assert accepted.json()["data"]["reference_number"].startswith("LAU-")

    # The evidence endpoint follows the same policy in the other direction.
    assert submit_evidence(client, p9_auth).status_code == 200
    refused = submit_evidence(client, lu_auth)
    assert refused.status_code == 422
    assert "policy" in refused.json()["errors"]

    # And each barangay's form is refused by the other's schema: the server
    # validates against the published version, not a shared field list.
    cross = client.post(
        "/api/requests",
        headers=lu_auth,
        json={"document_type_id": lu_doc(db, lu).id, "form_data": P9_FORM},
    )
    assert cross.status_code == 422
    assert "contact_number" in cross.json()["errors"]


# --------------------------------------------------------------------------
# 2. Poblacion 9: full verified lifecycle, labels, cancellation, rejection
# --------------------------------------------------------------------------

def test_poblacion9_verified_lifecycle_and_mandatory_remarks(db, client):
    p9, _lu = pilot_pair(db)
    resident = register(client, "p9.lifecycle@example.com", p9)
    admin = login(client, "p9.admin@example.com", "Admin123!")
    staff = login(client, "alex.rivera@example.com", "Staff123!")
    doc = p9_doc(db, p9)

    # Identity evidence until a human approves it.
    submitted = submit_evidence(client, resident)
    assert submitted.status_code == 200, submitted.json()
    verification_id = db.query(IdentityVerification).order_by(
        IdentityVerification.id.desc()
    ).one().id
    assert client.get("/api/staff/verifications", headers=staff).status_code == 403
    queue = client.get("/api/staff/verifications", headers=admin).json()["data"]["verifications"]
    assert [row["id"] for row in queue] == [verification_id]
    approved = client.patch(
        f"/api/staff/verifications/{verification_id}", headers=admin,
        json={"decision": "approve"},
    )
    assert approved.status_code == 200, approved.json()
    assert approved.json()["data"]["status"] == "verified"

    created = client.post(
        "/api/requests",
        headers=resident,
        json={"document_type_id": doc.id, "form_data": P9_FORM},
    )
    assert created.status_code == 201, created.json()
    req_id = created.json()["data"]["id"]
    assert created.json()["data"]["reference_number"].startswith("POB9-")
    assert created.json()["data"]["requirements_complete"] is False

    # The Phase B gate still applies before the Phase D gate.
    blocked = client.patch(
        f"/api/requests/{req_id}/status", headers=staff, json={"status": "Under Review"}
    )
    assert blocked.status_code == 422
    assert blocked.json()["code"] == "requirements_incomplete"

    assert attach(client, resident, req_id, "valid_id", "id.png", PNG, "image/png").status_code == 201

    labels = {}
    for status, payload in (
        ("Under Review", {"status": "Under Review"}),
        ("Processing", {"status": "Processing"}),
        ("Ready for Pickup", {"status": "Ready for Pickup",
                              "pickup_instructions": "Window 2"}),
        ("Completed", {"status": "Completed"}),
    ):
        res = client.patch(
            f"/api/requests/{req_id}/status", headers=staff, json=payload
        )
        assert res.status_code == 200, (status, res.json())
        labels[status] = res.json()["data"]["status_label"]
    assert labels == {
        "Under Review": "For Review",
        "Processing": "Processing",
        "Ready for Pickup": "Ready for Claim",
        "Completed": "Completed",
    }

    # The resident reads the same configured wording.
    detail = client.get(f"/api/requests/{req_id}", headers=resident).json()["data"]
    assert detail["status"] == "Completed"
    assert detail["terms"]["name"] == "Barangay Clearance"
    history = client.get(f"/api/requests/{req_id}/history", headers=resident).json()["data"]
    assert [row["new_status"] for row in history] == [
        "Submitted", "Under Review", "Processing", "Ready for Pickup", "Completed"
    ]
    titles = [
        n["title"]
        for n in client.get("/api/notifications", headers=resident).json()["data"]["items"]
    ]
    assert "Request ready for claim" in titles

    # A second request may be cancelled here (the config allows it).
    second = client.post(
        "/api/requests", headers=resident,
        json={"document_type_id": doc.id, "form_data": P9_FORM},
    ).json()["data"]
    cancelled = client.post(f"/api/requests/{second['id']}/cancel", headers=resident, json={})
    assert cancelled.status_code == 200
    assert cancelled.json()["data"]["status"] == "Cancelled"

    # Correction and rejection both require remarks; resubmission is a valid path.
    third = client.post(
        "/api/requests", headers=resident,
        json={"document_type_id": doc.id, "form_data": P9_FORM},
    ).json()["data"]
    assert attach(client, resident, third["id"], "valid_id", "id2.png", PNG, "image/png").status_code == 201
    assert client.patch(
        f"/api/requests/{third['id']}/status", headers=staff, json={"status": "Under Review"}
    ).status_code == 200
    missing = client.patch(
        f"/api/requests/{third['id']}/status", headers=staff,
        json={"status": "Needs Correction"},
    )
    assert missing.status_code == 422 and missing.json()["code"] == "remarks_required"
    assert client.patch(
        f"/api/requests/{third['id']}/status", headers=staff,
        json={"status": "Needs Correction", "remarks": "Photo is blurry."},
    ).status_code == 200
    resubmitted = client.post(f"/api/requests/{third['id']}/resubmit", headers=resident, json={})
    assert resubmitted.status_code == 200
    assert resubmitted.json()["data"]["status"] == "Under Review"
    rejected = client.patch(
        f"/api/requests/{third['id']}/status", headers=staff,
        json={"status": "Rejected", "remarks": "Could not verify the document."},
    )
    assert rejected.status_code == 200
    assert rejected.json()["data"]["status"] == "Rejected"


# --------------------------------------------------------------------------
# 3. La Union: no verification, different form, cancellation off, remarks
# --------------------------------------------------------------------------

def test_la_union_lifecycle_without_verification_and_without_cancellation(db, client):
    _p9, lu = pilot_pair(db)
    resident = register(client, "lu.lifecycle@example.com", lu)
    staff = login(client, "launion.staff@example.com", "Staff123!")
    doc = lu_doc(db, lu)

    # No evidence gate: submit immediately.
    created = client.post(
        "/api/requests", headers=resident,
        json={"document_type_id": doc.id, "form_data": LU_FORM},
    )
    assert created.status_code == 201, created.json()
    req_id = created.json()["data"]["id"]
    assert created.json()["data"]["reference_number"].startswith("LAU-")

    # Per-slot attachment rules come from the snapshot.
    wrong = attach(client, resident, req_id, "barangay_id_photo", "id.pdf", PDF, "application/pdf")
    assert wrong.status_code == 422
    assert "requirement_key" in wrong.json()["errors"]
    assert attach(client, resident, req_id, "barangay_id_photo", "id.png", PNG, "image/png").status_code == 201
    assert attach(client, resident, req_id, "cedula_copy", "cedula.pdf", PDF, "application/pdf").status_code == 201

    under_review = client.patch(
        f"/api/requests/{req_id}/status", headers=staff, json={"status": "Under Review"}
    )
    assert under_review.status_code == 200
    # Canonical labels, and a remark floor that Poblacion 9 does not have.
    assert under_review.json()["data"]["status_label"] == "Under Review"
    missing = client.patch(
        f"/api/requests/{req_id}/status", headers=staff, json={"status": "Processing"}
    )
    assert missing.status_code == 422 and missing.json()["code"] == "remarks_required"
    assert client.patch(
        f"/api/requests/{req_id}/status", headers=staff,
        json={"status": "Processing", "remarks": "Preparing the certificate."},
    ).status_code == 200
    assert client.patch(
        f"/api/requests/{req_id}/status", headers=staff,
        json={"status": "Ready for Pickup", "pickup_instructions": "Window 2"},
    ).status_code == 200
    assert client.patch(
        f"/api/requests/{req_id}/status", headers=staff, json={"status": "Completed"}
    ).status_code == 200

    # Cancellation is disabled for residents *and* staff: the config is not a
    # resident-only convenience.
    second = client.post(
        "/api/requests", headers=resident,
        json={"document_type_id": doc.id, "form_data": LU_FORM},
    ).json()["data"]
    refused = client.post(f"/api/requests/{second['id']}/cancel", headers=resident, json={})
    assert refused.status_code == 422
    assert refused.json()["code"] == "invalid_transition"
    staff_refused = client.post(f"/api/requests/{second['id']}/cancel", headers=staff, json={})
    assert staff_refused.status_code == 422


# --------------------------------------------------------------------------
# 4. Publishing a version never rewrites an existing request
# --------------------------------------------------------------------------

def test_request_snapshot_is_immutable_across_a_publish(db, client):
    p9, _lu = pilot_pair(db)
    email = "p9.snapshot@example.com"
    resident = register(client, email, p9)
    # Verification itself is covered above; this test is about the catalog.
    user = db.query(User).filter_by(email=email).one()
    user.verification_status = "verified"
    db.commit()

    doc = p9_doc(db, p9)
    created = client.post(
        "/api/requests", headers=resident,
        json={"document_type_id": doc.id, "form_data": P9_FORM},
    )
    assert created.status_code == 201, created.json()
    req_id = created.json()["data"]["id"]
    before = client.get(f"/api/requests/{req_id}", headers=resident).json()["data"]

    admin = login(client, "p9.admin@example.com", "Admin123!")
    draft = client.get(f"/api/admin/document-types/{doc.id}/draft", headers=admin)
    assert draft.status_code == 200, draft.json()
    schema = dict(draft.json()["data"]["published"]["schema"])
    schema["fields"] = list(schema["fields"]) + [
        {"key": "purok", "type": "text", "label": "Purok or sitio",
         "required": True, "max_length": 80}
    ]
    saved = client.put(
        f"/api/admin/document-types/{doc.id}/draft",
        headers=admin,
        json={"name": "Barangay Clearance", "schema": schema},
    )
    assert saved.status_code == 200, saved.json()
    published = client.post(f"/api/admin/document-types/{doc.id}/publish", headers=admin)
    assert published.status_code == 200, published.json()

    after = client.get(f"/api/requests/{req_id}", headers=resident).json()["data"]
    assert after["form_data"] == before["form_data"]
    assert after["terms"] == before["terms"]
    assert after["document_type"] == before["document_type"] == "Barangay Clearance"
    assert not any(
        field["key"] == "purok" for field in after["terms"]["schema"]["fields"]
    )

    # New submissions use the new version and must answer the new field.
    old_form = client.post(
        "/api/requests", headers=resident,
        json={"document_type_id": doc.id, "form_data": P9_FORM},
    )
    assert old_form.status_code == 422
    assert "purok" in old_form.json()["errors"]
    new_form = client.post(
        "/api/requests", headers=resident,
        json={"document_type_id": doc.id,
              "form_data": {**P9_FORM, "purok": "Purok 2"}},
    )
    assert new_form.status_code == 201, new_form.json()
    version = new_form.json()["data"]["document_type_version_id"]
    assert version != before["document_type_version_id"]


# --------------------------------------------------------------------------
# 5. Evidence: permission, tenant scope, audit, minimization
# --------------------------------------------------------------------------

def test_evidence_access_is_permissioned_tenant_scoped_and_audited(db, client):
    from tests.factories import make_user

    p9, lu = pilot_pair(db)
    resident = register(client, "p9.evidence@example.com", p9)
    assert submit_evidence(client, resident).status_code == 200
    record = db.query(IdentityVerification).order_by(IdentityVerification.id.desc()).one()

    # Staff hold requests.* but not verifications.review by default.
    staff = login(client, "alex.rivera@example.com", "Staff123!")
    assert client.get("/api/staff/verifications", headers=staff).status_code == 403
    assert client.get(f"/api/staff/verifications/{record.id}", headers=staff).status_code == 403
    assert client.get(
        f"/api/staff/verifications/{record.id}/evidence/id_front", headers=staff
    ).status_code == 403
    assert client.patch(
        f"/api/staff/verifications/{record.id}", headers=staff,
        json={"decision": "approve"},
    ).status_code == 403

    # A different tenant's admin cannot see it either, and the queue is empty.
    make_user(db, "lu.matrix.admin@example.com", "Password123", "admin", barangay=lu)
    lu_admin = login(client, "lu.matrix.admin@example.com", "Password123")
    assert client.get("/api/staff/verifications", headers=lu_admin).json()["data"]["verifications"] == []
    assert client.get(f"/api/staff/verifications/{record.id}", headers=lu_admin).status_code == 404
    assert client.get(
        f"/api/staff/verifications/{record.id}/evidence/id_front", headers=lu_admin
    ).status_code == 404

    # The owning admin may read it, and every read is one appended audit row.
    admin = login(client, "p9.admin@example.com", "Admin123!")
    first = client.get(f"/api/staff/verifications/{record.id}/evidence/id_front", headers=admin)
    assert first.status_code == 200
    assert first.content.startswith(b"\x89PNG")
    second = client.get(f"/api/staff/verifications/{record.id}/evidence/id_front", headers=admin)
    assert second.status_code == 200
    rows = db.query(AuditLog).filter_by(action="verification.evidence_viewed").all()
    assert len(rows) == 2
    assert all(db.get(User, row.actor_user_id).email == "p9.admin@example.com" for row in rows)

    # The stored record keeps a keyed hash and the last four digits, never the
    # number, and the resident's own status never sees either.
    assert len(record.id_number_hmac) == 64
    assert record.id_number_last4 == "1234"
    resident_status = client.get("/api/verification/me", headers=resident).json()["data"]
    assert "id_number" not in str(resident_status)
    assert "1234" not in str(resident_status)
    assert "path" not in str(resident_status)


# --------------------------------------------------------------------------
# 6. Privacy: notifications, audit details, error messages, logs
# --------------------------------------------------------------------------

def test_notifications_audit_errors_and_logs_never_carry_pii(db, client, caplog):
    caplog.set_level(logging.DEBUG)
    p9, _lu = pilot_pair(db)
    email = "p9.privacy@example.com"
    resident = register(client, email, p9)
    admin = login(client, "p9.admin@example.com", "Admin123!")
    staff = login(client, "alex.rivera@example.com", "Staff123!")
    token = resident["Authorization"].split(" ", 1)[1]

    assert submit_evidence(client, resident).status_code == 200
    record = db.query(IdentityVerification).order_by(IdentityVerification.id.desc()).one()
    # A second submission is refused; the refusal text must stay clean too.
    error = submit_evidence(client, resident)
    assert error.status_code == 422
    assert client.patch(
        f"/api/staff/verifications/{record.id}", headers=admin, json={"decision": "approve"}
    ).status_code == 200
    assert client.get(
        f"/api/staff/verifications/{record.id}/evidence/id_front", headers=admin
    ).status_code == 200

    doc = p9_doc(db, p9)
    created = client.post(
        "/api/requests", headers=resident,
        json={"document_type_id": doc.id, "form_data": P9_FORM},
    ).json()["data"]
    assert attach(client, resident, created["id"], "valid_id", "id.png", PNG, "image/png").status_code == 201
    for payload in (
        {"status": "Under Review"},
        {"status": "Processing"},
        {"status": "Ready for Pickup", "pickup_instructions": "Window 2"},
        {"status": "Completed"},
    ):
        assert client.patch(
            f"/api/requests/{created['id']}/status", headers=staff, json=payload
        ).status_code == 200

    notes = client.get("/api/notifications", headers=resident).json()["data"]["items"]
    audit = db.query(AuditLog).filter(AuditLog.barangay_id == p9.id).all()
    blob = "\n".join(
        [f"{n['title']} {n['body']}" for n in notes]
        + [f"{row.action} {row.details or ''}" for row in audit]
        + [str(error.json()), caplog.text]
    )
    for forbidden in (ID_DIGITS, ID_NUMBER, "uploads/private", "eyJ", "password", token):
        assert forbidden not in blob, forbidden
    # The audit trail still names every decision's actor.
    decided = [row for row in audit if row.action == "verification.decided"]
    completed = [row for row in audit if row.action == "request.completed"]
    assert len(decided) == 1 and db.get(User, decided[0].actor_user_id).email == "p9.admin@example.com"
    assert len(completed) == 1 and db.get(User, completed[0].actor_user_id).email == "alex.rivera@example.com"


# --------------------------------------------------------------------------
# 7. The public catalog serves published content only
# --------------------------------------------------------------------------

def test_public_catalog_serves_no_draft_and_no_configuration(db, client):
    from routes.barangays import PUBLIC_CATALOG_FIELDS

    p9, _lu = pilot_pair(db)
    res = client.get(f"/api/barangays/{p9.id}/document-types")
    assert res.status_code == 200
    payload = res.json()["data"]
    assert "verification_policy" not in payload["barangay"]
    assert "workflow_config" not in payload["barangay"]
    rows = payload["document_types"]
    assert {row["name"] for row in rows} == {
        "Barangay Clearance", "Certificate of Indigency", "Certificate of Residency"
    }
    for row in rows:
        assert set(row) == set(PUBLIC_CATALOG_FIELDS)
        assert "schema" not in row

    # The seeded draft (version 2 of Certificate of Indigency) is not served.
    assert all(row["version_number"] == 1 for row in rows)
    assert client.get(f"/api/document-types/{rows[0]['id']}").status_code in (401, 403)


# --------------------------------------------------------------------------
# 8. The per-phase PostgreSQL checks stay pinned to their own phase
# --------------------------------------------------------------------------

def test_phase_check_scripts_pin_their_own_revision():
    """A phase check that follows ``head`` silently validates the wrong phase.

    Phase E found this: ``check_phase_a`` upgraded to head (then Phase D) and
    failed its "no Phase B tables" assertion, which had been true when head was
    Phase A. The scripts now pin a revision; this test fails if one drifts back
    to ``head`` or names a revision that no longer exists.
    """
    from pathlib import Path

    root = Path(__file__).resolve().parents[2]
    revisions = {
        path.stem.split("_")[0]
        for path in (root / "backend" / "migrations" / "versions").glob("*.py")
    }
    pinned = {
        "check_phase_a_postgres.py": "c3f1a7b90d24",
        "check_phase_b_postgres.py": "b4e7c1a90f26",
        "check_phase_d_postgres.py": "d7b4e2c91a38",
    }
    for name, revision in pinned.items():
        text = (root / "tools" / name).read_text(encoding="utf-8")
        assert revision in revisions, f"{name} pins an unknown revision"
        assert revision in text, f"{name} lost its pinned revision"
    assert 'command.upgrade(cfg(), "head")' not in (
        root / "tools" / "check_phase_a_postgres.py"
    ).read_text(encoding="utf-8")
    phase_b = (root / "tools" / "check_phase_b_postgres.py").read_text(encoding="utf-8")
    assert phase_b.count('command.upgrade(cfg(), PHASE_B)') >= 2
