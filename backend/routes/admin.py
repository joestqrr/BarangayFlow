"""Admin-only routes: provision staff accounts and list them.

Residents can never reach these — require_roles enforces it on the backend
regardless of what the Flutter UI shows or what URL is typed.
"""

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from config import Config
from database import get_db
from models import AuditLog, Role, User
from services.auth import (
    hash_password,
    require_roles,
    validate_email,
    validate_password,
)

router = APIRouter(prefix="/api/admin", tags=["admin"])

STAFF_ROLES = ("staff", "admin")


def _staff_json(user: User) -> dict:
    return {
        "id": user.id,
        "email": user.email,
        "role": user.role.name,
        "is_active": user.is_active,
        "created_at": user.created_at.isoformat() if user.created_at else None,
    }


async def _json_body(request: Request) -> dict:
    try:
        data = await request.json()
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


@router.post("/staff")
async def create_staff(
    request: Request,
    current: tuple = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    """Provision a staff/admin account. Residents are never created here."""
    actor, _role = current
    data = await _json_body(request)
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""
    role_name = (data.get("role") or "staff").strip().lower()

    if (err := validate_email(email)) or (err := validate_password(password)):
        return JSONResponse({"success": False, "message": err}, status_code=422)
    if role_name not in STAFF_ROLES:
        return JSONResponse(
            {
                "success": False,
                "message": f"Role must be one of: {', '.join(STAFF_ROLES)}.",
            },
            status_code=422,
        )
    if db.query(User).filter_by(email=email).first():
        return JSONResponse(
            {"success": False, "message": "Email is already registered."},
            status_code=409,
        )

    role = db.query(Role).filter_by(name=role_name).first()
    user = User(email=email, password_hash=hash_password(password), role_id=role.id)
    db.add(user)
    db.flush()
    db.add(
        AuditLog(
            actor_user_id=actor.id,
            action="staff.create",
            details=f"Provisioned {role_name} account {email}.",
        )
    )
    db.commit()
    db.refresh(user)
    return JSONResponse(
        {
            "success": True,
            "message": f"{role_name.capitalize()} account created.",
            "data": _staff_json(user),
        },
        status_code=201,
    )


@router.get("/staff")
def list_staff(
    _current: tuple = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    users = (
        db.query(User)
        .join(Role, Role.id == User.role_id)
        .filter(Role.name.in_(STAFF_ROLES))
        .order_by(User.created_at.desc())
        .all()
    )
    return {"success": True, "data": [_staff_json(u) for u in users]}


@router.patch("/staff/{user_id}")
async def update_staff(
    user_id: int,
    request: Request,
    current: tuple = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    """Admin-only: change a staff/admin role or activate/deactivate.

    Guards: residents are never managed here (404); an admin cannot change
    their own role or deactivate themselves (would lock everyone out).
    """
    actor, _role = current
    target = db.get(User, user_id)
    if target is None or target.role.name not in STAFF_ROLES:
        return JSONResponse({"success": False, "message": "Not found."}, status_code=404)
    data = await _json_body(request)
    if not data:
        return JSONResponse({"success": False, "message": "Nothing to update."}, status_code=422)

    changes = []
    if "role" in data:
        role_name = (data.get("role") or "").strip().lower()
        if role_name not in STAFF_ROLES:
            return JSONResponse(
                {
                    "success": False,
                    "message": f"Role must be one of: {', '.join(STAFF_ROLES)}.",
                },
                status_code=422,
            )
        if target.id == actor.id and role_name != target.role.name:
            return JSONResponse(
                {"success": False, "message": "You cannot change your own role."},
                status_code=422,
            )
        if role_name != target.role.name:
            role = db.query(Role).filter_by(name=role_name).first()
            target.role_id = role.id
            changes.append(f"role->{role_name}")
    if "is_active" in data:
        active = bool(data.get("is_active"))
        if target.id == actor.id and not active:
            return JSONResponse(
                {"success": False, "message": "You cannot deactivate yourself."},
                status_code=422,
            )
        if active != target.is_active:
            target.is_active = active
            changes.append("activated" if active else "deactivated")
    if not changes:
        return JSONResponse({"success": False, "message": "Nothing to update."}, status_code=422)

    db.add(
        AuditLog(
            actor_user_id=actor.id,
            action="staff.update",
            details=f"Updated {target.email}: {', '.join(changes)}.",
        )
    )
    db.commit()
    db.refresh(target)
    return {
        "success": True,
        "message": "Staff account updated.",
        "data": _staff_json(target),
    }


@router.get("/settings")
def get_settings(
    _current: tuple = Depends(require_roles("admin")),
):
    """Admin-only readout of effective non-secret knobs (never secrets)."""
    from services.requests import max_upload_mb

    return {
        "success": True,
        "data": {
            "max_upload_mb": max_upload_mb(),
            "jwt_expires_hours": Config.JWT_EXPIRES_HOURS,
            "cors_origins": Config.CORS_ORIGINS,
            "flask_env": Config.FLASK_ENV,
            "rate_limit_auth_per_minute": Config.RATELIMIT_AUTH_PER_MINUTE,
        },
    }


def _audit_json(db: Session, log: AuditLog) -> dict:
    actor = db.get(User, log.actor_user_id) if log.actor_user_id else None
    return {
        "id": log.id,
        "actor_email": actor.email if actor else None,
        "action": log.action,
        "request_id": log.request_id,
        "details": log.details,
        "created_at": log.created_at.isoformat() if log.created_at else None,
    }


@router.get("/audit-logs")
def list_audit_logs(
    request: Request,
    _current: tuple = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    """Admin-only audit trail (staff decisions + admin changes)."""
    q = request.query_params
    action = (q.get("action") or "").strip() or None
    request_id = (q.get("request_id") or "").strip() or None
    try:
        page = max(int(q.get("page", 1)), 1)
        per_page = min(max(int(q.get("per_page", 20)), 1), 100)
    except ValueError:
        return JSONResponse({"success": False, "message": "Invalid pagination."}, status_code=422)

    query = db.query(AuditLog)
    if action:
        query = query.filter(AuditLog.action.ilike(f"%{action}%"))
    if request_id:
        try:
            query = query.filter_by(request_id=int(request_id))
        except ValueError:
            return JSONResponse({"success": False, "message": "Invalid request id."}, status_code=422)

    total = query.count()
    pages = max((total + per_page - 1) // per_page, 1)
    rows = (
        query.order_by(AuditLog.created_at.desc())
        .offset((page - 1) * per_page)
        .limit(per_page)
        .all()
    )
    return {
        "success": True,
        "data": {
            "items": [_audit_json(db, r) for r in rows],
            "page": page,
            "per_page": per_page,
            "total": total,
            "pages": pages,
        },
    }
