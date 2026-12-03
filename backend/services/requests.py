"""Request workflow service: reference numbers, transitions, files.

Enforces docs/requirements.md section 5 on the backend — the Flutter UI
can never bypass these rules.

Phase C moved the *policy* half of that into ``services/workflow.py``: this
module still owns the mechanics (history, notification, audit, persistence),
but every status change — status PATCH, resubmit, cancel — asks the same
authority which moves are allowed and what a status is called in this
barangay.
"""

import os
import re
import uuid
from datetime import datetime, timezone

from fastapi import UploadFile
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from config import Config
from models import (
    VALID_TRANSITIONS,
    AuditLog,
    DocumentRequest,
    DocumentType,
    Notification,
    RequestAttachment,
    RequestStatusHistory,
)
from services import catalog, request_limits, verification, workflow

ALLOWED_MIME = {
    "image/jpeg": ".jpg",
    "image/png": ".png",
    "application/pdf": ".pdf",
}

# Extensions that satisfy each accepted MIME type (a JPEG may be declared as
# either .jpg or .jpeg).
MIME_EXTENSIONS = {
    "image/jpeg": ("jpg", "jpeg"),
    "image/png": ("png",),
    "application/pdf": ("pdf",),
}


def sniff_mime(raw: bytes) -> str | None:
    """Identify an upload from its leading bytes.

    Multipart clients (Flutter's ``http`` package included) label every part
    ``application/octet-stream`` unless told otherwise, so the declared
    Content-Type cannot be trusted. The bytes are what the server actually
    serves back later, and they are what decides the stored extension.
    """
    if raw.startswith(b"\x89PNG\r\n\x1a\n"):
        return "image/png"
    if raw.startswith(b"\xff\xd8\xff"):
        return "image/jpeg"
    if raw.startswith(b"%PDF-"):
        return "application/pdf"
    return None


def _secure_filename(name: str) -> str:
    name = (name or "").strip().replace("\\", "/").split("/")[-1]
    name = re.sub(r"[^A-Za-z0-9._-]", "_", name).strip("._")
    return name or "file"


def max_upload_bytes() -> int:
    """Upload cap from MAX_UPLOAD_MB (default 5). Read live so staging can
    override it without a code change."""
    try:
        return int(getattr(Config, "MAX_UPLOAD_MB", 5)) * 1024 * 1024
    except (TypeError, ValueError):
        return 5 * 1024 * 1024


def max_upload_mb() -> int:
    return max_upload_bytes() // (1024 * 1024)


# Statuses a resident may attach files in (plus staff any time).
RESIDENT_ATTACHABLE = {"Submitted", "Under Review", "Needs Correction"}
# Staff roles for review endpoints.
REVIEW_ROLES = ("staff", "admin")


def make_reference(prefix: str | None, year: int, request_id: int) -> str:
    """Per-barangay reference prefix + the globally unique request id.

    The id keeps references collision-free, so no per-tenant counter is
    needed. Existing references are never rewritten.
    """
    clean = re.sub(r"[^A-Za-z0-9]", "", prefix or "")[:12] or "BF"
    return f"{clean.upper()}-{year}-{request_id:06d}"


def reference_prefix_for(db: Session, barangay_id) -> str:
    """Prefix from the request's barangay, falling back to the global BF."""
    if barangay_id is not None:
        from models import Barangay

        barangay = db.get(Barangay, barangay_id)
        if barangay is not None and barangay.reference_prefix:
            return barangay.reference_prefix
    return "BF"


def request_json(req: DocumentRequest, include_resident: bool = False, config=None) -> dict:
    """Wire shape of a request.

    ``status`` stays the canonical key — every filter, stored row, and history
    column keeps it. Phase C adds ``status_label`` (the barangay's wording)
    and ``allowed_transitions`` (the server's decision on what may happen
    next), so the Flutter client never re-implements the map.

    ``config`` lets a list route resolve the tenant's workflow once instead of
    once per row.
    """
    snapshot = req.terms_snapshot if isinstance(req.terms_snapshot, dict) else {}
    if config is None:
        config = workflow.load_config(getattr(req, "barangay", None))
    data = {
        "id": req.id,
        "reference_number": req.reference_number,
        "document_type_id": req.document_type_id,
        "document_type_version_id": req.document_type_version_id,
        # The name the resident actually saw, even if the type was renamed.
        "document_type": (
            req.document_type_name_snapshot
            or snapshot.get("name")
            or (req.document_type.name if req.document_type else None)
        ),
        "purpose": req.purpose,
        "request_type": req.request_type,
        "status": req.status,
        "status_label": workflow.label_for(config, req.status),
        "allowed_transitions": workflow.allowed_for(config, req.status),
        "staff_remarks": req.staff_remarks,
        "pickup_instructions": req.pickup_instructions,
        "form_data": req.form_data if isinstance(req.form_data, dict) else {},
        "requirements": catalog.request_requirements(req),
        "requirements_complete": bool(req.requirements_complete),
        "terms": snapshot,
        "created_at": req.created_at.isoformat() if req.created_at else None,
        "updated_at": req.updated_at.isoformat() if req.updated_at else None,
        "attachments": [
            {
                "id": a.id,
                "file_name": a.file_name,
                "mime_type": a.mime_type,
                "size_bytes": a.size_bytes,
                "requirement_key": a.requirement_key,
            }
            for a in req.attachments
        ],
    }
    if include_resident:
        profile = req.resident.resident_profile if req.resident else None
        data["resident"] = {
            "id": req.resident_user_id,
            "email": req.resident.email if req.resident else None,
            "full_name": profile.full_name if profile else None,
        }
    return data


