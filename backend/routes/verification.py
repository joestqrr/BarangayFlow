"""Phase D — identity verification routes (plan section 9).

Two audiences, two routers:

- ``/api/verification/*`` — the resident's own status and evidence uploads.
- ``/api/staff/verifications/*`` — the review queue, evidence access, and
  decisions, gated on the ``verifications.review`` permission.

Every rule lives in ``services/verification.py`` (policy, state machine, gate)
and ``services/evidence.py`` (private storage, content sniffing, metadata
stripping). This module is thin on purpose: it parses, authorizes, and audits.

Evidence is never returned as a URL. A file is only readable through
``GET /api/staff/verifications/{id}/evidence/{slot}``, which checks the tenant,
checks the permission, and writes an audit row **before** the bytes leave.
"""

from __future__ import annotations

import os
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, Request
from fastapi.responses import FileResponse, JSONResponse
from sqlalchemy.orm import Session

from database import get_db
from models import (
    AuditLog,
    Barangay,
    IdentityVerification,
    Notification,
    ResidentProfile,
    User,
)
from services import evidence, verification
from services.auth import get_current_user
from services.tenancy import require_permission, tenant_of

router = APIRouter(prefix="/api/verification", tags=["verification"])
staff_router = APIRouter(prefix="/api/staff/verifications", tags=["verification"])

REVIEW = require_permission("verifications.review")

DECISIONS = {
    "approve": verification.VERIFICATION_VERIFIED,
    "needs_resubmission": verification.VERIFICATION_NEEDS_RESUBMISSION,
    "reject": verification.VERIFICATION_REJECTED,
}

REASON_REQUIRED = {"needs_resubmission", "reject"}

MEDIA_TYPES = {
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".png": "image/png",
    ".pdf": "application/pdf",
}

#: A resident may (re)submit from these states only; anything else is refused.
SUBMIT_FROM = {
    verification.VERIFICATION_NOT_SUBMITTED,
    verification.VERIFICATION_NEEDS_RESUBMISSION,
    verification.VERIFICATION_REJECTED,
    verification.VERIFICATION_EXPIRED,
}
RESUBMIT_FROM = {
    verification.VERIFICATION_NEEDS_RESUBMISSION,
    verification.VERIFICATION_REJECTED,
}


def _now():
    return datetime.now(timezone.utc)


def _error(err) -> JSONResponse:
    """Same envelope contract as the request routes."""
    body = {"success": False, "message": err[0]}
    if len(err) > 2 and err[2] is not None:
        if isinstance(err[2], dict):
            body["errors"] = err[2]
        else:
            body["code"] = err[2]
    return JSONResponse(body, status_code=err[1])


def _not_found() -> JSONResponse:
    return JSONResponse({"success": False, "message": "Not found."}, status_code=404)


async def _json_body(request: Request) -> dict:
    try:
        data = await request.json()
    except Exception:  # noqa: BLE001 - any malformed body is simply empty
        return {}
    return data if isinstance(data, dict) else {}


def _policy(db: Session, user, warnings=None):
    barangay = db.get(Barangay, tenant_of(user))
    return verification.load_policy(barangay, warnings)


def _latest(db: Session, user):
    return (
        db.query(IdentityVerification)
        .filter(IdentityVerification.user_id == user.id)
        .order_by(IdentityVerification.id.desc())
        .first()
    )


def _notify(db: Session, user, title: str, body: str) -> None:
    db.add(
        Notification(
            barangay_id=user.barangay_id,
            user_id=user.id,
            title=title,
            body=body,
        )
    )


# --------------------------------------------------------------------------
# resident
# --------------------------------------------------------------------------

