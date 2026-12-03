"""Server-side sessions, CSRF tokens and one-time reset grants (IT 107)."""

from __future__ import annotations

import secrets
from datetime import datetime, timedelta, timezone

from fastapi import Request
from sqlalchemy.orm import Session

from models import SecuritySession, User
from services.activity import client_ip, user_agent
from services.it107 import IDLE_TIMEOUT_SECONDS


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _aware(value: datetime | None) -> datetime | None:
    if value is None:
        return None
    return value if value.tzinfo else value.replace(tzinfo=timezone.utc)


def new_token() -> str:
    return secrets.token_urlsafe(32)[:64]


def create_session(db: Session, user: User, request: Request | None) -> tuple[SecuritySession, str]:
    """Create a signed-in session; returns (row, csrf_token)."""
    row = SecuritySession(
        id=new_token(),
        user_id=user.id,
        purpose="session",
        csrf_token=secrets.token_hex(32),
        ip_address=client_ip(request),
        user_agent=user_agent(request),
        created_at=_now(),
        last_seen_at=_now(),
    )
    db.add(row)
    db.flush()
    return row, row.csrf_token


def create_reset_grant(db: Session, user: User, request: Request | None) -> SecuritySession:
    """Short-lived proof that steps 1–5 of Forgot Password were completed."""
    row = SecuritySession(
        id=new_token(),
        user_id=user.id,
        purpose="reset",
        csrf_token=secrets.token_hex(32),
        ip_address=client_ip(request),
        user_agent=user_agent(request),
        created_at=_now(),
        last_seen_at=_now(),
        expires_at=_now() + timedelta(minutes=10),
    )
    db.add(row)
    db.flush()
    return row


def get_live_session(db: Session, token_id: str, purpose: str = "session") -> SecuritySession | None:
    row = db.get(SecuritySession, token_id)
    if row is None or row.purpose != purpose or row.revoked_at is not None:
        return None
    if row.expires_at is not None and _aware(row.expires_at) <= _now():
        row.revoked_at = _now()
        db.commit()
        return None
    if purpose == "session":
        idle_deadline = _aware(row.last_seen_at) + timedelta(
            seconds=IDLE_TIMEOUT_SECONDS
        )
        if idle_deadline <= _now():
            row.revoked_at = _now()
            db.commit()
            return None
        row.last_seen_at = _now()
        db.commit()
    return row


def revoke(db: Session, row: SecuritySession) -> None:
    row.revoked_at = _now()
    db.commit()


def revoke_all_for_user(db: Session, user_id: int, purpose: str = "session") -> None:
    rows = (
        db.query(SecuritySession)
        .filter_by(user_id=user_id, purpose=purpose, revoked_at=None)
        .all()
    )
    now = _now()
    for row in rows:
        row.revoked_at = now
    db.commit()
