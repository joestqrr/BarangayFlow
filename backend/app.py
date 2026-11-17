"""BarangayFlow FastAPI API — Phase 4+ with auth + RBAC.

Run from backend/ folder:
    pip install -r requirements.txt
    alembic upgrade head
    python -m seed  (or: uvicorn app:app --reload)
    uvicorn app:app --host 0.0.0.0 --port 5000 --reload

Health check:
    GET http://localhost:5000/api/health
    Docs: http://localhost:5000/docs
"""

from dotenv import load_dotenv

# Load .env BEFORE config.py reads its class attributes (JWT secret, CORS,
# rate limit). database_uri()/smtp_settings()/it107_enforce() read live, but
# the Config class does not.
load_dotenv()

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from config import Config

import logging
from pathlib import Path

#: Authenticated state-changing routes require a per-session CSRF token.
#: Entry points that run before a session exists are protected by CAPTCHA and
#: are deliberately exempt.
_CSRF_EXEMPT = {
    "/api/auth/register",
    "/api/auth/login",
    "/api/secure/register",
    "/api/secure/verify-otp",
    "/api/secure/resend-otp",
    "/api/secure/login",
    "/api/secure/login/verify-otp",
    "/api/secure/forgot/start",
    "/api/secure/forgot/answer",
    "/api/secure/forgot/verify-otp",
    "/api/secure/change-password",
}


def _cors_origins():
    raw = (Config.CORS_ORIGINS or "*").strip()
    if raw == "*":
        return ["*"]
    return [o.strip() for o in raw.split(",") if o.strip()]


def _configure_error_log() -> None:
    logger = logging.getLogger("barangayflow")
    if logger.handlers:
        return
    path = Path(__file__).resolve().parent / "logs" / "it107_errors.log"
    path.parent.mkdir(parents=True, exist_ok=True)
    handler = logging.FileHandler(path, encoding="utf-8")
    handler.setFormatter(
        logging.Formatter("%(asctime)s %(levelname)s %(name)s %(message)s")
    )
    logger.addHandler(handler)
    logger.setLevel(logging.INFO)


