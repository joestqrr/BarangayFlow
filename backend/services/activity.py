"""Activity logging, IP handling and security-alert delivery (IT 107).

The activity log is append-only from the application's point of view: this
module only ever inserts. The admin dashboard reads it and never writes.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

from fastapi import Request
from sqlalchemy import func
from sqlalchemy.orm import Session

from config import demo_inbox
from models import ActivityLog, IpBlock, LoginAttempt, User
from services import mailer

PHT = ZoneInfo("Asia/Manila")


def now_utc() -> datetime:
    return datetime.now(timezone.utc)


def now_ph() -> datetime:
    return datetime.now(PHT)


def ph_string(value: datetime | None = None) -> str:
    value = value or now_ph()
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc).astimezone(PHT)
    return value.astimezone(PHT).strftime("%Y-%m-%d %I:%M %p PHT")


def client_ip(request: Request | None) -> str:
    if request is None:
        return "0.0.0.0"
    forwarded = (request.headers.get("X-Forwarded-For") or "").strip()
    if forwarded:
        return forwarded.split(",")[0].strip()[:64]
    return (request.client.host if request.client else "unknown")[:64]


def user_agent(request: Request | None) -> str:
    if request is None:
        return ""
    return (request.headers.get("User-Agent") or "")[:500]


def log_event(
    db: Session,
    event_type: str,
    *,
    request: Request | None = None,
    user: User | None = None,
    username_typed: str | None = None,
    details: str | None = None,
    commit: bool = False,
) -> ActivityLog:
    row = ActivityLog(
        event_type=event_type[:40],
        username_typed=(username_typed or "")[:255] or None,
        user_id=user.id if user is not None else None,
        ip_address=client_ip(request),
        user_agent=user_agent(request),
        details=(details or "")[:2000] or None,
        created_at=now_utc(),
    )
    db.add(row)
    if commit:
        db.commit()
    else:
        db.flush()
    return row


def is_ip_blocked(db: Session, ip_address: str) -> datetime | None:
    row = db.query(IpBlock).filter_by(ip_address=ip_address).first()
    if row is None:
        return None
    blocked_until = row.blocked_until
    if blocked_until.tzinfo is None:
        blocked_until = blocked_until.replace(tzinfo=timezone.utc)
    if blocked_until > now_utc():
        return blocked_until
    return None


def record_ip_failure(
    db: Session, ip_address: str, threshold: int, window_minutes: int, block_minutes: int
) -> bool:
    """Count failures from this IP in the window; block it at the threshold.

    Returns True when this call blocked the IP.
    """
    since = now_utc() - timedelta(minutes=window_minutes)
    failures = (
        db.query(func.count(LoginAttempt.id))
        .filter(
            LoginAttempt.ip_address == ip_address,
            LoginAttempt.success.is_(False),
            LoginAttempt.created_at >= since,
        )
        .scalar()
        or 0
    )
    if failures < threshold:
        return False

    # The failure that reached the threshold was already inserted, so the
    # count is inclusive.
    blocked_until = now_utc() + timedelta(minutes=block_minutes)
    row = db.query(IpBlock).filter_by(ip_address=ip_address).first()
    if row is None:
        row = IpBlock(
            ip_address=ip_address,
            failures=failures,
            blocked_until=blocked_until,
        )
        db.add(row)
    else:
        row.failures = failures
        row.blocked_until = blocked_until
    db.flush()
    return True


def send_security_alert(
    db: Session,
    user: User | None,
    event: str,
    failed_attempts: int,
    request: Request | None,
) -> bool:
    """Email the real owner and record ALERT_EMAIL_SENT.

    A username that does not exist has no owner to warn, so this is a no-op
    and the attacker still sees the ordinary screen.
    """
    if user is None:
        return False
    inbox = (user.email or "").strip() or demo_inbox()
    if not inbox:
        return False
    sent = mailer.send_security_alert(
        inbox,
        event=event,
        failed_attempts=failed_attempts,
        when_ph=ph_string(),
        ip_address=client_ip(request),
        user_agent=user_agent(request),
    )
    if sent:
        log_event(
            db,
            "ALERT_EMAIL_SENT",
            request=request,
            user=user,
            username_typed=user.username or user.email,
            details=f"{event}; attempts={failed_attempts}",
        )
    return sent
