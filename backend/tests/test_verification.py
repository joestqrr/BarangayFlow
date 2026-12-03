"""Phase D: identity verification (plan sections 8, 9, 11, 13).

Every case builds its own tenant, accounts, and services, so nothing depends on
the seed order or on a previous test. Fictional data only — no real PII, and the
evidence bytes are a PNG magic number, not an image.

What these tests are here to prove:

- the gate refuses an unverified resident only where the policy says so;
- the gate exists twice (submission and `Submitted -> Under Review`) and no
  workflow configuration can switch it off;
- a policy change never rewrites or retroactively blocks existing requests;
- evidence is private: permission-checked, tenant-scoped (404), audited;
- a human decides every state change, and an unclear upload is never a reason
  to lock an account;
- no plaintext ID number is stored anywhere.
"""

import pytest

from config import Config
from models import (
    AuditLog,
    Barangay,
    DocumentRequest,
    DocumentType,
    DocumentTypeVersion,
    IdentityVerification,
    Notification,
    ResidentProfile,
    Role,
    User,
)
from services import verification
from services.auth import hash_password

PASSWORD = "SI_SECRET_PASSWORD_PH4SE_D"
PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 32
PDF = b"%PDF-1.4\n" + b"\x00" * 32


@pytest.fixture(autouse=True)
def _private_storage(tmp_path, monkeypatch):
    """Keep evidence out of the repository tree during tests."""
    monkeypatch.setattr(
        Config, "VERIFICATION_UPLOAD_DIR", str(tmp_path / "private"), raising=False
    )
    monkeypatch.setattr(Config, "VERIFICATION_HMAC_SECRET", "test-hmac-secret", raising=False)


# --------------------------------------------------------------------------
# fixtures
# --------------------------------------------------------------------------

def _role(db, name):
    role = db.query(Role).filter_by(name=name).first()
    if role is None:
        role = Role(name=name, description=name)
        db.add(role)
        db.flush()
    return role


def make_barangay(db, slug="poblacion-9", policy=None):
    barangay = Barangay(
        name=f"Barangay {slug}",
        slug=slug,
        city_municipality="Cabadbaran City",
        province="Agusan del Norte",
        reference_prefix="TST",
        is_active=True,
        accepting_registrations=True,
        verification_policy=policy,
    )
    db.add(barangay)
    db.flush()
    return barangay


def make_account(db, email, role_name, barangay):
    user = User(
        email=email,
        password_hash=hash_password(PASSWORD),
        role_id=_role(db, role_name).id,
        barangay_id=barangay.id if barangay is not None else None,
    )
    db.add(user)
    db.flush()
    return user


def make_document(db, barangay, name="Barangay Clearance"):
    doc = DocumentType(barangay_id=barangay.id, name=name, is_active=True)
    db.add(doc)
    db.flush()
    version = DocumentTypeVersion(
        document_type_id=doc.id,
        version_number=1,
        status="published",
        name=name,
        schema={"version": 1, "fields": [], "attachments": []},
    )
    db.add(version)
    db.flush()
    doc.published_version_id = version.id
    db.flush()
    return doc, version


def make_request(db, ctx, status="Submitted"):
    req = DocumentRequest(
        reference_number=f"TST-2026-{ctx['seq']:06d}",
        barangay_id=ctx["barangay"].id,
        resident_user_id=ctx["resident"].id,
        document_type_id=ctx["doc"].id,
        document_type_version_id=ctx["version"].id,
        document_type_name_snapshot=ctx["version"].name,
        terms_snapshot={
            "name": ctx["version"].name,
            "attachments": [],
            "schema": {"version": 1, "fields": [], "attachments": []},
        },
        form_data={},
        requirements_complete=True,
        purpose="Employment",
        status=status,
        verification_policy_version=1,
    )
    db.add(req)
    db.commit()
    return req


def _login(client, email):
    res = client.post("/api/auth/login", json={"email": email, "password": PASSWORD})
    assert res.status_code == 200, res.json()
    return {"Authorization": f"Bearer {res.json()['data']['token']}"}