@router.get("/me")
def my_verification(
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Own status, the reason if any, the next action, and the policy summary."""
    user, _role = current
    warnings: list = []
    policy = _policy(db, user, warnings)
    payload = verification.status_json(user, _latest(db, user), policy)
    if warnings:
        payload["warnings"] = warnings
    return {"success": True, "data": payload}


async def _submit(
    request: Request,
    current: tuple,
    db: Session,
    *,
    resubmit: bool,
):
    user, role = current
    if role != "resident":
        return _error(("Only resident accounts are verified.", 403))

    tenant = tenant_of(user)
    policy = _policy(db, user)
    if policy.get("mode", verification.MODE_NONE) == verification.MODE_NONE:
        return _error(
            ("This barangay does not collect identity evidence.", 422, {
                "policy": "No identity check applies to this barangay.",
            })
        )

    allowed = RESUBMIT_FROM if resubmit else SUBMIT_FROM
    # §8.7: a policy can be published while an account still says
    # ``not_required``. Reconcile it here so the resident is never dead-ended
    # between "we need your ID" and "you cannot submit it yet".
    current_status = verification.reconciled_status(user.verification_status, policy)
    if current_status != user.verification_status:
        user.verification_status = current_status
    if current_status not in allowed:
        return _error(
            (
                f"Cannot submit identity evidence while {verification.label_for(current_status).lower()}.",
                422,
                "invalid_verification_transition",
            )
        )

    form = await request.form()
    slots = verification.evidence_slots(policy)
    slot_keys = {slot["key"] for slot in slots}
    extra = set(form.keys()) - slot_keys - {"id_type", "id_number"}
    if extra:
        return _error(
            (
                "Unexpected evidence fields.",
                422,
                {key: "Not collected for this barangay." for key in sorted(extra)},
            )
        )

    errors: dict = {}
    id_type = (form.get("id_type") or "").strip() or None
    accepted = list(policy.get("accepted_id_types") or [])
    if id_type:
        matched = verification.match_id_type(id_type, accepted)
        if matched is None:
            errors["id_type"] = "Choose one of the accepted ID types."
        else:
            id_type = matched
    if slots and not id_type:
        errors["id_type"] = "Tell us which ID you are submitting."

    files = {}
    for slot in slots:
        upload = form.get(slot["key"])
        if upload is None or not getattr(upload, "filename", ""):
            errors[slot["key"]] = "Attachment required"
        else:
            files[slot["key"]] = upload
    if errors:
        return _error(("Please complete the required evidence.", 422, errors))

    id_number = (form.get("id_number") or "").strip() or None
    if id_number is not None and len("".join(ch for ch in id_number if ch.isdigit())) < 4:
        return _error(("Enter the number on the ID.", 422, {"id_number": "Too short."}))

    now = _now()
    record = IdentityVerification(
        user_id=user.id,
        barangay_id=tenant,
        policy_version=verification.policy_version_of(policy),
        status=verification.VERIFICATION_PENDING,
        id_type=id_type,
        submitted_at=now,
        created_at=now,
    )
    db.add(record)
    db.flush()  # id for the storage path

    saved: list = []
    try:
        for key, upload in files.items():
            relative, err = await evidence.save_evidence(upload, tenant, record.id, key)
            if err is not None:
                evidence.purge(saved)
                db.rollback()
                return _error(err)
            setattr(record, verification.column_for(key), relative)
            saved.append(relative)

        if id_number is not None:
            digest, last4 = verification.hash_id_number(id_number)
            record.id_number_hmac = digest
            record.id_number_last4 = last4

        user.verification_status = verification.VERIFICATION_PENDING
        db.add(
            AuditLog(
                barangay_id=tenant,
                actor_user_id=user.id,
                action="verification.resubmitted" if resubmit else "verification.submitted",
                details=f"verification {record.id}: " + ", ".join(sorted(files)),
            )
        )
        _notify(
            db,
            user,
            "Identity check submitted",
            "We received your documents. Barangay staff will review them.",
        )
        db.commit()
    except Exception:  # pragma: no cover - storage/DB failure must not leak files
        evidence.purge(saved)
        db.rollback()
        raise

    db.refresh(record)
    return {
        "success": True,
        "message": "Identity evidence submitted for review.",
        "data": verification.status_json(user, record, policy),
    }


@router.post("/submissions")
async def submit_identity(
    request: Request,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return await _submit(request, current, db, resubmit=False)


@router.post("/resubmissions")
async def resubmit_identity(
    request: Request,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return await _submit(request, current, db, resubmit=True)


# --------------------------------------------------------------------------
# staff review
# --------------------------------------------------------------------------

def _filled(row) -> dict:
    return {
        slot["key"]: bool(getattr(row, slot["column"], None))
        for slot in verification.EVIDENCE_SLOTS
    }


def _queue_item(db: Session, row) -> dict:
    resident = db.get(User, row.user_id)
    profile = (
        db.query(ResidentProfile).filter(ResidentProfile.user_id == row.user_id).first()
    )
    return {
        "id": row.id,
        "user_id": row.user_id,
        "email": resident.email if resident else None,
        "full_name": profile.full_name if profile else None,
        "purok": profile.purok if profile else None,
        "status": row.status,
        "status_label": verification.label_for(row.status),
        "id_type": row.id_type,
        "id_number_last4": row.id_number_last4,
        "policy_version": row.policy_version,
        "match_score": row.match_score,
        "submitted_at": row.submitted_at.isoformat() if row.submitted_at else None,
        "reviewed_at": row.reviewed_at.isoformat() if row.reviewed_at else None,
        "decision_reason": row.decision_reason,
        "filled": _filled(row),
        "allowed_decisions": [
            decision
            for decision, target in DECISIONS.items()
            if verification.can_transition(row.status, target)
        ],
    }


def _tenant_row(db: Session, user, verification_id):
    """A verification in the caller's barangay, else None (404 either way)."""
    tenant = tenant_of(user)
    row = db.get(IdentityVerification, verification_id)
    if row is None or row.barangay_id != tenant:
        return None, tenant
    return row, tenant


@staff_router.get("")
def list_verifications(
    status: str | None = None,
    current: tuple = Depends(REVIEW),
    db: Session = Depends(get_db),
):
    user, _role = current
    tenant = tenant_of(user)
    query = db.query(IdentityVerification).filter(
        IdentityVerification.barangay_id == tenant
    )
    if status:
        if status not in verification.VERIFICATION_STATUSES:
            return _error(("Unknown verification status.", 422, {"status": "Unknown."}))
        query = query.filter(IdentityVerification.status == status)
    rows = (
        query.order_by(IdentityVerification.submitted_at.desc())
        .limit(200)
        .all()
    )
    return {
        "success": True,
        "data": {
            "verifications": [_queue_item(db, row) for row in rows],
            "statuses": [
                {
                    "key": key,
                    "label": verification.STATUS_LABELS[key],
                }
                for key in verification.VERIFICATION_STATUSES
            ],
        },
    }


@staff_router.get("/{verification_id}")
def get_verification(
    verification_id: int,
    current: tuple = Depends(REVIEW),
    db: Session = Depends(get_db),
):
    user, _role = current
    row, tenant = _tenant_row(db, user, verification_id)
    if row is None:
        return _not_found()
    policy = _policy(db, user)
    item = _queue_item(db, row)
    item["slots"] = verification.evidence_slots(policy)
    item["policy"] = verification.policy_summary(policy)
    return {"success": True, "data": item}


@staff_router.get("/{verification_id}/evidence/{slot}")
def get_evidence(
    verification_id: int,
    slot: str,
    current: tuple = Depends(REVIEW),
    db: Session = Depends(get_db),
):
    """The only way to read evidence: authorized, tenant-scoped, audited."""
    user, _role = current
    row, tenant = _tenant_row(db, user, verification_id)
    if row is None:
        return _not_found()
    column = verification.column_for(slot)
    if column is None:
        return _not_found()
    relative = getattr(row, column, None)
    if not relative:
        return _not_found()
    path = evidence.absolute_path(relative)
    if path is None or not os.path.isfile(path):
        return JSONResponse(
            {"success": False, "message": "Evidence file is missing."}, status_code=410
        )

    db.add(
        AuditLog(
            barangay_id=tenant,
            actor_user_id=user.id,
            action="verification.evidence_viewed",
            details=f"verification {row.id} slot {slot}",
        )
    )
    db.commit()

    extension = os.path.splitext(path)[1].lower()
    return FileResponse(
        path,
        media_type=MEDIA_TYPES.get(extension, "application/octet-stream"),
        filename=f"{slot}-{row.id}{extension}",
    )


@staff_router.patch("/{verification_id}")
async def decide(
    verification_id: int,
    request: Request,
    current: tuple = Depends(REVIEW),
    db: Session = Depends(get_db),
):
    """Approve, ask for resubmission, or reject — with a reason where required."""
    user, _role = current
    row, tenant = _tenant_row(db, user, verification_id)
    if row is None:
        return _not_found()

    data = await _json_body(request)
    decision = (data.get("decision") or "").strip()
    if decision not in DECISIONS:
        return _error(
            (
                "Choose approve, needs_resubmission, or reject.",
                422,
                {"decision": "Unknown decision."},
            )
        )
    target = DECISIONS[decision]
    reason = (data.get("reason") or "").strip() or None

    if not verification.can_transition(row.status, target):
        return _error(
            (
                verification.refusal_message(row.status, target),
                422,
                "invalid_verification_transition",
            )
        )
    if decision in REASON_REQUIRED and not reason:
        return _error(
            ("A reason is required for this decision.", 422, {"reason": "Required."})
        )

    resident = db.get(User, row.user_id)
    if resident is None:  # pragma: no cover - cascade deletes the row with the user
        return _not_found()

    now = _now()
    row.status = target
    row.reviewer_user_id = user.id
    row.reviewed_at = now
    row.decision_reason = reason
    resident.verification_status = target

    db.add(
        AuditLog(
            barangay_id=tenant,
            actor_user_id=user.id,
            action="verification.decided",
            details=f"verification {row.id}: {target}"
            + (f" — {reason}" if reason else ""),
        )
    )
    _notify(
        db,
        resident,
        f"Identity check: {verification.label_for(target)}",
        reason or "Barangay staff reviewed your documents.",
    )
    db.commit()
    db.refresh(row)

    return {
        "success": True,
        "message": f"Verification marked {verification.label_for(target).lower()}.",
        "data": _queue_item(db, row),
    }