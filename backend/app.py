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
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from config import Config

load_dotenv()


def _cors_origins():
    raw = (Config.CORS_ORIGINS or "*").strip()
    if raw == "*":
        return ["*"]
    return [o.strip() for o in raw.split(",") if o.strip()]


def create_app() -> FastAPI:
    app = FastAPI(title="BarangayFlow API", version="6.0.0")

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
        response = await call_next(request)
        # Baseline headers (Phase 9). HTTPS/HSTS terminate at staging.
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "no-referrer"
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

    @app.get("/", include_in_schema=False)
    def index():
        return {
            "success": True,
            "message": "BarangayFlow API (FastAPI). See /api/health.",
        }

    return app


app = create_app()


if __name__ == "__main__":
    import uvicorn

    uvicorn.run(
        "app:app",
        host="0.0.0.0",
        port=5000,
        reload=(Config.FLASK_ENV == "development"),
    )
