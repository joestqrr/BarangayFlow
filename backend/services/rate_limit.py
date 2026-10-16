"""Fixed-window in-memory rate limiter (Phase 9 hardening).

Scope: brute-force protection for public auth endpoints on a single
instance. Staging/production should additionally terminate rate limiting
at the reverse proxy — this is defense in depth, documented as such.

Limits are read live from Config (RATELIMIT_AUTH_PER_MINUTE) so tests
and staging can tune them without a code change.
"""

import time

from fastapi import Request

from config import Config

_hits: dict[tuple[str, str], list[float]] = {}


class RateLimitError(Exception):
    def __init__(self, message: str = "Too many attempts. Try again soon."):
        super().__init__(message)
        self.message = message
        self.status_code = 429


def limit_per_minute() -> int:
    try:
        return max(int(getattr(Config, "RATELIMIT_AUTH_PER_MINUTE", 30)), 1)
    except (TypeError, ValueError):
        return 30


def _client_key(request: Request) -> str:
    forwarded = (request.headers.get("X-Forwarded-For") or "").strip()
    if forwarded:
        return forwarded.split(",")[0].strip()
    return request.client.host if request.client else "unknown"


def check_rate_limit(request: Request, scope: str) -> None:
    """Allow `limit_per_minute` calls per client per rolling 60s window."""
    now = time.monotonic()
    key = (scope, _client_key(request))
    bucket = [t for t in _hits.get(key, []) if t > now - 60]
    if len(bucket) >= limit_per_minute():
        raise RateLimitError()
    bucket.append(now)
    _hits[key] = bucket


def reset_limiter() -> None:
    """Clear all counters (used by tests)."""
    _hits.clear()
