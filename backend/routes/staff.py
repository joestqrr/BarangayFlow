"""Staff-only routes: resident lookup with permitted fields only.

Residents can never reach these — ``require_permission`` enforces it on the
backend regardless of what the Flutter UI shows or what URL is typed. Phase A
scopes every lookup to the caller's barangay, so staff of Barangay A cannot
enumerate or open Barangay B residents (404, never 403).
"""

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from database import get_db
from models import DocumentRequest, ResidentProfile, Role, User
from services.tenancy import require_permission, tenant_of

router = APIRouter(prefix="/api/staff", tags=["staff"])

STAFF_ROLES = ("staff", "admin")
RESIDENT_LOOKUP = require_permission("requests.review")


def _resident_json(user: User, profile: ResidentProfile | None) -> dict:
    return {
        "id": user.id,
        "email": user.email,
        "full_name": profile.full_name if profile else None,
        "contact_number": profile.contact_number if profile else None,
        "address": profile.address if profile else None,
        "created_at": user.created_at.isoformat() if user.created_at else None,
    }


@router.get("/residents")
def list_residents(
    request: Request,
    current: tuple = Depends(RESIDENT_LOOKUP),
    db: Session = Depends(get_db),
):
    """Searchable, paginated resident directory (own barangay only)."""
    user, _role = current
    tenant = tenant_of(user)
    q = request.query_params
    search = (q.get("search") or "").strip() or None
    try:
        page = max(int(q.get("page", 1)), 1)
        per_page = min(max(int(q.get("per_page", 10)), 1), 100)
    except ValueError:
        return JSONResponse({"success": False, "message": "Invalid pagination."}, status_code=422)

    query = (
        db.query(User, ResidentProfile)
        .join(Role, Role.id == User.role_id)
        .outerjoin(ResidentProfile, ResidentProfile.user_id == User.id)
        .filter(Role.name == "resident", User.barangay_id == tenant)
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
    return {
        "success": True,
        "data": {
            "items": [_resident_json(u, p) for u, p in rows],
            "page": page,
            "per_page": per_page,
            "total": total,
            "pages": pages,
        },
    }


@router.get("/residents/{user_id}")
def get_resident(
    user_id: int,
    current: tuple = Depends(RESIDENT_LOOKUP),
    db: Session = Depends(get_db),
):
    """One resident (permitted fields) + their recent requests summary."""
    actor, _role = current
    tenant = tenant_of(actor)
    user = db.get(User, user_id)
    if user is None or user.role.name != "resident" or user.barangay_id != tenant:
        return JSONResponse({"success": False, "message": "Not found."}, status_code=404)
    profile = user.resident_profile
    recent = (
        db.query(DocumentRequest)
        .filter_by(resident_user_id=user.id, barangay_id=tenant)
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
    data["request_total"] = (
        db.query(DocumentRequest)
        .filter_by(resident_user_id=user.id, barangay_id=tenant)
        .count()
    )
    return {"success": True, "data": data}
