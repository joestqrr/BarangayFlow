"""Authentication service: password hashing, JWT, and RBAC dependencies.

- Hashing uses Werkzeug's scrypt (same as the Flask version, so existing
  password hashes keep verifying after the FastAPI port).
- Tokens are HS256 JWTs carrying sub (user id) + role + expiry.
- The token's ``role`` claim is a convenience hint only. Authorization reads
  the role, barangay, and permissions from the **database user row**, so a
  stale or forged claim can never widen access (Phase A tenant rule).
- Every sensitive route must depend on get_current_user / require_roles /
  require_permission. Hiding UI elements in Flutter is never a substitute.
"""

import re
from datetime import datetime, timedelta, timezone

import jwt
from fastapi import Depends, Request
from sqlalchemy.orm import Session
from werkzeug.security import check_password_hash, generate_password_hash

from config import Config
from database import get_db
from models import ROLE_SUPER_ADMIN, User, role_name

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
MIN_PASSWORD_LEN = 8


class AuthError(Exception):
    """Raised by auth dependencies; rendered as {"success": False, ...}."""

    def __init__(self, message: str, status_code: int = 401):
        super().__init__(message)
        self.message = message
        self.status_code = status_code


def hash_password(password: str) -> str:
    return generate_password_hash(password)


def verify_password(password_hash: str, password: str) -> bool:
    if not password_hash or password_hash.startswith("NOT_SET_"):
        return False
    return check_password_hash(password_hash, password)


def create_token(user: User, jti: str | None = None) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user.id),
        "role": user.role.name,
        "iat": now,
        "exp": now + timedelta(hours=Config.JWT_EXPIRES_HOURS),
    }
    if jti:
        payload["jti"] = jti
    return jwt.encode(payload, Config.JWT_SECRET_KEY, algorithm="HS256")


def decode_token(token: str) -> dict:
    return jwt.decode(token, Config.JWT_SECRET_KEY, algorithms=["HS256"])


def validate_email(email: str) -> str | None:
    if not email or not EMAIL_RE.match(email.strip()):
        return "Valid email is required."
    return None


def validate_password(password: str) -> str | None:
    if not password or len(password) < MIN_PASSWORD_LEN:
        return f"Password must be at least {MIN_PASSWORD_LEN} characters."
    return None


def _bearer_token(request: Request) -> str | None:
    auth = request.headers.get("Authorization", "")
    if auth.startswith("Bearer "):
        token = auth[7:].strip()
        return token or None
    return None


def get_current_user(
    request: Request, db: Session = Depends(get_db)
) -> tuple[User, str]:
    """Require a valid, non-expired JWT for an active user.

    Returns (user, role). Raises AuthError -> 401 JSON envelope.
    """
    token = _bearer_token(request)
    if not token:
        raise AuthError("Authentication required.", 401)
    try:
        payload = decode_token(token)
    except jwt.ExpiredSignatureError:
        raise AuthError("Session expired. Please sign in again.", 401)
    except jwt.InvalidTokenError:
        raise AuthError("Invalid session. Please sign in again.", 401)
    try:
        user_id = int(payload["sub"])
    except (KeyError, TypeError, ValueError):
        raise AuthError("Invalid session. Please sign in again.", 401)
    user = db.get(User, user_id)
    if user is None or not user.is_active:
        raise AuthError("Account is not active.", 401)
    # IT 107: a token is only half of a session. The server-side row must
    # still exist, be unrevoked, and be inside the seeded idle timeout.
    from config import it107_enforce

    if it107_enforce():
        from services.secure_session import get_live_session

        jti = payload.get("jti")
        if not jti:
            raise AuthError("Session expired. Please sign in again.", 401)
        session_row = get_live_session(db, str(jti), "session")
        if session_row is None or session_row.user_id != user.id:
            raise AuthError("Session expired. Please sign in again.", 401)
    # Role and barangay come from the row, not from the token payload.
    role = role_name(user)
    if not role:
        raise AuthError("Invalid session. Please sign in again.", 401)
    return user, role


def require_roles(*roles: str):
    """Require one of the given roles (read from the database user row)."""

    def guard(
        request: Request, db: Session = Depends(get_db)
    ) -> tuple[User, str]:
        user, role = get_current_user(request, db)
        if role not in roles:
            raise AuthError("Forbidden.", 403)
        return user, role

    return guard


def require_permission(*required: str):
    """Permission dependency; implemented with the tenant rules.

    Lives in ``services/tenancy.py`` because a permission-gated route is always
    barangay-scoped. Imported lazily here to keep the module graph acyclic.
    """
    from services.tenancy import require_permission as _require_permission

    return _require_permission(*required)


__all__ = [
    "AuthError",
    "ROLE_SUPER_ADMIN",
    "create_token",
    "decode_token",
    "get_current_user",
    "hash_password",
    "require_permission",
    "require_roles",
    "validate_email",
    "validate_password",
    "verify_password",
]
