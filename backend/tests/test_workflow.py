"""Phase C: per-barangay workflow configuration (plan sections 7, 13).

The tests build their own tenant, users, and requests so every case is
independent of the seed and of the Phase A/B factories. Fictional data only.
"""

import pytest

from models import (
    STATUSES,
    VALID_TRANSITIONS,
    AuditLog,
    Barangay,
    DocumentRequest,
    DocumentType,
    DocumentTypeVersion,
    Notification,
    RequestStatusHistory,
    Role,
    User,
)
from services import workflow
from services.auth import hash_password

PASSWORD = "Password123!"
TERMINAL = {"Completed", "Rejected", "Cancelled"}
REMARK_TARGETS = {"Needs Correction", "Rejected"}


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


def make_barangay(db, name="Poblacion 9", slug="poblacion-9", prefix="POB9", config=None):
    barangay = Barangay(
        name=name,
        slug=slug,
        city_municipality="Cabadbaran City",
        province="Agusan del Norte",
        reference_prefix=prefix,
        is_active=True,
        accepting_registrations=True,
        workflow_config=config,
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


def make_request(db, ctx, status, reference=None):
    """A request parked at ``status`` with no required attachment slots."""
    ctx["seq"] += 1
    req = DocumentRequest(
        reference_number=reference or f"{ctx['barangay'].reference_prefix}-2026-{ctx['seq']:06d}",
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
    )
    db.add(req)
    db.flush()
    db.add(
        RequestStatusHistory(
            request_id=req.id,
            actor_user_id=ctx["resident"].id,
            prev_status=None,
            new_status="Submitted",
            remarks=None,
        )
    )
    # A request exists before anyone acts on it, exactly as in production;
    # a refused route may roll the session back.
    db.commit()
    return req


def _login(client, email):
    res = client.post("/api/auth/login", json={"email": email, "password": PASSWORD})
    assert res.status_code == 200, res.json()
    return {"Authorization": f"Bearer {res.json()['data']['token']}"}


def setup_tenant(db, client, config=None, name="Poblacion 9", slug="poblacion-9", prefix="POB9"):
    """One tenant with a resident, staff, admin, and a published service."""
    barangay = make_barangay(db, name=name, slug=slug, prefix=prefix, config=config)
    resident = make_account(db, f"resident.{slug}@example.com", "resident", barangay)
    make_account(db, f"staff.{slug}@example.com", "staff", barangay)
    make_account(db, f"admin.{slug}@example.com", "admin", barangay)
    doc, version = make_document(db, barangay)
    db.commit()
    return {
        "barangay": barangay,
        "resident": resident,
        "doc": doc,
        "version": version,
        "seq": 0,
        "slug": slug,
        "resident_auth": _login(client, f"resident.{slug}@example.com"),
        "staff_auth": _login(client, f"staff.{slug}@example.com"),
        "admin_auth": _login(client, f"admin.{slug}@example.com"),
    }


def set_config(db, ctx, config):
    """Persist a configuration directly, bypassing the API."""
    ctx["barangay"].workflow_config = config
    db.commit()
    db.refresh(ctx["barangay"])
    return ctx["barangay"]


def _patch_config(client, headers, payload):
    return client.patch("/api/admin/barangay", headers=headers, json={"workflow_config": payload})


def _move(client, headers, req_id, target, remarks=None, pickup=None):
    body = {"status": target}
    if remarks is not None:
        body["remarks"] = remarks
    if pickup is not None:
        body["pickup_instructions"] = pickup
    return client.patch(f"/api/requests/{req_id}/status", headers=headers, json=body)


def _transition_body(target):
    """Minimum payload a legal move into ``target`` needs."""
    body = {}
    if target in REMARK_TARGETS:
        body["remarks"] = "Reason for the resident."
    if target == "Ready for Pickup":
        body["pickup"] = "Window 2, 8am-5pm."
    return body


# --------------------------------------------------------------------------
# defaults and the effective map
# --------------------------------------------------------------------------

def test_default_config_is_identity_and_matches_canonical_map(db):
    config = workflow.load_config(None)
    assert config["status_labels"] == {status: status for status in STATUSES}
    assert config["cancellation_enabled"] is True
    assert config["disabled_transitions"] == []
    assert config["required_remarks"]["Needs Correction"] is True
    assert config["required_remarks"]["Rejected"] is True
    assert config["required_remarks"]["Processing"] is False
    assert workflow.effective_transitions(config) == {
        source: set(targets) for source, targets in VALID_TRANSITIONS.items()
    }


def test_load_config_degrades_a_broken_blob_to_defaults_with_warnings():
    class Broken:
        workflow_config = {"status_labels": "not-a-map", "nonsense": 1}

    warnings = []
    config = workflow.load_config(Broken(), warnings)
    assert config["status_labels"] == {status: status for status in STATUSES}
    assert config["cancellation_enabled"] is True
    assert warnings, "a degraded read must record why"
    assert any("nonsense" in w for w in warnings)


def test_load_config_never_lets_a_blob_lower_the_remarks_floor():
    class Edited:
        workflow_config = {"required_remarks": {"Needs Correction": False, "Rejected": False}}

    config = workflow.load_config(Edited())
    assert config["required_remarks"]["Needs Correction"] is True
    assert config["required_remarks"]["Rejected"] is True


# --------------------------------------------------------------------------
# the transition matrix
# --------------------------------------------------------------------------

def test_full_transition_matrix_for_a_default_barangay(client, db):
    """Every canonical pair, allowed or refused, through the status route."""
    ctx = setup_tenant(db, client)
    headers = ctx["staff_auth"]
    checked = 0
    for source in STATUSES:
        for target in STATUSES:
            req = make_request(db, ctx, source)
            res = _move(client, headers, req.id, target, **_transition_body(target))
            allowed = target in VALID_TRANSITIONS[source]
            if allowed:
                assert res.status_code == 200, (source, target, res.json())
                assert res.json()["data"]["status"] == target
            else:
                assert res.status_code == 422, (source, target, res.json())
                assert res.json().get("code") == "invalid_transition", (source, target)
            checked += 1
    assert checked == len(STATUSES) ** 2 == 64


def test_disabled_transition_is_refused_with_configured_labels(client, db):
    ctx = setup_tenant(
        db,
        client,
        config={
            "status_labels": {"Under Review": "For Review"},
            "disabled_transitions": [["Under Review", "Processing"]],
        },
    )
    req = make_request(db, ctx, "Under Review")
    res = _move(client, ctx["staff_auth"], req.id, "Processing")
    assert res.status_code == 422
    assert res.json()["code"] == "invalid_transition"
    # The message uses the barangay's wording, not the canonical key.
    assert "For Review" in res.json()["message"]
    assert "Cannot move from For Review to Processing in this barangay." == res.json()["message"]

    # The rest of the pipeline is intact.
    other = make_request(db, ctx, "Under Review")
    assert _move(client, ctx["staff_auth"], other.id, "Rejected", remarks="No.").status_code == 200


def test_resubmit_honours_a_disabled_needs_correction_transition(client, db):
    ctx = setup_tenant(
        db,
        client,
        config={"disabled_transitions": [["Needs Correction", "Under Review"]]},
    )
    req = make_request(db, ctx, "Needs Correction")
    before_purpose = req.purpose
    res = client.post(
        f"/api/requests/{req.id}/resubmit",
        headers=ctx["resident_auth"],
        json={"purpose": "A changed purpose"},
    )
    assert res.status_code == 422
    assert res.json()["code"] == "invalid_transition"
    # A refused resubmit must not leave the edit behind.
    db.expire_all()
    stored = db.get(DocumentRequest, req.id)
    assert stored.status == "Needs Correction"
    assert stored.purpose == before_purpose


def test_cancellation_disabled_blocks_resident_and_staff(client, db):
    ctx = setup_tenant(db, client, config={"cancellation_enabled": False})

    mine = make_request(db, ctx, "Submitted")
    res = client.post(f"/api/requests/{mine.id}/cancel", headers=ctx["resident_auth"], json={})
    assert res.status_code == 422
    assert res.json()["code"] == "invalid_transition"
    assert "Cancellation is not available" in res.json()["message"]

    staff_cancel = make_request(db, ctx, "Under Review")
    res = client.post(f"/api/requests/{staff_cancel.id}/cancel", headers=ctx["staff_auth"], json={})
    assert res.status_code == 422
    assert res.json()["code"] == "invalid_transition"

    # Everything else still works.
    live = make_request(db, ctx, "Submitted")
    assert _move(client, ctx["staff_auth"], live.id, "Under Review").status_code == 200


def test_cancellation_enabled_still_cancels(client, db):
    ctx = setup_tenant(db, client)
    req = make_request(db, ctx, "Submitted")
    res = client.post(f"/api/requests/{req.id}/cancel", headers=ctx["resident_auth"], json={})
    assert res.status_code == 200, res.json()
    assert res.json()["data"]["status"] == "Cancelled"


def test_remarks_floor_cannot_be_lowered_but_can_be_raised(client, db):
    ctx = setup_tenant(db, client)
    lowered = _patch_config(
        client,
        ctx["admin_auth"],
        {"required_remarks": {"Needs Correction": False}},
    )
    assert lowered.status_code == 422
    assert "required_remarks.Needs Correction" in lowered.json()["errors"]

    raised = _patch_config(
        client,
        ctx["admin_auth"],
        {"required_remarks": {"Processing": True}},
    )
    assert raised.status_code == 200, raised.json()

    req = make_request(db, ctx, "Under Review")
    silent = _move(client, ctx["staff_auth"], req.id, "Processing")
    assert silent.status_code == 422
    assert silent.json()["code"] == "remarks_required"

    with_note = _move(client, ctx["staff_auth"], req.id, "Processing", remarks="Approved by the captain.")
    assert with_note.status_code == 200, with_note.json()


# --------------------------------------------------------------------------
# validation
# --------------------------------------------------------------------------

@pytest.mark.parametrize(
    "payload, key",
    [
        ({"branding": {"logo": "x"}}, "workflow_config"),
        ({"status_labels": {"Ready": "Done"}}, "status_labels.Ready"),
        ({"status_labels": {"Under Review": ""}}, "status_labels.Under Review"),
        ({"status_labels": {"Under Review": "x" * 41}}, "status_labels.Under Review"),
        (
            {"status_labels": {"Under Review": "Processing"}},
            "status_labels.Under Review",
        ),
        (
            {"disabled_transitions": [["Under Review", "Completed"]]},
            "disabled_transitions[0]",
        ),
        (
            {"disabled_transitions": [["Completed", "Processing"]]},
            "disabled_transitions[0]",
        ),
        ({"cancellation_enabled": "yes"}, "cancellation_enabled"),
        ({"required_remarks": {"Rejected": False}}, "required_remarks.Rejected"),
        ({"required_remarks": {"Refunded": True}}, "required_remarks.Refunded"),
    ],
)
def test_invalid_configuration_is_refused_and_not_saved(client, db, payload, key):
    ctx = setup_tenant(db, client)
    res = _patch_config(client, ctx["admin_auth"], payload)
    assert res.status_code == 422, res.json()
    assert key in res.json()["errors"], res.json()
    db.expire_all()
    assert db.get(Barangay, ctx["barangay"].id).workflow_config is None
    assert db.query(AuditLog).filter_by(action="workflow.published").count() == 0


def test_duplicate_labels_are_refused(client, db):
    ctx = setup_tenant(db, client)
    res = _patch_config(
        client,
        ctx["admin_auth"],
        {"status_labels": {"Under Review": "In Progress", "Processing": "in progress"}},
    )
    assert res.status_code == 422
    assert "status_labels.Processing" in res.json()["errors"]


# --------------------------------------------------------------------------
# stranding
# --------------------------------------------------------------------------

def test_stranding_a_status_that_holds_an_active_request(client, db):
    ctx = setup_tenant(db, client)
    make_request(db, ctx, "Under Review")
    db.commit()
    res = _patch_config(
        client,
        ctx["admin_auth"],
        {
            "disabled_transitions": [
                ["Under Review", "Processing"],
                ["Under Review", "Needs Correction"],
                ["Under Review", "Rejected"],
            ]
        },
    )
    assert res.status_code == 422, res.json()
    message = res.json()["errors"]["disabled_transitions"]
    assert "Under Review" in message


def test_disabling_review_is_refused_even_with_no_requests(client, db):
    """The next submission would strand: cancellation is not a workflow."""
    ctx = setup_tenant(db, client)
    assert db.query(DocumentRequest).count() == 0
    res = _patch_config(
        client,
        ctx["admin_auth"],
        {"disabled_transitions": [["Submitted", "Under Review"]]},
    )
    assert res.status_code == 422, res.json()
    assert "Submitted" in res.json()["errors"]["disabled_transitions"]


def test_a_config_that_only_leaves_completion_paths_is_accepted(client, db):
    ctx = setup_tenant(db, client)
    res = _patch_config(
        client,
        ctx["admin_auth"],
        {
            "cancellation_enabled": False,
            # Needs Correction becomes unreachable; the happy path still ends.
            "disabled_transitions": [
                ["Under Review", "Needs Correction"],
                ["Processing", "Needs Correction"],
                ["Ready for Pickup", "Needs Correction"],
            ],
        },
    )
    assert res.status_code == 200, res.json()
    effective = workflow.effective_transitions(res.json()["data"]["workflow"])
    assert effective["Submitted"] == {"Under Review"}
    assert effective["Under Review"] == {"Processing", "Rejected"}
    assert "Completed" in effective["Ready for Pickup"]


def test_stranding_refusal_names_the_configured_label(client, db):
    ctx = setup_tenant(db, client, config={"status_labels": {"Under Review": "For Review"}})
    make_request(db, ctx, "Under Review")
    db.commit()
    res = _patch_config(
        client,
        ctx["admin_auth"],
        {
            "disabled_transitions": [
                ["Under Review", "Processing"],
                ["Under Review", "Needs Correction"],
                ["Under Review", "Rejected"],
            ]
        },
    )
    assert res.status_code == 422
    # The stranded status is reported with the label staff actually see.
    assert "For Review" in res.json()["errors"]["disabled_transitions"]


# --------------------------------------------------------------------------
# a config change rewrites nothing
# --------------------------------------------------------------------------

def test_publishing_a_config_rewrites_no_request(client, db):
    ctx = setup_tenant(db, client)
    req = make_request(db, ctx, "Under Review")
    req.form_data = {"complete_address": "18 Sampaguita St."}
    db.commit()
    db.refresh(req)
    before = (
        req.status,
        dict(req.terms_snapshot),
        dict(req.form_data),
        db.query(RequestStatusHistory).filter_by(request_id=req.id).count(),
        db.query(Notification).filter_by(request_id=req.id).count(),
    )

    res = _patch_config(
        client,
        ctx["admin_auth"],
        {
            "status_labels": {"Under Review": "For Review"},
            "required_remarks": {"Processing": True},
            "cancellation_enabled": False,
        },
    )
    assert res.status_code == 200, res.json()

    db.expire_all()
    after_req = db.get(DocumentRequest, req.id)
    after = (
        after_req.status,
        dict(after_req.terms_snapshot),
        dict(after_req.form_data),
        db.query(RequestStatusHistory).filter_by(request_id=req.id).count(),
        db.query(Notification).filter_by(request_id=req.id).count(),
    )
    assert before == after
    # And the new wording is live for the same, untouched request.
    detail = client.get(f"/api/requests/{req.id}", headers=ctx["staff_auth"]).json()["data"]
    assert detail["status"] == "Under Review"
    assert detail["status_label"] == "For Review"


# --------------------------------------------------------------------------
# audit and traceability
# --------------------------------------------------------------------------

def test_each_successful_publish_writes_one_audit_row(client, db):
    ctx = setup_tenant(db, client)
    res = _patch_config(client, ctx["admin_auth"], {"status_labels": {"Under Review": "For Review"}})
    assert res.status_code == 200
    rows = db.query(AuditLog).filter_by(action="workflow.published").all()
    assert len(rows) == 1
    assert rows[0].actor_user_id is not None
    assert rows[0].barangay_id == ctx["barangay"].id
    assert "For Review" in rows[0].details

    # A refused save adds nothing.
    refused = _patch_config(client, ctx["admin_auth"], {"status_labels": {"Under Review": ""}})
    assert refused.status_code == 422
    db.expire_all()
    assert db.query(AuditLog).filter_by(action="workflow.published").count() == 1


def test_every_transition_records_actor_and_timestamp(client, db):
    ctx = setup_tenant(db, client)
    req = make_request(db, ctx, "Submitted")
    assert _move(client, ctx["staff_auth"], req.id, "Under Review").status_code == 200
    db.expire_all()
    row = (
        db.query(RequestStatusHistory)
        .filter_by(request_id=req.id, new_status="Under Review")
        .one()
    )
    assert row.actor_user_id is not None
    assert row.created_at is not None
    assert row.prev_status == "Submitted"


# --------------------------------------------------------------------------
# tenancy and permissions
# --------------------------------------------------------------------------

def test_config_routes_are_permission_gated(client, db):
    ctx = setup_tenant(db, client)
    assert client.get("/api/admin/barangay", headers=ctx["resident_auth"]).status_code == 403
    assert client.get("/api/admin/barangay", headers=ctx["staff_auth"]).status_code == 403
    assert _patch_config(client, ctx["resident_auth"], {}).status_code == 403
    assert client.get("/api/admin/barangay", headers=ctx["admin_auth"]).status_code == 200


def test_super_admin_is_refused_on_a_barangay_route(client, db):
    ctx = setup_tenant(db, client)
    make_account(db, "platform@example.com", "super_admin", None)
    db.commit()
    headers = _login(client, "platform@example.com")
    assert client.get("/api/admin/barangay", headers=headers).status_code == 403
    assert _patch_config(client, headers, {}).status_code == 403


def test_a_body_cannot_name_another_tenant(client, db):
    ctx = setup_tenant(db, client)
    other = make_barangay(db, name="La Union", slug="la-union", prefix="LAU")
    db.commit()
    res = client.patch(
        "/api/admin/barangay",
        headers=ctx["admin_auth"],
        json={"barangay_id": other.id, "workflow_config": {}},
    )
    assert res.status_code == 404
    db.expire_all()
    assert db.get(Barangay, other.id).workflow_config is None


def test_unsupported_fields_are_rejected_not_ignored(client, db):
    ctx = setup_tenant(db, client)
    res = client.patch(
        "/api/admin/barangay",
        headers=ctx["admin_auth"],
        json={"workflow_config": {}, "reference_prefix": "XYZ"},
    )
    assert res.status_code == 422
    assert "reference_prefix" in res.json()["errors"]
    db.expire_all()
    assert db.get(Barangay, ctx["barangay"].id).reference_prefix == "POB9"


# --------------------------------------------------------------------------
# labels on the wire
# --------------------------------------------------------------------------

def test_request_payloads_carry_labels_and_allowed_transitions(client, db):
    ctx = setup_tenant(db, client, config={"status_labels": {"Under Review": "For Review"}})
    req = make_request(db, ctx, "Submitted")
    data = client.get(f"/api/requests/{req.id}", headers=ctx["staff_auth"]).json()["data"]
    assert data["status"] == "Submitted"  # key stays canonical
    assert data["status_label"] == "Submitted"
    targets = {t["status"]: t for t in data["allowed_transitions"]}
    assert set(targets) == {"Under Review", "Cancelled"}
    assert targets["Under Review"]["label"] == "For Review"
    assert targets["Under Review"]["requires_remarks"] is False

    listed = client.get("/api/requests", headers=ctx["staff_auth"]).json()["data"]["items"][0]
    assert listed["status_label"] == "Submitted"
    assert listed["allowed_transitions"]

    # A resident sees the same labels on their own request.
    mine = client.get(f"/api/requests/{req.id}", headers=ctx["resident_auth"]).json()["data"]
    assert mine["status_label"] == "Submitted"


def test_notifications_use_the_configured_label(client, db):
    ctx = setup_tenant(db, client, config={"status_labels": {"Under Review": "For Review"}})
    req = make_request(db, ctx, "Submitted")
    assert _move(client, ctx["staff_auth"], req.id, "Under Review").status_code == 200
    db.expire_all()
    note = db.query(Notification).filter_by(request_id=req.id, user_id=ctx["resident"].id).one()
    assert "for review" in note.title.lower()


# --------------------------------------------------------------------------
# seed
# --------------------------------------------------------------------------

def test_seed_ships_two_valid_different_pilot_configs(db):
    from seed import PILOT_PREFIXES, seed_all

    seed_all(db)
    db.expire_all()
    p9 = db.query(Barangay).filter_by(name="Poblacion 9").one()
    lu = db.query(Barangay).filter_by(name="La Union").one()

    p9_config = workflow.load_config(p9)
    lu_config = workflow.load_config(lu)
    assert p9_config != lu_config
    assert p9_config["status_labels"]["Under Review"] == "For Review"
    assert p9_config["status_labels"]["Ready for Pickup"] == "Ready for Claim"
    assert p9_config["cancellation_enabled"] is True
    assert lu_config["status_labels"]["Under Review"] == "Under Review"
    assert lu_config["cancellation_enabled"] is False
    assert workflow.remarks_required(lu_config, "Processing") is True

    for barangay, config in ((p9, p9_config), (lu, lu_config)):
        _, errors = workflow.validate_config(config, db, barangay.id)
        assert errors == {}
        assert workflow.stranding_errors(db, barangay.id, config) == []

    # Untouched pilot tenants keep the defaults.
    bayang = db.query(Barangay).filter_by(name="Bay-ang").one()
    assert bayang.workflow_config is None
    assert len(PILOT_PREFIXES) == 5

    # Seeding twice is identical.
    first = (dict(p9.workflow_config), dict(lu.workflow_config))
    seed_all(db)
    db.expire_all()
    second = (
        dict(db.query(Barangay).filter_by(name="Poblacion 9").one().workflow_config),
        dict(db.query(Barangay).filter_by(name="La Union").one().workflow_config),
    )
    assert first == second