def setup(db, client, policy=None, slug="poblacion-9"):
    """One tenant: resident, staff, admin, and a published service."""
    barangay = make_barangay(db, slug=slug, policy=policy)
    resident = make_account(db, f"resident.{slug}@example.com", "resident", barangay)
    make_account(db, f"staff.{slug}@example.com", "staff", barangay)
    make_account(db, f"admin.{slug}@example.com", "admin", barangay)
    doc, version = make_document(db, barangay)
    db.commit()
    ctx = {
        "barangay": barangay,
        "resident": resident,
        "doc": doc,
        "version": version,
        "seq": 1,
        "resident_auth": _login(client, f"resident.{slug}@example.com"),
        "staff_auth": _login(client, f"staff.{slug}@example.com"),
        "admin_auth": _login(client, f"admin.{slug}@example.com"),
    }
    return ctx


ALL_POLICY = {
    "mode": "all",
    "require_proof_of_residency": True,
    "policy_version": 1,
}


def submit_evidence(client, ctx, *, auth=None, files=None, extra=None):
    payload = {"id_type": "PhilID"}
    payload.update(extra or {})
    if files is None:
        files = {
            "id_front": ("id.png", PNG, "image/png"),
            "proof_of_residency": ("bill.pdf", PDF, "application/pdf"),
        }
    return client.post(
        "/api/verification/submissions",
        headers=auth or ctx["resident_auth"],
        data=payload,
        files=files,
    )


# --------------------------------------------------------------------------
# policy: defaults, gating predicate, reconciliation
# --------------------------------------------------------------------------

def test_default_policy_does_not_gate_and_reads_as_none(db, client):
    ctx = setup(db, client)
    status = client.get("/api/verification/me", headers=ctx["resident_auth"]).json()["data"]
    assert status["required"] is False
    assert status["status"] == "not_required"
    assert status["next_action"] == "none"
    assert status["slots"] == []

    res = client.post(
        "/api/requests",
        headers=ctx["resident_auth"],
        json={"document_type_id": ctx["doc"].id, "purpose": "Employment"},
    )
    assert res.status_code == 201, res.json()


def test_status_carries_the_registration_id_into_the_check(db, client):
    ctx = setup(db, client, policy=ALL_POLICY)
    db.add(
        ResidentProfile(
            user_id=ctx["resident"].id,
            full_name="Ana Reyes",
            address="1 Test St.",
            government_id_type="philsys",
            government_id_last4="1234",
        )
    )
    db.commit()
    # The request runs with its own session in production; expire this one so
    # the lazily-loaded relationship is read back from the database.
    db.expire_all()

    status = client.get(
        "/api/verification/me", headers=ctx["resident_auth"]
    ).json()["data"]
    assert status["registered_id"] == {
        "type": "PhilSys / National ID",
        "type_key": "philsys",
        "last4": "1234",
        "accepted_type": "PhilSys / National ID",
    }


def test_all_mode_refuses_an_unverified_submission(db, client):
    ctx = setup(db, client, policy=ALL_POLICY)
    res = client.post(
        "/api/requests",
        headers=ctx["resident_auth"],
        json={"document_type_id": ctx["doc"].id, "purpose": "Employment"},
    )
    assert res.status_code == 403, res.json()
    assert res.json()["code"] == "verification_required"


def test_selected_mode_gates_only_the_listed_service(db, client):
    ctx = setup(db, client)
    other, _v = make_document(db, ctx["barangay"], name="Business Permit")
    ctx["barangay"].verification_policy = {
        "mode": "selected",
        "required_document_type_ids": [ctx["doc"].id],
        "policy_version": 1,
    }
    db.commit()

    gated = client.post(
        "/api/requests",
        headers=ctx["resident_auth"],
        json={"document_type_id": ctx["doc"].id, "purpose": "Employment"},
    )
    assert gated.status_code == 403, gated.json()
    assert gated.json()["code"] == "verification_required"

    allowed = client.post(
        "/api/requests",
        headers=ctx["resident_auth"],
        json={"document_type_id": other.id, "purpose": "Employment"},
    )
    assert allowed.status_code == 201, allowed.json()


def test_reconciliation_only_moves_the_two_states_the_plan_defines():
    assert verification.reconciled_status("not_required", {"mode": "all"}) == "not_submitted"
    assert verification.reconciled_status("not_required", {"mode": "none"}) == "not_required"
    assert verification.reconciled_status("not_submitted", {"mode": "none"}) == "not_required"
    # Verification is never revoked by a policy change.
    assert verification.reconciled_status("verified", {"mode": "none"}) == "verified"
    assert verification.reconciled_status("verified", {"mode": "all"}) == "verified"
    assert verification.reconciled_status("pending_review", {"mode": "none"}) == "pending_review"


