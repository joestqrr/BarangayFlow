"""OTP issue, verification and resend rules (section 6).

Every code is six digits from ``secrets``, stored only as a hash, scoped to a
purpose (register/login/reset), with an expiry, an attempt counter and a tiny
opaque challenge so the next step cannot be guessed. Three wrong entries
cancel the code even if the fourth would be correct.
"""

from __future__ import annotations

import secrets
from datetime import datetime, timedelta, timezone

from fastapi import Request
from sqlalchemy import func
from sqlalchemy.orm import Session
from werkzeug.security import check_password_hash, generate_password_hash

from models import OtpCode, User
from services import mailer
from services.activity import log_event
from services.it107 import (
    OTP_EXPIRY_MINUTES,
    OTP_MAX_ATTEMPTS,
    OTP_RESEND_COOLDOWN_SECONDS,
    OTP_RESEND_LIMIT,
    OTP_RESEND_WINDOW_MINUTES,
)


class OtpError(Exception):
    def __init__(self, message: str, status_code: int = 400):
        super().__init__(message)
        self.message = message
        self.status_code = status_code


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _aware(value: datetime) -> datetime:
    """SQLite drops tzinfo; PostgreSQL keeps it. Normalise before comparing."""
    return value if value.tzinfo else value.replace(tzinfo=timezone.utc)


def _new_code() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


def _latest(db: Session, user_id: int, purpose: str) -> OtpCode | None:
    return (
        db.query(OtpCode)
        .filter_by(user_id=user_id, purpose=purpose)
        .order_by(OtpCode.id.desc())
        .first()
    )


def issue_otp(
    db: Session, user: User, purpose: str, request: Request | None
) -> tuple[OtpCode, str]:
    """Create and email a new code; cancels any earlier unused code.

    Raises OtpError for the 60-second cooldown and the 3-per-15-minutes cap.
    """
    now = _now()
    latest = _latest(db, user.id, purpose)
    if latest is not None:
        elapsed = (now - _aware(latest.created_at)).total_seconds()
        if elapsed < OTP_RESEND_COOLDOWN_SECONDS:
            wait = int(OTP_RESEND_COOLDOWN_SECONDS - elapsed)
            raise OtpError(
                f"Please wait {wait} seconds before requesting another code.", 429
            )

    window_start = now - timedelta(minutes=OTP_RESEND_WINDOW_MINUTES)
    recent = (
        db.query(func.count(OtpCode.id))
        .filter(
            OtpCode.user_id == user.id,
            OtpCode.purpose == purpose,
            OtpCode.created_at >= window_start,
        )
        .scalar()
        or 0
    )
    if recent >= OTP_RESEND_LIMIT:
        raise OtpError(
            "Too many codes requested. Try again in 15 minutes.", 429
        )

    # Requesting a new code cancels the previous one.
    db.query(OtpCode).filter(
        OtpCode.user_id == user.id,
        OtpCode.purpose == purpose,
        OtpCode.used_at.is_(None),
    ).update({OtpCode.used_at: now}, synchronize_session=False)

    code = _new_code()
    row = OtpCode(
        user_id=user.id,
        purpose=purpose,
        code_hash=generate_password_hash(code),
        challenge=secrets.token_urlsafe(24)[:64],
        expires_at=now + timedelta(minutes=OTP_EXPIRY_MINUTES),
        attempts=0,
        created_at=now,
    )
    db.add(row)
    db.flush()

    sent = mailer.send_otp(user.email, code, purpose, OTP_EXPIRY_MINUTES)
    if not sent:
        row.used_at = now
        db.commit()
        raise OtpError("We could not send the code. Please try again later.", 502)

    log_event(
        db,
        "OTP_SENT",
        request=request,
        user=user,
        username_typed=user.username or user.email,
        details=f"purpose={purpose}",
    )
    db.commit()
    return row, code


def verify_otp(
    db: Session, challenge: str, purpose: str, code: str, request: Request | None
) -> tuple[User, OtpCode]:
    """Check a code. Raises OtpError with a deliberately generic message."""
    row = db.query(OtpCode).filter_by(challenge=challenge, purpose=purpose).first()
    if row is None:
        raise OtpError("That code is not valid. Request a new one.", 400)

    if row.used_at is not None:
        raise OtpError("That code has already been used. Request a new one.", 400)

    if row.attempts >= OTP_MAX_ATTEMPTS:
        row.used_at = _now()
        db.commit()
        _log_failure(db, row, request, "attempts_exceeded")
        raise OtpError("That code was cancelled. Request a new one.", 400)

    if _aware(row.expires_at) <= _now():
        row.used_at = _now()
        db.commit()
        _log_failure(db, row, request, "expired")
        raise OtpError("That code has expired. Request a new one.", 400)

    if not check_password_hash(row.code_hash, str(code or "").strip()):
        row.attempts += 1
        if row.attempts >= OTP_MAX_ATTEMPTS:
            row.used_at = _now()
        db.commit()
        _log_failure(db, row, request, "wrong_code")
        raise OtpError("That code is not valid. Request a new one.", 400)

    row.used_at = _now()
    db.commit()
    user = db.get(User, row.user_id)
    if user is None:
        raise OtpError("That code is not valid. Request a new one.", 400)
    return user, row


def _log_failure(db: Session, row: OtpCode, request: Request | None, reason: str) -> None:
    user = db.get(User, row.user_id)
    log_event(
        db,
        "OTP_FAILED",
        request=request,
        user=user,
        username_typed=(user.username or user.email) if user else None,
        details=f"purpose={row.purpose}; reason={reason}",
        commit=True,
    )


def cooldown_remaining(db: Session, user_id: int, purpose: str) -> int:
    latest = _latest(db, user_id, purpose)
    if latest is None:
        return 0
    elapsed = (_now() - _aware(latest.created_at)).total_seconds()
    return max(0, int(OTP_RESEND_COOLDOWN_SECONDS - elapsed))
