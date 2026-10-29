"""Resident request submission, tracking, staff review, and attachments.

Access rules (all enforced here, never in Flutter):
- Residents: create + list/view only their own requests; resubmit/cancel
  only their own; status changes are staff-only (403 otherwise).
- Staff/admin: full queue with search/filter/pagination; review actions.
"""

import os

from fastapi import APIRouter, Depends, File, Form, Request, UploadFile
from fastapi.responses import FileResponse, JSONResponse
from sqlalchemy.orm import Session

from database import get_db
from models import (
    Barangay,
    DocumentRequest,
    RequestAttachment,
    RequestStatusHistory,
    permissions_for,
)
from services import catalog
from services import requests as req_svc
from services import workflow
from services.auth import get_current_user, require_roles
from services.requests import (
    RESIDENT_ATTACHABLE,
    REVIEW_ROLES,
    cancel_request,
    create_request,
    request_json,
    save_attachment,
    transition,
)
from services.tenancy import require_permission, tenant_of, tenant_query

router = APIRouter(prefix="/api/requests", tags=["requests"])


def _not_found():
    return JSONResponse({"success": False, "message": "Not found."}, status_code=404)


def _tenant_request(db: Session, request_id: int, user):
    """A request in the caller's barangay, else None (404 either way).

    ``tenant_of`` raises 403 for a super_admin or an account without a
    barangay: platform roles must not borrow barangay routes.
    """
    tenant = tenant_of(user)
    req = db.get(DocumentRequest, request_id)
    if req is None or req.barangay_id != tenant:
        return None
    return req


def _get_visible(db: Session, request_id: int, user, role):
    """Fetch a request the caller may see, else None (404 either way)."""
    req = _tenant_request(db, request_id, user)
    if req is None:
        return None
    if role == "resident" and req.resident_user_id != user.id:
        return None
    return req


def _tenant_config(db: Session, user):
    """The caller's workflow configuration, resolved once per response.

    Labels and allowed transitions ride on the request payloads, so a list of
    20 requests costs one config read, not 20.
    """
    return workflow.load_config(db.get(Barangay, tenant_of(user)))


def _review_denied(user, role):
    """Staff/admin need ``requests.review``; residents read their own rows."""
    if role == "resident":
        return None
    if "requests.review" not in permissions_for(user):
        return JSONResponse(
            {"success": False, "message": "Forbidden."}, status_code=403
        )
    return None


def _history_json(db: Session, req: DocumentRequest) -> list:
    rows = (
        db.query(RequestStatusHistory)
        .filter_by(request_id=req.id)
        .order_by(RequestStatusHistory.created_at)
        .all()
    )
    return [
        {
            "id": r.id,
            "prev_status": r.prev_status,
            "new_status": r.new_status,
            "remarks": r.remarks,
            "created_at": r.created_at.isoformat() if r.created_at else None,
        }
        for r in rows
    ]


async def _json_body(request: Request) -> dict:
    try:
        data = await request.json()
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


def _error_response(err) -> JSONResponse:
    """Render a service error tuple: ``(message, status[, errors|code])``.

    Phase B adds two optional third elements so a client can react without
    parsing prose: a field-level ``errors`` map (422 validation) or a stable
    ``code`` (e.g. ``requirements_incomplete``).
    """
    body = {"success": False, "message": err[0]}
    if len(err) > 2 and err[2] is not None:
        if isinstance(err[2], dict):
            body["errors"] = err[2]
        else:
            body["code"] = err[2]
    return JSONResponse(body, status_code=err[1])


@router.post("")
async def submit(
    request: Request,
    current: tuple = Depends(require_roles("resident")),
    db: Session = Depends(get_db),
):
    user, _role = current
    data = await _json_body(request)
    req, err, created = create_request(
        db,
        user,
        data.get("document_type_id"),
        data.get("purpose"),
        data.get("request_type"),
        data.get("client_token"),
        data.get("form_data"),
    )
    if err:
        return _error_response(err)
    return JSONResponse(
        {
            "success": True,
            "message": "Request submitted." if created else "Request already submitted.",
            "data": request_json(req, config=_tenant_config(db, user)),
        },
        status_code=201 if created else 200,
    )