def test_policy_change_does_not_block_an_existing_request(db, client):
    ctx = setup(db, client)
    req = make_request(db, ctx)

    ctx["barangay"].verification_policy = ALL_POLICY
    db.commit()

    # The old request is untouched and still cancellable by its owner.
    db.refresh(req)
    assert req.status == "Submitted"
    res = client.post(f"/api/requests/{req.id}/cancel", headers=ctx["resident_auth"], json={})
    assert res.status_code == 200, res.json()

    # A new submission is gated.
    blocked = client.post(
        "/api/requests",
        headers=ctx["resident_auth"],
        json={"document_type_id": ctx["doc"].id, "purpose": "Employment"},
    )
    assert blocked.status_code == 403, blocked.json()


def test_transition_gate_refuses_review_for_an_unverified_resident(db, client):
    ctx = setup(db, client, policy=ALL_POLICY)
    req = make_request(db, ctx)

    res = client.patch(
        f"/api/requests/{req.id}/status",
        headers=ctx["staff_auth"],
        json={"status": "Under Review", "remarks": "Starting review."},
    )
    assert res.status_code == 403, res.json()
    assert res.json()["code"] == "verification_required"
    db.refresh(req)
    assert req.status == "Submitted"


def test_workflow_config_cannot_disable_the_verification_gate(db, client):
    ctx = setup(db, client, policy=ALL_POLICY)
    req = make_request(db, ctx)

    # There is no workflow key that could switch verification off: sending one
    # is refused outright rather than stored and ignored.
    res = client.patch(
        "/api/admin/barangay",
        headers=ctx["admin_auth"],
        json={"workflow_config": {"verification_required": False}},
    )
    assert res.status_code == 422, res.json()
    assert "verification_required" in str(res.json()["errors"])

    # And with a legal, permissive workflow the gate still holds.
    ok = client.patch(
        "/api/admin/barangay",
        headers=ctx["admin_auth"],
        json={"workflow_config": {"cancellation_enabled": True, "disabled_transitions": []}},
    )
    assert ok.status_code == 200, ok.json()
    still_blocked = client.patch(
        f"/api/requests/{req.id}/status",
        headers=ctx["staff_auth"],
        json={"status": "Under Review"},
    )
    assert still_blocked.status_code == 403, still_blocked.json()
    assert still_blocked.json()["code"] == "verification_required"

# --------------------------------------------------------------------------
# evidence submission
# --------------------------------------------------------------------------

def test_submission_waits_for_a_human_and_then_unlocks_requests(db, client):
    ctx = setup(db, client, policy=ALL_POLICY)

    res = submit_evidence(client, ctx)
    assert res.status_code == 200, res.json()
    assert res.json()["data"]["status"] == "pending_review"
    assert res.json()["data"]["next_action"] == "wait"

    # No automatic approval: a submitted verification stays in review.
    still_pending = client.get(
        "/api/verification/me", headers=ctx["resident_auth"]
    ).json()["data"]
    assert still_pending["status"] == "pending_review"

    # ... and the gate is still shut while it is in review.
    blocked = client.post(
        "/api/requests",
        headers=ctx["resident_auth"],
        json={"document_type_id": ctx["doc"].id, "purpose": "Employment"},
    )
    assert blocked.status_code == 403, blocked.json()

    queue = client.get(
        "/api/staff/verifications", headers=ctx["admin_auth"]
    ).json()["data"]["verifications"]
    assert len(queue) == 1
    assert queue[0]["filled"] == {
        "id_front": True,
        "id_back": False,
        "selfie": False,
        "proof_of_residency": True,
    }
    assert queue[0]["allowed_decisions"] == ["approve", "needs_resubmission", "reject"]

    decision = client.patch(
        f"/api/staff/verifications/{queue[0]['id']}",
        headers=ctx["admin_auth"],
        json={"decision": "approve"},
    )
    assert decision.status_code == 200, decision.json()
    assert decision.json()["data"]["status"] == "verified"

    db.refresh(ctx["resident"])
    assert ctx["resident"].verification_status == "verified"

    allowed = client.post(
        "/api/requests",
        headers=ctx["resident_auth"],
        json={"document_type_id": ctx["doc"].id, "purpose": "Employment"},
    )
    assert allowed.status_code == 201, allowed.json()

    notes = db.query(Notification).filter_by(user_id=ctx["resident"].id).all()
    assert any("Verified" in note.title for note in notes)


