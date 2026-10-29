"""Barangay admin routes: provision staff accounts, settings, audit log.

Every route is barangay-scoped: an admin of Barangay A can never list, edit,
or provision an account of Barangay B (404), and ``super_admin`` must use
platform endpoints instead of these.
"""

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from config import Config
from database import get_db
from models import PERMISSIONS, AuditLog, Barangay, Role, User, permissions_for
from services import verification, workflow
from services.auth import (
    hash_password,
    validate_email,
    validate_password,
)
from services.tenancy import (
    assert_user_barangay,
    require_permission,
    tenant_of,
)

router = APIRouter(prefix="/api/admin", tags=["admin"])

STAFF_ROLES = ("staff", "admin")


def _staff_json(user: User) -> dict:
    return {
        "id": user.id,
        "email": user.email,
        "role": user.role.name,
        "barangay_id": user.barangay_id,
        "permissions": sorted(permissions_for(user)),
        # True when the grants are explicit rather than role defaults.
        "permissions_custom": isinstance(user.permissions, list),
        "is_active": user.is_active,
        "created_at": user.created_at.isoformat() if user.created_at else None,
    }


def _parse_permissions(raw, actor) -> tuple:
    """Validate a permission grant list. Returns ``(value, error)``.

    A caller can never grant a permission it does not hold itself, so an
    admin cannot widen its own or anyone else's reach beyond the role design.
    """
    if raw is None:
        return None, None
    if not isinstance(raw, list):
        return None, "Permissions must be a list."
    allowed = set(PERMISSIONS) & permissions_for(actor)
    wanted = set()
    for entry in raw:
        if not isinstance(entry, str) or entry not in PERMISSIONS:
            return None, "Unknown permission."
        if entry not in allowed:
            return None, "You cannot grant a permission you do not hold."
        wanted.add(entry)
    return sorted(wanted), None


async def _json_body(request: Request) -> dict:
    try:
        data = await request.json()
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


