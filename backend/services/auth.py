"""Authentication service: password hashing, JWT, and RBAC guards.

- Hashing uses Werkzeug's scrypt (a suitable password-hashing algorithm;
  no extra dependency beyond Flask).
- Tokens are HS256 JWTs carrying sub (user id) + role + expiry.
- Every sensitive route must use require_auth / require_roles.
  Hiding UI elements in Flutter is never a substitute.
"""

import re
from datetime import datetime, timedelta, timezone
from functools import wraps

import jwt
from flask import g, jsonify, request
from werkzeug.security import check_password_hash, generate_password_hash

from config import Config
from extensions import db
from models import User

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
MIN_PASSWORD_LEN = 8


def hash_password(password: str) -> str:
    return generate_password_hash(password)


def verify_password(password_hash: str, password: str) -> bool:
    if not password_hash or password_hash.startswith("NOT_SET_"):
        return False
    return check_password_hash(password_hash, password)


def create_token(user: User) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user.id),
        "role": user.role.name,
        "iat": now,
        "exp": now + timedelta(hours=Config.JWT_EXPIRES_HOURS),
    }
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


def _bearer_token() -> str | None:
    auth = request.headers.get("Authorization", "")
    if auth.startswith("Bearer "):
        token = auth[7:].strip()
        return token or None
    return None


def _unauthorized(message: str):
    return jsonify({"success": False, "message": message}), 401


def require_auth(fn):
    """Require a valid, non-expired JWT for an active user."""

    @wraps(fn)
    def wrapper(*args, **kwargs):
        token = _bearer_token()
        if not token:
            return _unauthorized("Authentication required.")
        try:
            payload = decode_token(token)
        except jwt.ExpiredSignatureError:
            return _unauthorized("Session expired. Please sign in again.")
        except jwt.InvalidTokenError:
            return _unauthorized("Invalid session. Please sign in again.")
        user = db.session.get(User, int(payload["sub"]))
        if user is None or not user.is_active:
            return _unauthorized("Account is not active.")
        g.current_user = user
        g.current_role = payload.get("role") or user.role.name
        return fn(*args, **kwargs)

    return wrapper


def require_roles(*roles: str):
    """Require one of the given roles (checked server-side from the token)."""

    def decorator(fn):
        @wraps(fn)
        @require_auth
        def wrapper(*args, **kwargs):
            if g.current_role not in roles:
                return (
                    jsonify({"success": False, "message": "Forbidden."}),
                    403,
                )
            return fn(*args, **kwargs)

        return wrapper

    return decorator