def _record_history(db: Session, req, actor_id, prev, new, remarks):
    db.add(
        RequestStatusHistory(
            request_id=req.id,
            actor_user_id=actor_id,
            prev_status=prev,
            new_status=new,
            remarks=remarks,
        )
    )


# One explanatory sentence per canonical target status. The *title* is built
# from the barangay's configured label, so a resident reading "For Review"
# in the timeline also reads it in the notification.
NOTIFICATION_COPY = {
    "Under Review": "Your request is now being reviewed by staff.",
    "Needs Correction": "Staff requested corrections. Open the request to see the instructions.",
    "Processing": "Your request was approved for processing.",
    "Ready for Pickup": "Your document is ready. Check the pickup instructions.",
    "Completed": "Your request was marked as completed.",
    "Rejected": "Your request was rejected. Open it to see the reason.",
    "Cancelled": "The request was cancelled.",
}


def _notify_resident(db: Session, req, new_status, remarks=None, config=None):
    label = workflow.label_for(config, new_status)
    body = NOTIFICATION_COPY.get(
        new_status, "Your request status changed."
    )
    if new_status in ("Needs Correction", "Rejected") and remarks:
        body = f"{body} Note: {remarks}"
    note = Notification(
        barangay_id=req.barangay_id,
        user_id=req.resident_user_id,
        request_id=req.id,
        title=f"Request {label.lower()}",
        body=body,
    )
    db.add(note)
    return note


def _client_token(value) -> str | None:
    """Normalize a device-supplied idempotency key (column is 64 chars)."""
    token = (value or "").strip()
    return token[:64] or None


def find_by_client_token(db: Session, resident_id: int, token: str | None):
    """The request a retried submission already created, if any."""
    if not token:
        return None
    return (
        db.query(DocumentRequest)
        .filter_by(resident_user_id=resident_id, client_token=token)
        .first()
    )