@router.get("")
def list_requests(
    request: Request,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, role = current
    denied = _review_denied(user, role)
    if denied is not None:
        return denied
    q = request.query_params
    status = (q.get("status") or "").strip() or None
    doc_type_id = (q.get("document_type_id") or "").strip() or None
    search = (q.get("search") or "").strip() or None
    try:
        page = max(int(q.get("page", 1)), 1)
        per_page = min(max(int(q.get("per_page", 10)), 1), 100)
    except ValueError:
        return JSONResponse({"success": False, "message": "Invalid pagination."}, status_code=422)

    query = tenant_query(db, DocumentRequest, user)
    if role == "resident":
        query = query.filter(DocumentRequest.resident_user_id == user.id)
    if status:
        query = query.filter_by(status=status)
    if doc_type_id:
        try:
            query = query.filter_by(document_type_id=int(doc_type_id))
        except ValueError:
            return JSONResponse(
                {"success": False, "message": "Invalid document type."}, status_code=422
            )
    if search:
        like = f"%{search}%"
        if role == "resident":
            query = query.filter(
                (DocumentRequest.reference_number.ilike(like))
                | (DocumentRequest.purpose.ilike(like))
            )
        else:
            from models import ResidentProfile, User

            query = (
                query.outerjoin(User, User.id == DocumentRequest.resident_user_id)
                .outerjoin(ResidentProfile, ResidentProfile.user_id == User.id)
                .filter(
                    (DocumentRequest.reference_number.ilike(like))
                    | (DocumentRequest.purpose.ilike(like))
                    | (ResidentProfile.full_name.ilike(like))
                    | (User.email.ilike(like))
                )
            )

    total = query.count()
    pages = max((total + per_page - 1) // per_page, 1)
    rows = (
        query.order_by(DocumentRequest.updated_at.desc())
        .offset((page - 1) * per_page)
        .limit(per_page)
        .all()
    )
    staff_view = role in REVIEW_ROLES + ("admin",)
    config = _tenant_config(db, user)
    return {
        "success": True,
        "data": {
            "items": [
                request_json(r, include_resident=staff_view, config=config) for r in rows
            ],
            "page": page,
            "per_page": per_page,
            "total": total,
            "pages": pages,
        },
    }


@router.get("/{request_id}")
def get_request(
    request_id: int,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, role = current
    denied = _review_denied(user, role)
    if denied is not None:
        return denied
    req = _get_visible(db, request_id, user, role)
    if req is None:
        return _not_found()
    staff_view = role in REVIEW_ROLES + ("admin",)
    return {
        "success": True,
        "data": request_json(
            req, include_resident=staff_view, config=_tenant_config(db, user)
        ),
    }


@router.get("/{request_id}/history")
def get_history(
    request_id: int,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, role = current
    denied = _review_denied(user, role)
    if denied is not None:
        return denied
    req = _get_visible(db, request_id, user, role)
    if req is None:
        return _not_found()
    return {"success": True, "data": _history_json(db, req)}


@router.patch("/{request_id}/status")
async def update_status(
    request_id: int,
    request: Request,
    current: tuple = Depends(require_permission("requests.decide")),
    db: Session = Depends(get_db),
):
    user, role = current
    req = _tenant_request(db, request_id, user)
    if req is None:
        return _not_found()
    data = await _json_body(request)
    new_status = (data.get("status") or "").strip()
    if not new_status:
        return JSONResponse({"success": False, "message": "Status is required."}, status_code=422)
    ok, err = transition(
        db,
        req,
        user,
        role,
        new_status,
        data.get("remarks"),
        data.get("pickup_instructions"),
    )
    if not ok:
        return _error_response(err)
    config = _tenant_config(db, user)
    return {
        "success": True,
        "message": f"Moved to {workflow.label_for(config, new_status)}.",
        "data": request_json(req, include_resident=True, config=config),
    }


@router.post("/{request_id}/resubmit")
async def resubmit(
    request_id: int,
    request: Request,
    current: tuple = Depends(require_roles("resident")),
    db: Session = Depends(get_db),
):
    user, role = current
    req = _tenant_request(db, request_id, user)
    if req is None or req.resident_user_id != user.id:
        return _not_found()
    if req.status != "Needs Correction":
        return JSONResponse(
            {
                "success": False,
                "message": "Only requests needing correction can be resubmitted.",
                "code": "invalid_transition",
            },
            status_code=422,
        )
    data = await _json_body(request)
    if "purpose" in data:
        purpose = (data.get("purpose") or "").strip()
        if not purpose:
            return JSONResponse({"success": False, "message": "Purpose is required."}, status_code=422)
        req.purpose = purpose
    if "request_type" in data:
        req.request_type = (data.get("request_type") or "").strip() or None
    # The same authority the status route uses: a barangay that disabled
    # Needs Correction -> Under Review refuses a resubmit too.
    ok, err = transition(db, req, user, role, "Under Review", data.get("remarks"))
    if not ok:
        # Drop the purpose/type edits above: a refused resubmit changes nothing.
        db.rollback()
        return _error_response(err)
    return {
        "success": True,
        "message": "Resubmitted for review.",
        "data": request_json(req, config=_tenant_config(db, user)),
    }


@router.post("/{request_id}/cancel")
async def cancel(
    request_id: int,
    request: Request,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, role = current
    req = _tenant_request(db, request_id, user)
    if req is None:
        return _not_found()
    if role == "resident" and req.resident_user_id != user.id:
        return _not_found()
    data = await _json_body(request)
    ok, err = cancel_request(db, req, user, role, data.get("remarks"))
    if not ok:
        if err[1] == 404:
            return _not_found()
        return _error_response(err)
    staff_view = role in REVIEW_ROLES + ("admin",)
    return {
        "success": True,
        "message": "Request cancelled.",
        "data": request_json(
            req, include_resident=staff_view, config=_tenant_config(db, user)
        ),
    }


@router.post("/{request_id}/attachments")
async def upload_attachment(
    request_id: int,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
    file: UploadFile | None = File(default=None),
    requirement_key: str | None = Form(default=None),
):
    user, role = current
    req = _tenant_request(db, request_id, user)
    if req is None:
        return _not_found()
    if role == "resident":
        if req.resident_user_id != user.id:
            return _not_found()
        if req.status not in RESIDENT_ATTACHABLE:
            return JSONResponse(
                {
                    "success": False,
                    "message": (
                        "Cannot attach files while "
                        f"{workflow.label_for(_tenant_config(db, user), req.status)}."
                    ),
                },
                status_code=422,
            )
    att, err = await save_attachment(db, req, file, user.id, requirement_key)
    if err:
        return _error_response(err)
    return JSONResponse(
        {
            "success": True,
            "message": "File uploaded.",
            "data": {
                "id": att.id,
                "file_name": att.file_name,
                "mime_type": att.mime_type,
                "size_bytes": att.size_bytes,
                "requirement_key": att.requirement_key,
                "requirements": catalog.request_requirements(req),
                "requirements_complete": bool(req.requirements_complete),
            },
        },
        status_code=201,
    )


@router.get("/{request_id}/attachments")
def list_attachments(
    request_id: int,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, role = current
    req = _get_visible(db, request_id, user, role)
    if req is None:
        return _not_found()
    rows = (
        db.query(RequestAttachment)
        .filter_by(request_id=req.id)
        .order_by(RequestAttachment.created_at)
        .all()
    )
    return {
        "success": True,
        "data": [
            {
                "id": a.id,
                "file_name": a.file_name,
                "mime_type": a.mime_type,
                "size_bytes": a.size_bytes,
                "requirement_key": a.requirement_key,
            }
            for a in rows
        ],
    }


@router.get("/{request_id}/attachments/{attachment_id}/download")
def download_attachment(
    request_id: int,
    attachment_id: int,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, role = current
    req = _get_visible(db, request_id, user, role)
    if req is None:
        return _not_found()
    att = (
        db.query(RequestAttachment)
        .filter_by(id=attachment_id, request_id=req.id)
        .first()
    )
    if att is None:
        return _not_found()
    path = os.path.join(req_svc.upload_dir(), os.path.basename(att.storage_path))
    if not os.path.isfile(path):
        return JSONResponse({"success": False, "message": "File is missing."}, status_code=410)
    return FileResponse(path, media_type=att.mime_type, filename=att.file_name)