def create_app() -> FastAPI:
    app = FastAPI(title="BarangayFlow API", version="6.0.0")

    # Protection 10: real errors go to backend/logs, never to the browser.
    _configure_error_log()

    app.add_middleware(
        CORSMiddleware,
        allow_origins=_cors_origins(),
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    # Import models so metadata is registered for init_db / alembic.
    import models  # noqa: F401
    from routes.admin import router as admin_router
    from routes.auth import router as auth_router
    from routes.barangays import router as barangays_router
    from routes.catalog_admin import router as catalog_admin_router
    from routes.document_types import router as doc_types_router
    from routes.health import router as health_router
    from routes.it107_auth import router as secure_auth_router
    from routes.it107_dashboard import router as security_dashboard_router
    from routes.notifications import router as notifications_router
    from routes.reports import router as reports_router
    from routes.requests import router as requests_router
    from routes.staff import router as staff_router
    from routes.verification import router as verification_router
    from routes.verification import staff_router as staff_verifications_router

    # Routers (notifications: in-app authoritative, push/email pluggable
    # via services/notifications.py — nothing paid wired by default)
    for r in (
        health_router,
        auth_router,
        # IT 107 secure registration / OTP / recovery / monitoring.
        secure_auth_router,
        security_dashboard_router,
        # Public directory: the signup screen needs it before an account exists.
        barangays_router,
        admin_router,
        doc_types_router,
        # Phase B: draft/publish/version history (catalog.edit / .publish).
        catalog_admin_router,
        requests_router,
        staff_router,
        reports_router,
        notifications_router,
        # Phase D: resident identity status/uploads and the staff review queue.
        verification_router,
        staff_verifications_router,
    ):
        app.include_router(r)

    from services.auth import AuthError
    from services.rate_limit import RateLimitError

    @app.exception_handler(AuthError)
    async def _auth_handler(_request: Request, exc: AuthError):
        return JSONResponse(
            {"success": False, "message": exc.message},
            status_code=exc.status_code,
        )

    @app.exception_handler(RateLimitError)
    async def _rate_limit_handler(_request: Request, exc: RateLimitError):
        return JSONResponse(
            {"success": False, "message": exc.message}, status_code=429
        )

    @app.middleware("http")
    async def _hardening(request: Request, call_next):
        # Cap every request body (uploads + 2 MB headroom so multipart
        # framing never masks the service's precise 413 message).
        try:
            max_len = int(getattr(Config, "MAX_CONTENT_LENGTH", 0)) or 0
        except (TypeError, ValueError):
            max_len = 0
        if max_len:
            clen = request.headers.get("content-length")
            try:
                if clen is not None and int(clen) > max_len:
                    return JSONResponse(
                        {"success": False, "message": "Request is too large."},
                        status_code=413,
                    )
            except ValueError:
                pass

        # IT 107 protection 3: CSRF. Bearer tokens already make classic
        # cookie CSRF impossible, but the rubric asks for a server-checked
        # token on every authenticated mutation, so we enforce one.
        from config import it107_enforce

        if it107_enforce() and request.method in {"POST", "PUT", "PATCH", "DELETE"}:
            path = request.url.path.rstrip("/") or "/"
            auth = request.headers.get("Authorization", "")
            if path not in _CSRF_EXEMPT and auth.startswith("Bearer "):
                from database import SessionLocal
                from models import SecuritySession
                from services.activity import log_event
                from services.auth import decode_token

                try:
                    payload = decode_token(auth[7:].strip())
                    jti = payload.get("jti")
                except Exception:
                    jti = None
                if jti:
                    db = SessionLocal()
                    try:
                        row = db.get(SecuritySession, str(jti))
                        supplied = request.headers.get("X-CSRF-Token", "")
                        if (
                            row is None
                            or row.revoked_at is not None
                            or row.csrf_token != supplied
                        ):
                            log_event(
                                db,
                                "CSRF_REJECTED",
                                request=request,
                                details=path,
                                commit=True,
                            )
                            return JSONResponse(
                                {
                                    "success": False,
                                    "message": "Invalid request token. Sign in again.",
                                },
                                status_code=403,
                            )
                    finally:
                        db.close()

        response = await call_next(request)
        # Baseline headers (Phase 9). HTTPS/HSTS terminate at staging.
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "no-referrer"
        response.headers["Content-Security-Policy"] = (
            "default-src 'none'; frame-ancestors 'none'; base-uri 'none'"
        )
        if request.url.path == "/api/secure/captcha":
            # The reCAPTCHA page is the one deliberately embeddable page: it
            # contains no account data, only Google's public checkbox.
            # MutableHeaders has no .pop(), so delete by key when present.
            if "x-frame-options" in response.headers:
                del response.headers["x-frame-options"]
            response.headers["Content-Security-Policy"] = (
                "default-src 'self' https://www.google.com https://www.gstatic.com; "
                "script-src 'self' https://www.google.com https://www.gstatic.com "
                "'unsafe-inline'; style-src 'self' 'unsafe-inline'; "
                "frame-ancestors *"
            )
        if request.url.path.startswith(("/api/auth", "/api/secure")):
            response.headers["Cache-Control"] = "no-store"
        return response

    @app.exception_handler(404)
    async def _not_found(_request: Request, _exc):
        return JSONResponse(
            {"success": False, "message": "Not found"}, status_code=404
        )

    @app.exception_handler(500)
    async def _server_error(_request: Request, _exc):
        # Never leak sensitive details or PII in logs/responses.
        return JSONResponse(
            {"success": False, "message": "Internal server error"},
            status_code=500,
        )

    @app.exception_handler(Exception)
    async def _unhandled(_request: Request, exc: Exception):
        # The user sees a generic message. The real traceback goes to a file
        # outside any web root (protection 10).
        logging.getLogger("barangayflow").exception("Unhandled error", exc_info=exc)
        return JSONResponse(
            {"success": False, "message": "Internal server error"},
            status_code=500,
        )

    @app.get("/", include_in_schema=False)
    def index():
        return {
            "success": True,
            "message": "BarangayFlow API (FastAPI). See /api/health.",
        }

    return app


app = create_app()


if __name__ == "__main__":
    import os

    import uvicorn

    # PORT lets a second checkout run beside the first. Windows reports an
    # occupied port as "WinError 10013 access permissions", so the message
    # below turns that into something readable before uvicorn starts.
    port = int(os.getenv("PORT", "5000"))
    try:
        import socket

        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
            probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            probe.bind(("0.0.0.0", port))
    except OSError:
        raise SystemExit(
            f"Port {port} is already in use. Stop the other server "
            f"(it is probably the API on http://localhost:{port}) or use a "
            f"different port:\n"
            f"  PowerShell:  $env:PORT=5001; python app.py\n"
            f"  cmd.exe:     set PORT=5001 && python app.py"
        )

    uvicorn.run(
        "app:app",
        host="0.0.0.0",
        port=port,
        reload=(Config.FLASK_ENV == "development"),
    )
