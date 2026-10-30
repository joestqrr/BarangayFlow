"""BarangayFlow backend configuration.

Reads all secrets from environment variables.
Never hardcode passwords or keys here. See /.env.example
"""

import os


def _database_uri() -> str:
    uri = os.getenv("DATABASE_URL", "").strip()
    if not uri:
        # Local dev fallback when PostgreSQL is not installed yet.
        # PostgreSQL remains authoritative for staging/prod.
        return "sqlite:///./barangayflow_dev.db"
    # Heroku-style postgres:// -> SQLAlchemy postgresql://
    if uri.startswith("postgres://"):
        uri = uri.replace("postgres://", "postgresql://", 1)
    return uri


def database_uri() -> str:
    """Live read so tests can override DATABASE_URL without a restart."""
    return _database_uri()


class Config:
    # App env (kept as FLASK_ENV key for .env / settings-payload compat).
    FLASK_ENV = os.getenv("FLASK_ENV", os.getenv("APP_ENV", "development"))
    SECRET_KEY = os.getenv("SECRET_KEY", "dev-only-change-me")

    # Database — PostgreSQL is authoritative (Master Context section 9).
    # Example: postgresql://user:password@localhost:5432/barangayflow
    # Local fallback: sqlite:///./barangayflow_dev.db when DATABASE_URL unset.
    DATABASE_URL = os.getenv("DATABASE_URL", "")
    SQLALCHEMY_DATABASE_URI = _database_uri()
    SQLALCHEMY_TRACK_MODIFICATIONS = False
    SQLALCHEMY_ENGINE_OPTIONS = {"pool_pre_ping": True}

    # Auth
    JWT_SECRET_KEY = os.getenv("JWT_SECRET_KEY", "dev-only-change-me")
    JWT_EXPIRES_HOURS = int(os.getenv("JWT_EXPIRES_HOURS", "12"))

    # CORS — Flutter app origin(s), comma-separated
    CORS_ORIGINS = os.getenv("CORS_ORIGINS", "*")

    # Attachments — metadata in PostgreSQL, bytes in this protected folder.
    # Never served as public URLs; downloads require auth.
    UPLOAD_DIR = os.getenv("UPLOAD_DIR", "")
    MAX_UPLOAD_MB = int(os.getenv("MAX_UPLOAD_MB", "5"))

    # Phase D: identity evidence is written outside the public tree
    # (default ``backend/uploads/private``), and an ID number is only ever
    # stored as a keyed HMAC — the secret must live outside the database
    # (plan section 11.5). Unset means "store the last four digits only".
    VERIFICATION_UPLOAD_DIR = os.getenv("VERIFICATION_UPLOAD_DIR", "")
    VERIFICATION_HMAC_SECRET = os.getenv("VERIFICATION_HMAC_SECRET", "")

    # Hardening: cap every request body (uploads + 2 MB headroom so
    # multipart framing never masks the service's precise 413 message),
    # rate-limit public auth endpoints per minute (single-instance, in-memory;
    # terminate stricter limits at the staging reverse proxy).
    MAX_CONTENT_LENGTH = (int(os.getenv("MAX_UPLOAD_MB", "5")) + 2) * 1024 * 1024
    RATELIMIT_AUTH_PER_MINUTE = int(os.getenv("RATELIMIT_AUTH_PER_MINUTE", "30"))
