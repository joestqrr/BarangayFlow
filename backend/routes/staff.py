"""Staff-only routes: resident lookup with permitted fields only.

Residents can never reach these — require_roles enforces it on the backend
regardless of what the Flutter UI shows or what URL is typed. Only
non-sensitive resident fields are returned (never password hashes).
"""

from flask import Blueprint, jsonify, request

from extensions import db
from models import DocumentRequest, ResidentProfile, Role, User
from services.auth import require_roles

staff_bp = Blueprint("staff", __name__, url_prefix="/api/staff")

STAFF_ROLES = ("staff", "admin")


def _resident_json(user: User, profile: ResidentProfile | None) -> dict:
    return {
        "id": user.id,
        "email": user.email,
        "full_name": profile.full_name if profile else None,
        "contact_number": profile.contact_number if profile else None,
        "address": profile.address if profile else None,
        "created_at": user.created_at.isoformat() if user.created_at else None,
    }


@staff_bp.get("/residents")
@require_roles(*STAFF_ROLES)
def list_residents():
    """Searchable, paginated resident directory (permitted fields only)."""
    search = (request.args.get("search") or "").strip() or None
    try:
        page = max(int(request.args.get("page", 1)), 1)
        per_page = min(max(int(request.args.get("per_page", 10)), 1), 100)
    except ValueError:
        return jsonify({"success": False, "message": "Invalid pagination."}), 422

    query = (
        db.session.query(User, ResidentProfile)
        .join(Role, Role.id == User.role_id)
        .outerjoin(ResidentProfile, ResidentProfile.user_id == User.id)
        .filter(Role.name == "resident")
    )
    if search:
        like = f"%{search}%"
        query = query.filter(
            (ResidentProfile.full_name.ilike(like))
            | (User.email.ilike(like))
            | (ResidentProfile.contact_number.ilike(like))
        )
    query = query.order_by(ResidentProfile.full_name.asc())

    total = query.count()
    pages = max((total + per_page - 1) // per_page, 1)
    rows = query.offset((page - 1) * per_page).limit(per_page).all()
    return jsonify(
        {
            "success": True,
            "data": {
                "items": [_resident_json(u, p) for u, p in rows],
                "page": page,
                "per_page": per_page,
                "total": total,
                "pages": pages,
            },
        }
    )


@staff_bp.get("/residents/<int:user_id>")
@require_roles(*STAFF_ROLES)
def get_resident(user_id: int):
    """One resident (permitted fields) + their recent requests summary."""
    user = db.session.get(User, user_id)
    if user is None or user.role.name != "resident":
        return jsonify({"success": False, "message": "Not found."}), 404
    profile = user.resident_profile
    recent = (
        DocumentRequest.query.filter_by(resident_user_id=user.id)
        .order_by(DocumentRequest.updated_at.desc())
        .limit(10)
        .all()
    )
    data = _resident_json(user, profile)
    data["requests"] = [
        {
            "id": r.id,
            "reference_number": r.reference_number,
            "document_type": r.document_type.name if r.document_type else None,
            "status": r.status,
            "updated_at": r.updated_at.isoformat() if r.updated_at else None,
        }
        for r in recent
    ]
    data["request_total"] = DocumentRequest.query.filter_by(
        resident_user_id=user.id
    ).count()
    return jsonify({"success": True, "data": data})