def test_every_slot_the_policy_asks_for_is_required(db, client):
    ctx = setup(db, client, policy=ALL_POLICY)
    res = submit_evidence(
        client, ctx, files={"id_front": ("id.png", PNG, "image/png")}
    )
    assert res.status_code == 422, res.json()
    assert res.json()["errors"] == {"proof_of_residency": "Attachment required"}


def test_slots_the_policy_does_not_ask_for_are_refused(db, client):
    ctx = setup(db, client, policy={"mode": "all", "policy_version": 1})
    res = submit_evidence(
        client,
        ctx,
        files={
            "id_front": ("id.png", PNG, "image/png"),
            "selfie": ("me.png", PNG, "image/png"),
        },
    )
    assert res.status_code == 422, res.json()
    assert "selfie" in res.json()["errors"]


def test_declared_type_must_match_the_bytes(db, client):
    ctx = setup(db, client, policy={"mode": "all", "policy_version": 1})
    res = submit_evidence(
        client, ctx, files={"id_front": ("id.png", PNG, "image/jpeg")}
    )
    assert res.status_code == 422, res.json()
    assert "not the type it claims" in res.json()["message"]


def test_id_type_must_be_one_the_policy_accepts(db, client):
    ctx = setup(db, client, policy={"mode": "all", "policy_version": 1})
    id_only = {"id_front": ("id.png", PNG, "image/png")}

    missing = submit_evidence(client, ctx, extra={"id_type": ""}, files=id_only)
    assert missing.status_code == 422, missing.json()
    assert "id_type" in missing.json()["errors"]

    unknown = submit_evidence(
        client, ctx, extra={"id_type": "Library Card"}, files=id_only
    )
    assert unknown.status_code == 422, unknown.json()
    assert "id_type" in unknown.json()["errors"]


def test_a_policy_that_collects_nothing_refuses_evidence(db, client):
    ctx = setup(db, client)  # default: mode none
    res = submit_evidence(client, ctx)
    assert res.status_code == 422, res.json()
    assert "does not collect identity evidence" in res.json()["message"]


def test_staff_cannot_verify_themselves(db, client):
    ctx = setup(db, client, policy=ALL_POLICY)
    res = submit_evidence(client, ctx, auth=ctx["staff_auth"])
    assert res.status_code == 403, res.json()


# --------------------------------------------------------------------------
# evidence access: permission, tenant, audit, privacy
# --------------------------------------------------------------------------

def _submitted(db, client, policy=None):
    ctx = setup(db, client, policy=policy or ALL_POLICY)
    assert submit_evidence(client, ctx).status_code == 200
    row = db.query(IdentityVerification).order_by(IdentityVerification.id.desc()).first()
    return ctx, row


def test_review_requires_the_verifications_permission(db, client):
    ctx, row = _submitted(db, client)

    listing = client.get("/api/staff/verifications", headers=ctx["staff_auth"])
    assert listing.status_code == 403, listing.json()

    evidence = client.get(
        f"/api/staff/verifications/{row.id}/evidence/id_front",
        headers=ctx["staff_auth"],
    )
    assert evidence.status_code == 403, evidence.json()

    decision = client.patch(
        f"/api/staff/verifications/{row.id}",
        headers=ctx["staff_auth"],
        json={"decision": "approve"},
    )
    assert decision.status_code == 403, decision.json()


def test_evidence_download_is_audited_and_never_a_url(db, client):
    ctx, row = _submitted(db, client)

    res = client.get(
        f"/api/staff/verifications/{row.id}/evidence/id_front",
        headers=ctx["admin_auth"],
    )
    assert res.status_code == 200, res.text
    assert res.content.startswith(b"\x89PNG")

    logs = (
        db.query(AuditLog)
        .filter_by(action="verification.evidence_viewed")
        .all()
    )
    assert len(logs) == 1
    admin = db.query(User).filter_by(email="admin.poblacion-9@example.com").first()
    assert logs[0].actor_user_id == admin.id
    assert logs[0].barangay_id == ctx["barangay"].id

    # The queue payload describes slots, never paths.
    queue = client.get("/api/staff/verifications", headers=ctx["admin_auth"])
    assert "private" not in queue.text
    assert "id_front_path" not in queue.text


