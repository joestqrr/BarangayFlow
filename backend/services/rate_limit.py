"""Fixed-window in-memory rate limiter (Phase 9 hardening).

Scope: brute-force protection for public auth endpoints on a single
instance. Staging/production should additionally terminate rate limiting
at the reverse proxy — this is defense in depth, documented as such.

Limits are read live from app config (RATELIMIT_AUTH_PER_MINUTE) so tests
and staging can tune them without a code change.
"""

import time
from functools import wraps

from flask import current_app, jsonify, request

_hits: dict[tuple[str, str], list[float]] = {}


def limit_per_minute() -> int:
    try:
        return max(int(current_app.config.get("RATELIMIT_AUTH_PER_MINUTE", 30)), 1)
    except (TypeError, ValueError):
        return 30


def _client_key() -> str:
    forwarded = (request.headers.get("X-Forwarded-For") or "").strip()
    if forwarded:
        return forwarded.split(",")[0].strip()
    return request.remote_addr or "unknown"


def rate_limit(scope: str):
    """Allow `limit_per_minute` calls per client per rolling 60s window."""

    def decorator(fn):
        @wraps(fn)
        def wrapper(*args, **kwargs):
            now = time.monotonic()
            key = (scope, _client_key())
            bucket = [t for t in _hits.get(key, []) if t > now - 60]
            if len(bucket) >= limit_per_minute():
                return (
                    jsonify(
                        {
                            "success": False,
                            "message": "Too many attempts. Try again soon.",
                        }
                    ),
                    429,
                )
            bucket.append(now)
            _hits[key] = bucket
            return fn(*args, **kwargs)

        return wrapper

    return decorator


def reset_limiter() -> None:
    """Clear all counters (used by tests)."""
    _hits.clear()