def create_request(
    db: Session,
    resident,
    document_type_id,
    purpose,
    request_type=None,
    client_token=None,
    form_data=None,
):
    """Create a request, or return the one a replay already created.

    ``client_token`` is the offline outbox's idempotency key. A queued
    request can be replayed after a lost response (tunnel drop, app killed
    mid-sync); returning the existing row instead of inserting a duplicate
    keeps the resident's reference number singular.

    ``form_data`` is validated against the **published** version's schema; the
    server is authoritative and the client only mirrors the checks for UX.

    Returns ``(request, error, created)`` — ``error`` is a
    ``(message, http_status[, errors])`` tuple, and ``created`` is False on a
    replay so the route can answer 200 instead of 201.
    """
    token = _client_token(client_token)
    existing = find_by_client_token(db, resident.id, token)
    if existing is not None:
        return existing, None, False

    # A resident may only select a document type published by their own
    # barangay (a foreign type is a 404, never a 403 leak).
    if resident.barangay_id is None:
        return None, ("Account is not assigned to a barangay.", 403), False
    try:
        doc_id = int(document_type_id)
    except (TypeError, ValueError):
        return None, ("Document type is not available.", 404), False
    doc = db.get(DocumentType, doc_id)
    if (
        doc is None
        or not doc.is_active
        or doc.barangay_id != resident.barangay_id
    ):
        return None, ("Document type is not available.", 404), False
    version = catalog.published_of(db, doc)
    if version is None:
        # A type with no published version is not orderable yet.
        return None, ("Document type is not available.", 404), False

    # Phase D gate, at the source: an unverified resident cannot create a
    # request the barangay's policy covers. The route is thin, so the same
    # check holds for the offline outbox and any future caller.
    policy = verification.load_policy(getattr(resident, "barangay", None))
    if not verification.gate_allows(resident, policy, doc.id):
        return (
            None,
            (
                "Verify your identity before submitting a request.",
                403,
                "verification_required",
            ),
            False,
        )

    # Anti-spam, at the source: one open request per document type, three open
    # in total, five submissions per rolling day. Checked before the form so a
    # blocked resident is not asked to fill in fields for nothing.
    blocked = request_limits.refusal(db, resident.id, doc)
    if blocked is not None:
        return None, blocked, False

    schema = version.schema_dict()
    answers, form_errors = catalog.validate_form_data(schema, form_data)
    if form_errors:
        return (
            None,
            ("Please complete the required fields.", 422, form_errors),
            False,
        )

    # The legacy free-text ``purpose`` column stays required. A schema that
    # asks for ``purpose`` itself supplies it, so the resident answers once.
    purpose = (answers or {}).get("purpose") or (purpose or "")
    purpose = str(purpose).strip()
    if not purpose:
        return None, ("Purpose of request is required.", 422), False

    now = datetime.now(timezone.utc)
    req = DocumentRequest(
        reference_number="PENDING",
        barangay_id=resident.barangay_id,
        resident_user_id=resident.id,
        document_type_id=doc.id,
        document_type_version_id=version.id,
        document_type_name_snapshot=version.name,
        form_data=answers or {},
        terms_snapshot=catalog.build_snapshot(version, now),
        verification_policy_version=verification.policy_version_of(policy),
        purpose=purpose,
        request_type=(request_type or "").strip() or None,
        client_token=token,
        status="Submitted",
        created_at=now,
        updated_at=now,
    )
    db.add(req)
    try:
        db.flush()  # assigns id for the reference number
    except IntegrityError:
        # Two sync attempts raced past the lookup above. The unique index
        # picked a winner; return that row so both callers see one request.
        db.rollback()
        existing = find_by_client_token(db, resident.id, token)
        if existing is None:
            raise
        return existing, None, False
    year = (req.created_at or datetime.now(timezone.utc)).year
    req.reference_number = make_reference(
        reference_prefix_for(db, req.barangay_id), year, req.id
    )
    req.requirements_complete = catalog.requirements_complete(req)
    _record_history(db, req, resident.id, None, "Submitted", None)
    db.commit()
    db.refresh(req)
    return req, None, True


def transition(db: Session, req, actor, actor_role, new_status, remarks=None, pickup_instructions=None):
    """Move a request to new_status — the single authority for the lifecycle.

    Every path that changes a status (``PATCH /status``, ``/resubmit``,
    ``/cancel``) ends up here, so a transition the barangay disabled cannot be
    reached through a side door.

    Returns (ok, (message, http_code[, errors|code])) — ok False means error
    response. Refusals carry the machine code ``invalid_transition`` (unknown
    or disallowed move) or ``remarks_required`` (missing reason).
    """
    new_status = (new_status or "").strip()
    config = workflow.load_config(getattr(req, "barangay", None))

    if new_status not in VALID_TRANSITIONS:
        return False, (f"Unknown status: {new_status}.", 422, "invalid_transition")

    effective = workflow.effective_transitions(config)
    if new_status not in effective.get(req.status, set()):
        return False, (
            workflow.refusal_message(config, req.status, new_status),
            422,
            "invalid_transition",
        )

    # Phase B ships exactly one workflow gate: staff cannot start a review
    # while a required attachment slot is still empty. Phase C keeps it.
    if req.status == "Submitted" and new_status == "Under Review":
        if not catalog.requirements_complete(req):
            return False, (
                "Attach the required files before moving this request forward.",
                422,
                "requirements_incomplete",
            )
        # Phase D adds the second, and only the second: a resident whose
        # identity is not verified cannot start review. Deliberately not
        # configurable — no workflow blob may switch this off.
        policy = verification.load_policy(getattr(req, "barangay", None))
        if not verification.gate_allows(
            getattr(req, "resident", None), policy, req.document_type_id
        ):
            return False, (
                "This resident must verify their identity before review can start.",
                403,
                "verification_required",
            )
    remarks = (remarks or "").strip() or None
    if workflow.remarks_required(config, new_status) and not remarks:
        return False, (
            f"Remarks are required when moving to "
            f"{workflow.label_for(config, new_status)}.",
            422,
            "remarks_required",
        )
    if new_status == "Ready for Pickup":
        pickup_instructions = (pickup_instructions or "").strip() or None
        if not pickup_instructions:
            return False, ("Pickup instructions are required.", 422)
        req.pickup_instructions = pickup_instructions
    if new_status in ("Needs Correction", "Rejected", "Processing"):
        req.staff_remarks = remarks

    prev = req.status
    req.status = new_status
    _record_history(db, req, actor.id, prev, new_status, remarks)
    note = _notify_resident(db, req, new_status, remarks, config)
    if actor_role in REVIEW_ROLES:
        db.add(
            AuditLog(
                barangay_id=req.barangay_id,
                actor_user_id=actor.id,
                # Canonical key: the audit filter must not depend on a label.
                action=f"request.{new_status.lower().replace(' ', '_')}",
                request_id=req.id,
                details=remarks,
            )
        )
    db.commit()
    # Pluggable push/email fan-out (Phase 8). In-app delivery already
    # committed above; dispatch is best-effort and never breaks the flow.
    from services.notifications import dispatch

    dispatch(note)
    return True, None