def test_cross_tenant_verification_access_is_404(db, client):
    ctx_a, row = _submitted(db, client)
    ctx_b = setup(db, client, policy={"mode": "all", "policy_version": 1}, slug="la-union")

    assert client.get(
        f"/api/staff/verifications/{row.id}", headers=ctx_b["admin_auth"]
    ).status_code == 404
    assert client.get(
        f"/api/staff/verifications/{row.id}/evidence/id_front",
        headers=ctx_b["admin_auth"],
    ).status_code == 404
    assert client.patch(
        f"/api/staff/verifications/{row.id}",
        headers=ctx_b["admin_auth"],
        json={"decision": "approve"},
    ).status_code == 404


# --------------------------------------------------------------------------
# decisions: reasons, states, accounts
# --------------------------------------------------------------------------

def test_a_reason_is_required_for_resubmission_and_rejection(db, client):
    ctx, row = _submitted(db, client)

    for decision in ("needs_resubmission", "reject"):
        res = client.patch(
            f"/api/staff/verifications/{row.id}",
            headers=ctx["admin_auth"],
            json={"decision": decision},
        )
        assert res.status_code == 422, res.json()
        assert res.json()["errors"]["reason"] == "Required."
        db.refresh(row)
        assert row.status == "pending_review"


def test_invalid_state_transitions_are_refused(db, client):
    ctx, row = _submitted(db, client)

    approved = client.patch(
        f"/api/staff/verifications/{row.id}",
        headers=ctx["admin_auth"],
        json={"decision": "approve"},
    )
    assert approved.status_code == 200, approved.json()

    again = client.patch(
        f"/api/staff/verifications/{row.id}",
        headers=ctx["admin_auth"],
        json={"decision": "approve"},
    )
    assert again.status_code == 422, again.json()
    assert again.json()["code"] == "invalid_verification_transition"


def test_a_rejection_keeps_the_account_and_allows_resubmission(db, client):
    ctx, row = _submitted(db, client)

    rejected = client.patch(
        f"/api/staff/verifications/{row.id}",
        headers=ctx["admin_auth"],
        json={"decision": "reject", "reason": "The ID photo is unreadable."},
    )
    assert rejected.status_code == 200, rejected.json()
    db.refresh(ctx["resident"])
    assert ctx["resident"].verification_status == "rejected"
    assert ctx["resident"].is_active is True

    # The resident can still sign in, read the reason, and try again.
    me = client.get("/api/verification/me", headers=ctx["resident_auth"]).json()["data"]
    assert me["status"] == "rejected"
    assert me["reason"] == "The ID photo is unreadable."
    assert me["next_action"] == "submit"

    resub = client.post(
        "/api/verification/resubmissions",
        headers=ctx["resident_auth"],
        data={"id_type": "PhilID"},
        files={
            "id_front": ("id2.png", PNG, "image/png"),
            "proof_of_residency": ("bill2.pdf", PDF, "application/pdf"),
        },
    )
    assert resub.status_code == 200, resub.json()
    assert resub.json()["data"]["status"] == "pending_review"


def test_unknown_decisions_and_filters_are_refused(db, client):
    ctx, row = _submitted(db, client)

    bad_decision = client.patch(
        f"/api/staff/verifications/{row.id}",
        headers=ctx["admin_auth"],
        json={"decision": "auto_approve"},
    )
    assert bad_decision.status_code == 422, bad_decision.json()
    assert "decision" in bad_decision.json()["errors"]

    bad_filter = client.get(
        "/api/staff/verifications?status=Bogus", headers=ctx["admin_auth"]
    )
    assert bad_filter.status_code == 422, bad_filter.json()


def test_only_the_plan_transitions_are_ever_allowed():
    allowed = {
        ("not_required", "not_submitted"),
        ("not_submitted", "pending_review"),
        ("pending_review", "verified"),
        ("pending_review", "needs_resubmission"),
        ("pending_review", "rejected"),
        ("needs_resubmission", "pending_review"),
        ("rejected", "pending_review"),
        ("verified", "rejected"),
        ("verified", "expired"),
        ("expired", "pending_review"),
    }
    for current in verification.VERIFICATION_STATUSES:
        for target in verification.VERIFICATION_STATUSES:
            assert verification.can_transition(current, target) == (
                (current, target) in allowed
            ), (current, target)


