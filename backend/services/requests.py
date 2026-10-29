"""Request workflow service: reference numbers, transitions, files.

Enforces docs/requirements.md section 5 on the backend — the Flutter UI
can never bypass these rules.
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

ALLOWED_MIME = {
    "image/jpeg": ".jpg",
    "image/png": ".png",
    "application/pdf": ".pdf",
}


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


# Remarks required for these target statuses (instructions / reasons).
REMARKS_REQUIRED = {"Needs Correction", "Rejected"}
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


def request_json(req: DocumentRequest, include_resident: bool = False) -> dict:
    data = {
        "id": req.id,
        "reference_number": req.reference_number,
        "document_type_id": req.document_type_id,
        "document_type": req.document_type.name if req.document_type else None,
        "purpose": req.purpose,
        "request_type": req.request_type,
        "status": req.status,
        "staff_remarks": req.staff_remarks,
        "pickup_instructions": req.pickup_instructions,
        "created_at": req.created_at.isoformat() if req.created_at else None,
        "updated_at": req.updated_at.isoformat() if req.updated_at else None,
        "attachments": [
            {
                "id": a.id,
                "file_name": a.file_name,
                "mime_type": a.mime_type,
                "size_bytes": a.size_bytes,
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


NOTIFICATION_COPY = {
    "Under Review": ("Request is under review", "Your request is now being reviewed by staff."),
    "Needs Correction": ("Correction needed", "Staff requested corrections. Open the request to see the instructions."),
    "Processing": ("Request is processing", "Your request was approved for processing."),
    "Ready for Pickup": ("Ready for pickup", "Your document is ready. Check the pickup instructions."),
    "Completed": ("Request completed", "Your request was marked as completed."),
    "Rejected": ("Request rejected", "Your request was rejected. Open it to see the reason."),
    "Cancelled": ("Request cancelled", "The request was cancelled."),
}


def _notify_resident(db: Session, req, new_status, remarks=None):
    title, body = NOTIFICATION_COPY.get(
        new_status, ("Request updated", "Your request status changed.")
    )
    if new_status in ("Needs Correction", "Rejected") and remarks:
        body = f"{body} Note: {remarks}"
    note = Notification(
        barangay_id=req.barangay_id,
        user_id=req.resident_user_id,
        request_id=req.id,
        title=title,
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
):
    """Create a request, or return the one a replay already created.

    ``client_token`` is the offline outbox's idempotency key. A queued
    request can be replayed after a lost response (tunnel drop, app killed
    mid-sync); returning the existing row instead of inserting a duplicate
    keeps the resident's reference number singular.

    Returns ``(request, error, created)`` — ``error`` is a
    ``(message, http_status)`` tuple, and ``created`` is False on a replay
    so the route can answer 200 instead of 201.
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
    purpose = (purpose or "").strip()
    if not purpose:
        return None, ("Purpose of request is required.", 422), False
    req = DocumentRequest(
        reference_number="PENDING",
        barangay_id=resident.barangay_id,
        resident_user_id=resident.id,
        document_type_id=doc.id,
        purpose=purpose,
        request_type=(request_type or "").strip() or None,
        client_token=token,
        status="Submitted",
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
    _record_history(db, req, resident.id, None, "Submitted", None)
    db.commit()
    db.refresh(req)
    return req, None, True


def transition(db: Session, req, actor, actor_role, new_status, remarks=None, pickup_instructions=None):
    """Move a request to new_status after validating the transition map.

    Returns (ok, (message, http_code)) — ok False means error response.
    """
    if new_status not in VALID_TRANSITIONS:
        return False, (f"Unknown status: {new_status}.", 422)
    allowed = VALID_TRANSITIONS.get(req.status, set())
    if new_status not in allowed:
        return False, (
            f"Cannot move from {req.status} to {new_status}.",
            422,
        )
    remarks = (remarks or "").strip() or None
    if new_status in REMARKS_REQUIRED and not remarks:
        return False, (
            f"Remarks are required when moving to {new_status}.",
            422,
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
    note = _notify_resident(db, req, new_status, remarks)
    if actor_role in REVIEW_ROLES:
        db.add(
            AuditLog(
                barangay_id=req.barangay_id,
                actor_user_id=actor.id,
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
    staff/admin from any non-terminal state."""
    terminal = {"Completed", "Rejected", "Cancelled"}
    if req.status in terminal:
        return False, (f"Cannot cancel a {req.status} request.", 422)
    if role == "resident":
        if req.resident_user_id != actor.id:
            return False, ("Not found.", 404)
        if req.status not in ("Submitted", "Needs Correction"):
            return False, (
                f"Cannot cancel a request that is {req.status}.",
                422,
            )
    return transition(db, req, actor, role, "Cancelled", remarks)


def upload_dir() -> str:
    path = getattr(Config, "UPLOAD_DIR", None) or os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "..", "uploads"
    )
    os.makedirs(path, exist_ok=True)
    return path


async def save_attachment(db: Session, req, file: UploadFile | None, uploader_id):
    if file is None or not file.filename:
        return None, ("No file provided.", 422)
    mime = (file.content_type or "").split(";")[0].strip()
    if mime not in ALLOWED_MIME:
        return None, ("Only JPG, PNG, or PDF files are accepted.", 422)
    raw = await file.read()
    size = len(raw)
    if size <= 0:
        return None, ("Empty file.", 422)
    limit = max_upload_bytes()
    if size > limit:
        return None, (f"File exceeds the {max_upload_mb()} MB limit.", 413)
    ext = ALLOWED_MIME[mime]
    stored = f"{req.id}_{uuid.uuid4().hex}{ext}"
    dest = os.path.join(upload_dir(), stored)
    with open(dest, "wb") as fh:
        fh.write(raw)
    att = RequestAttachment(
        request_id=req.id,
        file_name=_secure_filename(file.filename),
        mime_type=mime,
        size_bytes=size,
        storage_path=stored,
        uploaded_by_user_id=uploader_id,
    )
    db.add(att)
    db.commit()
    db.refresh(att)
    return att, None
