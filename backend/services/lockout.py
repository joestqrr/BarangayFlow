"""Account lockout tiers, failure counters and IP blocking (section 8.3).

All state is server-side. Reloading, clearing cookies, or re-enabling a button
in the browser cannot bypass it because the next request re-reads these rows.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone

from fastapi import Request
from sqlalchemy.orm import Session

from models import LoginAttempt, User
from services.activity import log_event, record_ip_failure, send_security_alert
from services.it107 import (
    IP_BLOCK_DURATION_MINUTES,
    IP_BLOCK_THRESHOLD,
    IP_BLOCK_WINDOW_MINUTES,
    LOCKOUT_TIERS,
    MAX_LOGIN_ATTEMPTS,
)


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _aware(value: datetime | None) -> datetime | None:
    if value is None:
        return None
    return value if value.tzinfo else value.replace(tzinfo=timezone.utc)


def active_lock(user: User | None) -> datetime | None:
    if user is None or user.locked_until is None:
        return None
    locked_until = _aware(user.locked_until)
    if locked_until > _now():
        return locked_until
    return None


def retry_after(until: datetime) -> int:
    return max(0, int((_aware(until) - _now()).total_seconds()))


def record_attempt(
    db: Session,
    *,
    user: User | None,
    username_typed: str,
    request: Request | None,
    success: bool,
    reason: str,
) -> LoginAttempt:
    from services.activity import client_ip, user_agent

    row = LoginAttempt(
        user_id=user.id if user is not None else None,
        username_typed=username_typed[:255],
        ip_address=client_ip(request),
        user_agent=user_agent(request),
        success=success,
        reason=reason,
        created_at=_now(),
    )
    db.add(row)
    db.flush()
    return row


def register_failure(
    db: Session,
    *,
    user: User | None,
    username_typed: str,
    request: Request | None,
    reason: str = "bad_password",
) -> dict:
    """Record a failed attempt and apply the seeded lockout/IP rules."""
    from services.activity import client_ip

    record_attempt(
        db,
        user=user,
        username_typed=username_typed,
        request=request,
        success=False,
        reason=reason,
    )

    result: dict = {
        "locked_until": None,
        "tier": 0,
        "ip_blocked": False,
        # What the client shows as "attempt 3 of 5". For an unknown username
        # there is no row to count, so the caller gets None and the screen
        # falls back to the generic message.
        "failed_attempts": None,
        "max_attempts": MAX_LOGIN_ATTEMPTS,
    }
    if user is not None:
        user.failed_login_count = (user.failed_login_count or 0) + 1
        result["failed_attempts"] = user.failed_login_count
        # The tier is the highest row the counter has reached, not an exact
        # match. Matching exactly would stop locking after the last row, which
        # leaves an account with no cooldown once the IP block expires — the
        # one case where guessing gets cheaper by trying more.
        tier_hit = None
        for tier, (failures, seconds) in enumerate(LOCKOUT_TIERS, start=1):
            if user.failed_login_count >= failures:
                tier_hit = (tier, seconds)
        if tier_hit is not None:
            tier, seconds = tier_hit
            user.lockout_tier = tier
            user.locked_until = _now() + timedelta(seconds=seconds)
            result["tier"] = tier
            result["locked_until"] = user.locked_until
            log_event(
                db,
                f"LOCKOUT_TIER_{tier}",
                request=request,
                user=user,
                username_typed=username_typed,
                details=f"failures={user.failed_login_count}; seconds={seconds}",
            )
            send_security_alert(
                db,
                user,
                event="Failed sign-in attempts on your account",
                failed_attempts=user.failed_login_count,
                request=request,
            )

    db.flush()
    blocked = record_ip_failure(
        db,
        client_ip(request),
        threshold=IP_BLOCK_THRESHOLD,
        window_minutes=IP_BLOCK_WINDOW_MINUTES,
        block_minutes=IP_BLOCK_DURATION_MINUTES,
    )
    if blocked:
        result["ip_blocked"] = True
        log_event(
            db,
            "IP_BLOCKED",
            request=request,
            username_typed=username_typed,
            details=f"threshold={IP_BLOCK_THRESHOLD} failures in {IP_BLOCK_WINDOW_MINUTES} min",
        )
    db.commit()
    return result


def register_success(db: Session, user: User, request: Request | None) -> None:
    user.failed_login_count = 0
    user.lockout_tier = 0
    user.locked_until = None
    user.last_login_at = _now()
    record_attempt(
        db,
        user=user,
        username_typed=user.username or user.email,
        request=request,
        success=True,
        reason="ok",
    )
    db.commit()
