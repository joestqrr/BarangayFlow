"""Admin-only routes: provision staff accounts and list them.

Residents can never reach these — require_roles enforces it on the backend
regardless of what the Flutter UI shows or what URL is typed.
"""

from flask import Blueprint, g, jsonify, request

from config import Config
from extensions import db
from models import AuditLog, Role, User
from services.auth import (
    hash_password,
    require_roles,
    validate_email,
    validate_password,
)

admin_bp = Blueprint("admin", __name__, url_prefix="/api/admin")

STAFF_ROLES = ("staff", "admin")


def _staff_json(user: User) -> dict:
    return {
        "id": user.id,
        "email": user.email,
        "role": user.role.name,
        "is_active": user.is_active,
        "created_at": user.created_at.isoformat() if user.created_at else None,
    }


@admin_bp.post("/staff")
@require_roles("admin")
def create_staff():
    """Provision a staff/admin account. Residents are never created here."""
    data = request.get_json(silent=True) or {}
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""
    role_name = (data.get("role") or "staff").strip().lower()

    if (err := validate_email(email)) or (err := validate_password(password)):
        return jsonify({"success": False, "message": err}), 422
    if role_name not in STAFF_ROLES:
        return (
            jsonify(
                {
                    "success": False,
                    "message": f"Role must be one of: {', '.join(STAFF_ROLES)}.",
                }
            ),
            422,
        )
    if User.query.filter_by(email=email).first():
        return (
            jsonify({"success": False, "message": "Email is already registered."}),
            409,
        )

    role = Role.query.filter_by(name=role_name).first()
    user = User(email=email, password_hash=hash_password(password), role_id=role.id)
    db.session.add(user)
    db.session.flush()
    db.session.add(
        AuditLog(
            actor_user_id=g.current_user.id,
            action="staff.create",
            details=f"Provisioned {role_name} account {email}.",
        )
    )
    db.session.commit()
    return (
        jsonify(
            {
                "success": True,
                "message": f"{role_name.capitalize()} account created.",
                "data": _staff_json(user),
            }
        ),
        201,
    )


@admin_bp.get("/staff")
@require_roles("admin")
def list_staff():
    users = (
        User.query.join(Role)
        .filter(Role.name.in_(STAFF_ROLES))
        .order_by(User.created_at.desc())
        .all()
    )
    return jsonify(
        {"success": True, "data": [_staff_json(u) for u in users]}
    )


@admin_bp.patch("/staff/<int:user_id>")
@require_roles("admin")
def update_staff(user_id: int):
    """Admin-only: change a staff/admin role or activate/deactivate.

    Guards: residents are never managed here (404); an admin cannot change
    their own role or deactivate themselves (would lock everyone out).
    """
    target = db.session.get(User, user_id)
    if target is None or target.role.name not in STAFF_ROLES:
        return jsonify({"success": False, "message": "Not found."}), 404
    data = request.get_json(silent=True) or {}
    if not data:
        return jsonify({"success": False, "message": "Nothing to update."}), 422

    changes = []
    if "role" in data:
        role_name = (data.get("role") or "").strip().lower()
        if role_name not in STAFF_ROLES:
            return (
                jsonify(
                    {
                        "success": False,
                        "message": f"Role must be one of: {', '.join(STAFF_ROLES)}.",
                    }
                ),
                422,
            )
        if target.id == g.current_user.id and role_name != target.role.name:
            return (
                jsonify(
                    {"success": False, "message": "You cannot change your own role."}
                ),
                422,
            )
        if role_name != target.role.name:
            role = Role.query.filter_by(name=role_name).first()
            target.role_id = role.id
            changes.append(f"role->{role_name}")
    if "is_active" in data:
        active = bool(data.get("is_active"))
        if target.id == g.current_user.id and not active:
            return (
                jsonify(
                    {"success": False, "message": "You cannot deactivate yourself."}
                ),
                422,
            )
        if active != target.is_active:
            target.is_active = active
            changes.append("activated" if active else "deactivated")
    if not changes:
        return jsonify({"success": False, "message": "Nothing to update."}), 422

    db.session.add(
        AuditLog(
            actor_user_id=g.current_user.id,
            action="staff.update",
            details=f"Updated {target.email}: {', '.join(changes)}.",
        )
    )
    db.session.commit()
    return jsonify(
        {
            "success": True,
            "message": "Staff account updated.",
            "data": _staff_json(target),
        }
    )


@admin_bp.get("/settings")
@require_roles("admin")
def get_settings():
    """Admin-only readout of effective non-secret knobs (never secrets)."""
    from services.requests import max_upload_mb

    return jsonify(
        {
            "success": True,
            "data": {
                "max_upload_mb": max_upload_mb(),
                "jwt_expires_hours": Config.JWT_EXPIRES_HOURS,
                "cors_origins": Config.CORS_ORIGINS,
                "flask_env": Config.FLASK_ENV,
                "rate_limit_auth_per_minute": Config.RATELIMIT_AUTH_PER_MINUTE,
            },
        }
    )


def _audit_json(log: AuditLog) -> dict:
    actor = db.session.get(User, log.actor_user_id) if log.actor_user_id else None
    return {
        "id": log.id,
        "actor_email": actor.email if actor else None,
        "action": log.action,
        "request_id": log.request_id,
        "details": log.details,
        "created_at": log.created_at.isoformat() if log.created_at else None,
    }


@admin_bp.get("/audit-logs")
@require_roles("admin")
def list_audit_logs():
    """Admin-only audit trail (staff decisions + admin changes)."""
    action = (request.args.get("action") or "").strip() or None
    request_id = (request.args.get("request_id") or "").strip() or None
    try:
        page = max(int(request.args.get("page", 1)), 1)
        per_page = min(max(int(request.args.get("per_page", 20)), 1), 100)
    except ValueError:
        return jsonify({"success": False, "message": "Invalid pagination."}), 422

    query = AuditLog.query
    if action:
        query = query.filter(AuditLog.action.ilike(f"%{action}%"))
    if request_id:
        try:
            query = query.filter_by(request_id=int(request_id))
        except ValueError:
            return jsonify({"success": False, "message": "Invalid request id."}), 422

    total = query.count()
    pages = max((total + per_page - 1) // per_page, 1)
    rows = (
        query.order_by(AuditLog.created_at.desc())
        .offset((page - 1) * per_page)
        .limit(per_page)
        .all()
    )
    return jsonify(
        {
            "success": True,
            "data": {
                "items": [_audit_json(r) for r in rows],
                "page": page,
                "per_page": per_page,
                "total": total,
                "pages": pages,
            },
        }
    )
