"""Admin-only security monitoring dashboard (section 13).

Read-only by construction: this module only runs SELECTs against
``activity_log`` and ``security_flags``. There is no route that edits or
deletes a log row.

The Flutter staff console calls ``/api/admin/security/dashboard`` for the
initial render and ``/api/admin/security/live`` every 60 seconds. Both check
for an admin session on the server.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, Query, Request
from fastapi.responses import JSONResponse
from sqlalchemy import func
from sqlalchemy.orm import Session

from database import get_db
from models import ActivityLog, IpBlock, SecurityFlag, User
from services.activity import log_event, now_ph, now_utc, ph_string
from services.auth import get_current_user

router = APIRouter(prefix="/api/admin/security", tags=["security-dashboard"])

ADMIN_ROLES = ("admin", "super_admin")


def _guard(user: User, role: str, request: Request, db: Session, log_view: bool = True):
    if role not in ADMIN_ROLES:
        log_event(
            db,
            "ADMIN_ACCESS_DENIED",
            request=request,
            user=user,
            username_typed=user.username or user.email,
            details="dashboard",
            commit=True,
        )
        return JSONResponse(
            {"success": False, "message": "Access denied"}, status_code=403
        )
    if log_view:
        log_event(
            db,
            "ADMIN_VIEWED_DASHBOARD",
            request=request,
            user=user,
            username_typed=user.username or user.email,
            commit=True,
        )
    return None


def _as_pht(value: datetime | None) -> str | None:
    if value is None:
        return None
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return value.astimezone(now_ph().tzinfo).isoformat()


def _day_start_utc() -> datetime:
    start_ph = now_ph().replace(hour=0, minute=0, second=0, microsecond=0)
    return start_ph.astimezone(timezone.utc)


def _summary(db: Session) -> dict:
    start = _day_start_utc()
    now = now_utc()

    def count(event: str) -> int:
        return (
            db.query(func.count(ActivityLog.id))
            .filter(
                ActivityLog.event_type == event,
                ActivityLog.created_at >= start,
            )
            .scalar()
            or 0
        )

    locked = (
        db.query(func.count(User.id))
        .filter(User.locked_until.is_not(None), User.locked_until > now)
        .scalar()
        or 0
    )
    blocked = (
        db.query(func.count(IpBlock.id))
        .filter(IpBlock.blocked_until > now)
        .scalar()
        or 0
    )
    return {
        "logins_success": count("LOGIN_SUCCESS"),
        "logins_failed": count("LOGIN_FAILED"),
        "accounts_locked": locked,
        "ips_blocked": blocked,
        "otps_sent": count("OTP_SENT"),
        "otps_failed": count("OTP_FAILED"),
        "alerts_sent": count("ALERT_EMAIL_SENT"),
    }


def _hourly_failures(db: Session) -> list[dict]:
    since = now_utc() - timedelta(hours=24)
    rows = (
        db.query(ActivityLog.created_at)
        .filter(
            ActivityLog.event_type == "LOGIN_FAILED",
            ActivityLog.created_at >= since,
        )
        .all()
    )
    buckets: dict[str, int] = {}
    pht = now_ph().tzinfo
    for (created,) in rows:
        if created is None:
            continue
        if created.tzinfo is None:
            created = created.replace(tzinfo=timezone.utc)
        key = created.astimezone(pht).strftime("%Y-%m-%d %H:00")
        buckets[key] = buckets.get(key, 0) + 1
    # A complete 24-hour axis, oldest first, so the chart never collapses.
    result = []
    cursor = now_ph().replace(minute=0, second=0, microsecond=0) - timedelta(hours=23)
    for offset in range(24):
        moment = cursor + timedelta(hours=offset)
        key = moment.strftime("%Y-%m-%d %H:00")
        result.append({"hour": moment.strftime("%H:00"), "count": buckets.get(key, 0)})
    return result


def _top_ips(db: Session) -> list[dict]:
    since = now_utc() - timedelta(hours=24)
    rows = (
        db.query(
            ActivityLog.ip_address,
            func.count(ActivityLog.id).label("failures"),
        )
        .filter(
            ActivityLog.event_type == "LOGIN_FAILED",
            ActivityLog.created_at >= since,
            ActivityLog.ip_address.is_not(None),
        )
        .group_by(ActivityLog.ip_address)
        .order_by(func.count(ActivityLog.id).desc())
        .limit(5)
        .all()
    )
    now = now_utc()
    result = []
    for ip_address, failures in rows:
        block = db.query(IpBlock).filter_by(ip_address=ip_address).first()
        blocked_until = block.blocked_until if block is not None else None
        if blocked_until is not None and blocked_until.tzinfo is None:
            blocked_until = blocked_until.replace(tzinfo=timezone.utc)
        result.append(
            {
                "ip_address": ip_address,
                "failures": failures,
                "blocked": bool(blocked_until and blocked_until > now),
                "blocked_until": _as_pht(blocked_until),
            }
        )
    return result


def _flags(db: Session) -> list[dict]:
    rows = (
        db.query(SecurityFlag)
        .order_by(SecurityFlag.created_at.desc())
        .limit(20)
        .all()
    )
    return [
        {
            "id": row.id,
            "pattern": row.pattern,
            "severity": row.severity,
            "target": row.target,
            "details": row.details,
            "date": row.flag_date.isoformat() if row.flag_date else None,
            "created_at": _as_pht(row.created_at),
        }
        for row in rows
    ]


def _events(
    db: Session,
    *,
    start: str | None,
    end: str | None,
    event_type: str | None,
    username: str | None,
    ip_address: str | None,
) -> list[dict]:
    query = db.query(ActivityLog)
    if start:
        try:
            query = query.filter(
                ActivityLog.created_at
                >= datetime.fromisoformat(start).replace(tzinfo=timezone.utc)
            )
        except ValueError:
            pass
    if end:
        try:
            query = query.filter(
                ActivityLog.created_at
                <= datetime.fromisoformat(end).replace(
                    hour=23, minute=59, second=59, tzinfo=timezone.utc
                )
            )
        except ValueError:
            pass
    if event_type:
        query = query.filter(ActivityLog.event_type == event_type)
    if username:
        query = query.filter(
            ActivityLog.username_typed.ilike(f"%{username}%")
        )
    if ip_address:
        query = query.filter(ActivityLog.ip_address.ilike(f"%{ip_address}%"))
    rows = query.order_by(ActivityLog.created_at.desc()).limit(50).all()
    return [
        {
            "id": row.id,
            "event_type": row.event_type,
            "username_typed": row.username_typed,
            "user_id": row.user_id,
            "ip_address": row.ip_address,
            "user_agent": row.user_agent,
            "details": row.details,
            "created_at": _as_pht(row.created_at),
            "created_at_ph": ph_string(row.created_at),
        }
        for row in rows
    ]


def _payload(
    db: Session,
    *,
    start: str | None = None,
    end: str | None = None,
    event_type: str | None = None,
    username: str | None = None,
    ip_address: str | None = None,
) -> dict:
    return {
        "summary": _summary(db),
        "hourly_failures": _hourly_failures(db),
        "top_ips": _top_ips(db),
        "flags": _flags(db),
        "events": _events(
            db,
            start=start,
            end=end,
            event_type=event_type,
            username=username,
            ip_address=ip_address,
        ),
        "generated_at": ph_string(),
        "window": "Last 24 hours",
    }


@router.get("/dashboard")
def dashboard(
    request: Request,
    start: str | None = Query(default=None),
    end: str | None = Query(default=None),
    event_type: str | None = Query(default=None),
    username: str | None = Query(default=None),
    ip_address: str | None = Query(default=None),
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, role = current
    denied = _guard(user, role, request, db)
    if denied is not None:
        return denied
    return {
        "success": True,
        "data": _payload(
            db,
            start=start,
            end=end,
            event_type=event_type,
            username=username,
            ip_address=ip_address,
        ),
    }


@router.get("/live")
def live(
    request: Request,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """The 60-second auto-refresh endpoint. Admin session required."""
    user, role = current
    denied = _guard(user, role, request, db, log_view=False)
    if denied is not None:
        return denied
    return {"success": True, "data": _payload(db)}
