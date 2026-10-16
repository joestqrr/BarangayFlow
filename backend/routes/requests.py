"""Resident request submission, tracking, staff review, and attachments.

Access rules (all enforced here, never in Flutter):
- Residents: create + list/view only their own requests; resubmit/cancel
  only their own; status changes are staff-only (403 otherwise).
- Staff/admin: full queue with search/filter/pagination; review actions.
"""

from flask import Blueprint, g, jsonify, request, send_file

from extensions import db
from models import DocumentRequest, RequestAttachment, RequestStatusHistory
from services import requests as req_svc
from services.auth import require_auth, require_roles
from services.requests import (
    REVIEW_ROLES,
    RESIDENT_ATTACHABLE,
    cancel_request,
    request_json,
    create_request,
    save_attachment,
    transition,
)

import os

requests_bp = Blueprint("requests", __name__, url_prefix="/api/requests")


def _not_found():
    return jsonify({"success": False, "message": "Not found."}), 404


def _get_visible(request_id: int):
    """Fetch a request the caller may see, else None (404 either way)."""
    req = db.session.get(DocumentRequest, request_id)
    if req is None:
        return None
    if g.current_role == "resident" and req.resident_user_id != g.current_user.id:
        return None
    return req


def _history_json(req: DocumentRequest) -> list:
    rows = (
        RequestStatusHistory.query.filter_by(request_id=req.id)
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


@requests_bp.post("")
@require_roles("resident")
def submit():
    data = request.get_json(silent=True) or {}
    req, err = create_request(
        g.current_user,
        data.get("document_type_id"),
        data.get("purpose"),
        data.get("request_type"),
    )
    if err:
        return jsonify({"success": False, "message": err[0]}), err[1]
    return (
        jsonify(
            {
                "success": True,
                "message": "Request submitted.",
                "data": request_json(req),
            }
        ),
        201,
    )


@requests_bp.get("")
@require_auth
def list_requests():
    status = (request.args.get("status") or "").strip() or None
    doc_type_id = (request.args.get("document_type_id") or "").strip() or None
    search = (request.args.get("search") or "").strip() or None
    try:
        page = max(int(request.args.get("page", 1)), 1)
        per_page = min(max(int(request.args.get("per_page", 10)), 1), 100)
    except ValueError:
        return jsonify({"success": False, "message": "Invalid pagination."}), 422

    query = DocumentRequest.query
    if g.current_role == "resident":
        query = query.filter_by(resident_user_id=g.current_user.id)
    if status:
        query = query.filter_by(status=status)
    if doc_type_id:
        try:
            query = query.filter_by(document_type_id=int(doc_type_id))
        except ValueError:
            return jsonify({"success": False, "message": "Invalid document type."}), 422
    if search:
        like = f"%{search}%"
        if g.current_role == "resident":
            query = query.filter(
                (DocumentRequest.reference_number.ilike(like))
                | (DocumentRequest.purpose.ilike(like))
            )
        else:
            from models import ResidentProfile, User

            query = (
                query.outerjoin(User, User.id == DocumentRequest.resident_user_id)
                .outerjoin(
                    ResidentProfile, ResidentProfile.user_id == User.id
                )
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
    staff_view = g.current_role in REVIEW_ROLES + ("admin",)
    return jsonify(
        {
            "success": True,
            "data": {
                "items": [request_json(r, include_resident=staff_view) for r in rows],
                "page": page,
                "per_page": per_page,
                "total": total,
                "pages": pages,
            },
        }
    )


@requests_bp.get("/<int:request_id>")
@require_auth
def get_request(request_id: int):
    req = _get_visible(request_id)
    if req is None:
        return _not_found()
    staff_view = g.current_role in REVIEW_ROLES + ("admin",)
    return jsonify(
        {"success": True, "data": request_json(req, include_resident=staff_view)}
    )


@requests_bp.get("/<int:request_id>/history")
@require_auth
def get_history(request_id: int):
    req = _get_visible(request_id)
    if req is None:
        return _not_found()
    return jsonify({"success": True, "data": _history_json(req)})


@requests_bp.patch("/<int:request_id>/status")
@require_roles(*REVIEW_ROLES)
def update_status(request_id: int):
    req = db.session.get(DocumentRequest, request_id)
    if req is None:
        return _not_found()
    data = request.get_json(silent=True) or {}
    new_status = (data.get("status") or "").strip()
    if not new_status:
        return jsonify({"success": False, "message": "Status is required."}), 422
    ok, err = transition(
        req,
        g.current_user,
        new_status,
        data.get("remarks"),
        data.get("pickup_instructions"),
    )
    if not ok:
        return jsonify({"success": False, "message": err[0]}), err[1]
    return jsonify(
        {
            "success": True,
            "message": f"Moved to {new_status}.",
            "data": request_json(req, include_resident=True),
        }
    )


@requests_bp.post("/<int:request_id>/resubmit")
@require_roles("resident")
def resubmit(request_id: int):
    req = db.session.get(DocumentRequest, request_id)
    if req is None or req.resident_user_id != g.current_user.id:
        return _not_found()
    if req.status != "Needs Correction":
        return (
            jsonify(
                {
                    "success": False,
                    "message": "Only requests needing correction can be resubmitted.",
                }
            ),
            422,
        )
    data = request.get_json(silent=True) or {}
    if "purpose" in data:
        purpose = (data.get("purpose") or "").strip()
        if not purpose:
            return jsonify({"success": False, "message": "Purpose is required."}), 422
        req.purpose = purpose
    if "request_type" in data:
        req.request_type = (data.get("request_type") or "").strip() or None
    ok, err = transition(req, g.current_user, "Under Review", data.get("remarks"))
    if not ok:
        return jsonify({"success": False, "message": err[0]}), err[1]
    return jsonify(
        {
            "success": True,
            "message": "Resubmitted for review.",
            "data": request_json(req),
        }
    )


@requests_bp.post("/<int:request_id>/cancel")
@require_auth
def cancel(request_id: int):
    req = db.session.get(DocumentRequest, request_id)
    if req is None:
        return _not_found()
    if g.current_role == "resident" and req.resident_user_id != g.current_user.id:
        return _not_found()
    data = request.get_json(silent=True) or {}
    ok, err = cancel_request(req, g.current_user, g.current_role, data.get("remarks"))
    if not ok:
        code = err[1]
        if code == 404:
            return _not_found()
        return jsonify({"success": False, "message": err[0]}), code
    staff_view = g.current_role in REVIEW_ROLES + ("admin",)
    return jsonify(
        {
            "success": True,
            "message": "Request cancelled.",
            "data": request_json(req, include_resident=staff_view),
        }
    )


@requests_bp.post("/<int:request_id>/attachments")
@require_auth
def upload_attachment(request_id: int):
    req = db.session.get(DocumentRequest, request_id)
    if req is None:
        return _not_found()
    if g.current_role == "resident":
        if req.resident_user_id != g.current_user.id:
            return _not_found()
        if req.status not in RESIDENT_ATTACHABLE:
            return (
                jsonify(
                    {
                        "success": False,
                        "message": f"Cannot attach files while {req.status}.",
                    }
                ),
                422,
            )
    att, err = save_attachment(req, request.files.get("file"), g.current_user.id)
    if err:
        return jsonify({"success": False, "message": err[0]}), err[1]
    return (
        jsonify(
            {
                "success": True,
                "message": "File uploaded.",
                "data": {
                    "id": att.id,
                    "file_name": att.file_name,
                    "mime_type": att.mime_type,
                    "size_bytes": att.size_bytes,
                },
            }
        ),
        201,
    )


@requests_bp.get("/<int:request_id>/attachments")
@require_auth
def list_attachments(request_id: int):
    req = _get_visible(request_id)
    if req is None:
        return _not_found()
    rows = (
        RequestAttachment.query.filter_by(request_id=req.id)
        .order_by(RequestAttachment.created_at)
        .all()
    )
    return jsonify(
        {
            "success": True,
            "data": [
                {
                    "id": a.id,
                    "file_name": a.file_name,
                    "mime_type": a.mime_type,
                    "size_bytes": a.size_bytes,
                }
                for a in rows
            ],
        }
    )


@requests_bp.get("/<int:request_id>/attachments/<int:attachment_id>/download")
@require_auth
def download_attachment(request_id: int, attachment_id: int):
    req = _get_visible(request_id)
    if req is None:
        return _not_found()
    att = RequestAttachment.query.filter_by(
        id=attachment_id, request_id=req.id
    ).first()
    if att is None:
        return _not_found()
    path = os.path.join(req_svc.upload_dir(), os.path.basename(att.storage_path))
    if not os.path.isfile(path):
        return jsonify({"success": False, "message": "File is missing."}), 410
    return send_file(path, mimetype=att.mime_type, download_name=att.file_name)