def cancel_request(db: Session, req, actor, role, remarks=None):
    """Cancel rules: resident from Submitted/Needs Correction (own);
    staff/admin from any non-terminal state.

    Whether cancellation exists at all is the barangay's decision; when it is
    off, ``transition`` refuses with ``invalid_transition`` for residents and
    staff alike.
    """
    config = workflow.load_config(getattr(req, "barangay", None))
    if req.status in workflow.TERMINAL:
        return False, (
            f"Cannot cancel a {workflow.label_for(config, req.status)} request.",
            422,
            "invalid_transition",
        )
    if role == "resident":
        if req.resident_user_id != actor.id:
            return False, ("Not found.", 404)
        if req.status not in ("Submitted", "Needs Correction"):
            return False, (
                f"Cannot cancel a request that is "
                f"{workflow.label_for(config, req.status)}.",
                422,
                "invalid_transition",
            )
    return transition(db, req, actor, role, "Cancelled", remarks)


def upload_dir() -> str:
    path = getattr(Config, "UPLOAD_DIR", None) or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "uploads"
    )
    os.makedirs(path, exist_ok=True)
    return path


async def save_attachment(
    db: Session, req, file: UploadFile | None, uploader_id, requirement_key=None
):
    """Store one file, validated against the request's **snapshot**.

    Type and size limits come from ``terms_snapshot`` — never the live schema —
    so publishing a new version cannot invalidate files on old requests.
    """
    if file is None or not file.filename:
        return None, ("No file provided.", 422)

    key = (requirement_key or "").strip() or None
    slot = None
    if key is not None:
        slot = catalog.slot_for(req, key)
        if slot is None:
            return None, (
                "That requirement does not exist for this request.",
                422,
                {"requirement_key": "Unknown requirement for this request."},
            )

    raw = await file.read()
    size = len(raw)
    if size <= 0:
        return None, ("Empty file.", 422)
    limit = max_upload_bytes()
    if size > limit:
        return None, (f"File exceeds the {max_upload_mb()} MB limit.", 413)
    if slot is not None:
        try:
            slot_limit = int(slot.get("max_mb") or max_upload_mb()) * 1024 * 1024
        except (TypeError, ValueError):
            slot_limit = limit
        slot_limit = min(slot_limit, limit)
        if size > slot_limit:
            mb = max(slot_limit // (1024 * 1024), 1)
            return None, (
                f"{slot.get('label') or 'This requirement'} accepts files up to {mb} MB.",
                413,
                {"requirement_key": f"Maximum size is {mb} MB."},
            )

    # Sniff after the size checks so an oversized file still answers 413 and
    # is not rejected as the wrong type.
    mime = sniff_mime(raw)
    if mime is None:
        return None, ("Only JPG, PNG, or PDF files are accepted.", 422)

    if slot is not None:
        accept = [str(e).lower().lstrip(".") for e in (slot.get("accept") or [])]
        extensions = MIME_EXTENSIONS.get(mime, ())
        if accept and not any(ext in accept for ext in extensions):
            allowed = ", ".join(accept)
            return None, (
                f"{slot.get('label') or 'This requirement'} accepts {allowed} only.",
                422,
                {"requirement_key": f"Accepted file types: {allowed}."},
            )

    ext = ALLOWED_MIME[mime]
    stored = f"{req.id}_{uuid.uuid4().hex}{ext}"
    dest = os.path.join(upload_dir(), stored)
    with open(dest, "wb") as fh:
        fh.write(raw)
    att = RequestAttachment(
        request=req,
        requirement_key=key,
        file_name=_secure_filename(file.filename),
        mime_type=mime,
        size_bytes=size,
        storage_path=stored,
        uploaded_by_user_id=uploader_id,
    )
    db.add(att)
    db.flush()
    catalog.refresh_requirements(db, req)
    db.commit()
    db.refresh(att)
    return att, None