# --------------------------------------------------------------------------
# admin policy publishing
# --------------------------------------------------------------------------

def test_policy_publishing_validates_and_writes_one_audit_row(db, client):
    ctx = setup(db, client)

    bad = client.patch(
        "/api/admin/barangay",
        headers=ctx["admin_auth"],
        json={"verification_policy": {"mode": "sometimes"}},
    )
    assert bad.status_code == 422, bad.json()
    assert "mode" in bad.json()["errors"]
    assert (
        db.query(AuditLog)
        .filter_by(action="verification.policy.published")
        .count()
        == 0
    )
    db.refresh(ctx["barangay"])
    assert ctx["barangay"].verification_policy is None

    unknown = client.patch(
        "/api/admin/barangay",
        headers=ctx["admin_auth"],
        json={"verification_policy": {"mode": "all", "auto_approve": True}},
    )
    assert unknown.status_code == 422, unknown.json()
    assert "auto_approve" in unknown.json()["errors"]

    good = client.patch(
        "/api/admin/barangay",
        headers=ctx["admin_auth"],
        json={
            "verification_policy": {
                "mode": "all",
                "require_proof_of_residency": True,
            }
        },
    )
    assert good.status_code == 200, good.json()
    body = good.json()["data"]["verification"]
    assert body["mode"] == "all"
    assert body["policy_version"] == 2  # the server owns the version

    logs = (
        db.query(AuditLog)
        .filter_by(action="verification.policy.published")
        .all()
    )
    assert len(logs) == 1
    assert logs[0].actor_user_id is not None
    assert "mode none -> all" in logs[0].details


def test_selected_mode_requires_document_types_of_this_barangay(db, client):
    ctx = setup(db, client)
    other = setup(db, client, slug="la-union")

    foreign = client.patch(
        "/api/admin/barangay",
        headers=ctx["admin_auth"],
        json={
            "verification_policy": {
                "mode": "selected",
                "required_document_type_ids": [other["doc"].id],
            }
        },
    )
    assert foreign.status_code == 422, foreign.json()
    assert "required_document_type_ids" in foreign.json()["errors"]

    empty = client.patch(
        "/api/admin/barangay",
        headers=ctx["admin_auth"],
        json={"verification_policy": {"mode": "selected"}},
    )
    assert empty.status_code == 422, empty.json()
    assert "required_document_type_ids" in empty.json()["errors"]


def test_saved_policy_round_trips_and_drives_the_slots(db, client):
    ctx = setup(db, client)
    client.patch(
        "/api/admin/barangay",
        headers=ctx["admin_auth"],
        json={
            "verification_policy": {
                "mode": "all",
                "require_id_back": True,
                "retention_days": 90,
            }
        },
    )

    db.refresh(ctx["barangay"])
    stored = ctx["barangay"].verification_policy
    assert stored["mode"] == "all"
    assert stored["retention_days"] == 90
    assert [slot["key"] for slot in verification.evidence_slots(stored)] == [
        "id_front",
        "id_back",
    ]

    me = client.get("/api/verification/me", headers=ctx["resident_auth"]).json()["data"]
    assert [slot["key"] for slot in me["slots"]] == ["id_front", "id_back"]
    assert me["policy"]["retention_days"] == 90


# --------------------------------------------------------------------------
# ID numbers and storage
# --------------------------------------------------------------------------

def test_an_id_number_is_only_last4_plus_a_keyed_hmac(db, client):
    ctx = setup(db, client, policy={"mode": "all", "policy_version": 1})
    res = submit_evidence(
        client,
        ctx,
        extra={"id_number": "1234-5678-9012"},
        files={"id_front": ("id.png", PNG, "image/png")},
    )
    assert res.status_code == 200, res.json()

    row = db.query(IdentityVerification).first()
    assert row.id_number_last4 == "9012"
    assert row.id_number_hmac is not None
    assert len(row.id_number_hmac) == 64
    dumped = " ".join(
        str(getattr(row, column.name)) for column in row.__table__.columns
    )
    assert "123456789012" not in dumped
    assert "1234-5678-9012" not in dumped

    body = client.get("/api/verification/me", headers=ctx["resident_auth"]).text
    assert "9012" not in body
    assert "123456789012" not in body