@router.post("/staff")
async def create_staff(
    request: Request,
    current: tuple = Depends(require_permission("staff.manage")),
    db: Session = Depends(get_db),
):
    """Provision a staff/admin account inside the caller's barangay."""
    actor, _role = current
    tenant = tenant_of(actor)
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

    granted, perm_err = _parse_permissions(data.get("permissions"), actor)
    if perm_err:
        return JSONResponse({"success": False, "message": perm_err}, status_code=422)

    role = db.query(Role).filter_by(name=role_name).first()
    # Every provisioned account belongs to the actor's barangay.
    assert_user_barangay(role_name, tenant)
    user = User(
        email=email,
        password_hash=hash_password(password),
        role_id=role.id,
        barangay_id=tenant,
        permissions=granted,
    )
    db.add(user)
    db.flush()
    db.add(
        AuditLog(
            barangay_id=tenant,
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
    current: tuple = Depends(require_permission("staff.manage")),
    db: Session = Depends(get_db),
):
    actor, _role = current
    users = (
        db.query(User)
        .join(Role, Role.id == User.role_id)
        .filter(
            Role.name.in_(STAFF_ROLES),
            User.barangay_id == tenant_of(actor),
        )
        .order_by(User.created_at.desc())
        .all()
    )
    return {"success": True, "data": [_staff_json(u) for u in users]}


@router.patch("/staff/{user_id}")
async def update_staff(
    user_id: int,
    request: Request,
    current: tuple = Depends(require_permission("staff.manage")),
    db: Session = Depends(get_db),
):
    """Change a staff/admin role, permissions, or activation state.

    Guards: residents are never managed here (404); a staff account of another
    barangay is 404; an admin cannot change their own role or deactivate
    themselves (would lock everyone out).
    """
    actor, _role = current
    tenant = tenant_of(actor)
    target = db.get(User, user_id)
    if (
        target is None
        or target.role.name not in STAFF_ROLES
        or target.barangay_id != tenant
    ):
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
    if "permissions" in data:
        if target.id == actor.id:
            return JSONResponse(
                {"success": False, "message": "You cannot change your own permissions."},
                status_code=422,
            )
        granted, perm_err = _parse_permissions(data.get("permissions"), actor)
        if perm_err:
            return JSONResponse({"success": False, "message": perm_err}, status_code=422)
        if target.permissions != granted:
            target.permissions = granted
            changes.append(f"permissions->{','.join(granted) or 'none'}")
    if not changes:
        return JSONResponse({"success": False, "message": "Nothing to update."}, status_code=422)

    db.add(
        AuditLog(
            barangay_id=tenant,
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
    _current: tuple = Depends(require_permission("settings.edit")),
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


def _barangay_json(barangay: Barangay, config: dict, policy: dict, warnings: list) -> dict:
    """The caller's own tenant, including its effective workflow and policy."""
    return {
        "id": barangay.id,
        "name": barangay.name,
        "slug": barangay.slug,
        "reference_prefix": barangay.reference_prefix,
        "is_active": barangay.is_active,
        "accepting_registrations": barangay.accepting_registrations,
        "workflow": workflow.settings_json(config),
        # Phase D: the identity policy this barangay runs. Secrets never appear
        # here — the HMAC key lives in configuration, not in the database.
        "verification": verification.settings_json(policy),
        # Degraded-read notes: a saved value that is not in effect, so staff
        # are never surprised by a label that did not stick.
        "warnings": warnings,
    }


def _own_barangay(db: Session, actor) -> Barangay | None:
    """The tenant from the database user row — never an id from the request."""
    return db.get(Barangay, tenant_of(actor))


@router.get("/barangay")
def get_barangay(
    current: tuple = Depends(require_permission("settings.edit")),
    db: Session = Depends(get_db),
):
    """Own tenant only: identity fields plus the effective workflow config."""
    actor, _role = current
    barangay = _own_barangay(db, actor)
    if barangay is None:
        return JSONResponse({"success": False, "message": "Not found."}, status_code=404)
    warnings: list = []
    config = workflow.load_config(barangay, warnings)
    policy = verification.load_policy(barangay, warnings)
    return {"success": True, "data": _barangay_json(barangay, config, policy, warnings)}


@router.patch("/barangay")
async def update_barangay(
    request: Request,
    current: tuple = Depends(require_permission("settings.edit")),
    db: Session = Depends(get_db),
):
    """Publish a workflow configuration and/or an identity policy.

    Validation runs before any write, so a 422 leaves both stored blobs exactly
    as they were. Each section that is saved writes one append-only audit row
    with a compact before/after diff.
    """
    actor, _role = current
    tenant = tenant_of(actor)
    barangay = _own_barangay(db, actor)
    if barangay is None:
        return JSONResponse({"success": False, "message": "Not found."}, status_code=404)

    data = await _json_body(request)
    if not data:
        return JSONResponse(
            {"success": False, "message": "Nothing to update."}, status_code=422
        )

    # A body that names a tenant is a probe, not a field: the tenant always
    # comes from the user row. Another barangay's id is 404 (never 403).
    for key in ("barangay_id", "id"):
        if key in data:
            try:
                same = int(data[key]) == tenant
            except (TypeError, ValueError):
                same = False
            if not same:
                return JSONResponse(
                    {"success": False, "message": "Not found."}, status_code=404
                )
            return JSONResponse(
                {
                    "success": False,
                    "message": "The tenant is taken from your account, not the body.",
                    "errors": {key: "Not accepted."},
                },
                status_code=422,
            )

    supported = {"workflow_config", "verification_policy"}
    unsupported = sorted(set(data) - supported)
    if unsupported:
        return JSONResponse(
            {
                "success": False,
                "message": "Only the workflow and the identity policy can be changed here.",
                "errors": {key: "Not supported in this phase." for key in unsupported},
            },
            status_code=422,
        )
    if not (set(data) & supported):
        return JSONResponse(
            {
                "success": False,
                "message": "Nothing to publish.",
                "errors": {
                    "workflow_config": (
                        "Send a workflow configuration, a verification policy, or both."
                    )
                },
            },
            status_code=422,
        )

    # ---- validate everything before writing anything ---------------------
    before_config = workflow.load_config(barangay)
    config = None
    if "workflow_config" in data:
        # PATCH semantics: merged over what is in effect, so an omitted key
        # keeps its current value instead of snapping back to the default.
        proposed = workflow.merge_config(before_config, data["workflow_config"])
        config, errors = workflow.validate_config(proposed, db, tenant)
        if errors:
            # Nothing is written: ``barangay.workflow_config`` was never touched.
            return JSONResponse(
                {
                    "success": False,
                    "message": "Workflow configuration was not saved.",
                    "errors": errors,
                },
                status_code=422,
            )

    before_policy = verification.load_policy(barangay)
    policy = None
    if "verification_policy" in data:
        patch_policy = data["verification_policy"]
        if not isinstance(patch_policy, dict):
            return JSONResponse(
                {
                    "success": False,
                    "message": "Verification policy was not saved.",
                    "errors": {"verification_policy": "Must be an object."},
                },
                status_code=422,
            )
        # ``merge_policy`` drops unknown keys, so reject them here: a silently
        # ignored setting is a setting an admin believes is in force.
        unknown = sorted(set(patch_policy) - verification.POLICY_KEYS)
        if unknown:
            return JSONResponse(
                {
                    "success": False,
                    "message": "Verification policy was not saved.",
                    "errors": {
                        key: "Not a supported verification setting." for key in unknown
                    },
                },
                status_code=422,
            )
        proposed_policy = verification.merge_policy(before_policy, patch_policy)
        # The server owns the version; a client cannot pick one.
        proposed_policy["policy_version"] = (
            verification.policy_version_of(before_policy) + 1
        )
        policy, errors = verification.validate_policy(proposed_policy, db, tenant)
        if errors:
            return JSONResponse(
                {
                    "success": False,
                    "message": "Verification policy was not saved.",
                    "errors": errors,
                },
                status_code=422,
            )

    # ---- write -----------------------------------------------------------
    saved = []
    if config is not None:
        barangay.workflow_config = config
        db.add(
            AuditLog(
                barangay_id=tenant,
                actor_user_id=actor.id,
                action="workflow.published",
                details=workflow.diff_summary(before_config, config),
            )
        )
        saved.append("workflow")
    if policy is not None:
        barangay.verification_policy = policy
        # §8.7: residents already in the barangay move to `not_submitted` so
        # they can act on the new policy. Existing requests are untouched.
        changes = verification.apply_policy_reconciliation(db, tenant, policy)
        details = verification.diff_summary(before_policy, policy)
        if changes:
            details += f"; reconciled {len(changes)} account(s)"
        db.add(
            AuditLog(
                barangay_id=tenant,
                actor_user_id=actor.id,
                action="verification.policy.published",
                details=details,
            )
        )
        saved.append("identity policy")

    db.commit()
    db.refresh(barangay)
    warnings: list = []
    effective_config = workflow.load_config(barangay, warnings)
    effective_policy = verification.load_policy(barangay, warnings)
    return {
        "success": True,
        "message": "Saved: " + " and ".join(saved) + ".",
        "data": _barangay_json(
            barangay, effective_config, effective_policy, warnings
        ),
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
    current: tuple = Depends(require_permission("audit.view")),
    db: Session = Depends(get_db),
):
    """Audit trail for the caller's barangay (staff decisions + admin changes)."""
    actor, _role = current
    tenant = tenant_of(actor)
    q = request.query_params
    action = (q.get("action") or "").strip() or None
    request_id = (q.get("request_id") or "").strip() or None
    try:
        page = max(int(q.get("page", 1)), 1)
        per_page = min(max(int(q.get("per_page", 20)), 1), 100)
    except ValueError:
        return JSONResponse({"success": False, "message": "Invalid pagination."}, status_code=422)

    query = db.query(AuditLog).filter(AuditLog.barangay_id == tenant)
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