def test_without_a_secret_only_the_last_four_digits_are_kept(monkeypatch):
    monkeypatch.setattr(Config, "VERIFICATION_HMAC_SECRET", "", raising=False)
    digest, last4 = verification.hash_id_number("123-456-7890")
    assert digest is None
    assert last4 == "7890"


def test_evidence_helper_strips_jpeg_exif():
    from services import evidence

    app1 = b"\xff\xe1" + (16).to_bytes(2, "big") + b"Exif\x00\x00" + b"\x00" * 8
    body = b"\xff\xdb" + (4).to_bytes(2, "big") + b"\x00\x00"
    scan = b"\xff\xda" + (4).to_bytes(2, "big") + b"\x00\x00" + b"pixels"
    data = b"\xff\xd8" + app1 + body + scan
    cleaned = evidence.strip_metadata(data, evidence.JPEG)
    assert b"Exif" not in cleaned
    assert cleaned.startswith(b"\xff\xd8")
    assert cleaned.endswith(b"pixels")


# --------------------------------------------------------------------------
# registration (plan §9): consent is recorded, the state comes from the policy
# --------------------------------------------------------------------------

def _register(client, barangay, **overrides):
    payload = {
        "email": "new.resident@example.com",
        "password": "a-long-enough-passphrase",
        "full_name": "New Resident",
        "address": "Purok 3, Cabadbaran City",
        "barangay_id": barangay.id,
    }
    payload.update(overrides)
    return client.post("/api/auth/register", json=payload)


def test_registration_into_a_gated_barangay_starts_not_submitted(db, client):
    barangay = make_barangay(db, slug="gated", policy=ALL_POLICY)
    _role(db, "resident")  # self-registration needs the role to exist
    db.commit()

    res = _register(
        client,
        barangay,
        purok="Purok 3",
        birthdate="1995-04-12",
        consent_version="privacy-2026-01",
    )
    assert res.status_code == 201, res.json()
    user = db.query(User).filter_by(email="new.resident@example.com").first()
    # The policy decides the starting state — not a hardcoded `not_required`.
    assert user.verification_status == "not_submitted"
    assert user.consent_version == "privacy-2026-01"
    assert user.consent_at is not None
    assert user.resident_profile.purok == "Purok 3"
    assert user.resident_profile.birthdate.isoformat() == "1995-04-12"

    status = client.get(
        "/api/auth/me",
        headers={"Authorization": f"Bearer {res.json()['data']['token']}"},
    ).json()["data"]
    assert status["verification_status"] == "not_submitted"
    assert status["profile"]["purok"] == "Purok 3"


def test_registration_into_an_ungated_barangay_stays_not_required(db, client):
    barangay = make_barangay(db, slug="ungated")
    _role(db, "resident")
    db.commit()
    res = _register(client, barangay)
    assert res.status_code == 201, res.json()
    user = db.query(User).filter_by(email="new.resident@example.com").first()
    assert user.verification_status == "not_required"
    assert user.consent_version is None


def test_registration_refuses_an_impossible_birthdate(db, client):
    barangay = make_barangay(db, slug="dates")
    _role(db, "resident")
    db.commit()
    for bad in ("2999-01-01", "not-a-date", "1899-12-31"):
        res = _register(client, barangay, birthdate=bad)
        assert res.status_code == 422, (bad, res.json())
        assert db.query(User).filter_by(email="new.resident@example.com").first() is None


def test_profile_edit_accepts_purok_and_birthdate(db, client):
    ctx = setup(db, client)
    res = client.put(
        "/api/auth/me",
        headers=ctx["resident_auth"],
        json={"purok": "Purok 7", "birthdate": "1988-01-30"},
    )
    assert res.status_code == 200, res.json()
    profile = res.json()["data"]["profile"]
    assert profile["purok"] == "Purok 7"
    assert profile["birthdate"] == "1988-01-30"

    bad = client.put(
        "/api/auth/me", headers=ctx["resident_auth"], json={"birthdate": "3000-01-01"}
    )
    assert bad.status_code == 422
