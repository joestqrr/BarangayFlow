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

    # Anti-spam for resident document requests (services/request_limits.py).
    # A barangay with a small counter may lower these; a large one may raise
    # them. Read at call time, not import time, so a test can adjust them.
    REQUEST_MAX_OPEN_PER_TYPE = int(os.getenv("REQUEST_MAX_OPEN_PER_TYPE", "1"))
    REQUEST_MAX_OPEN_TOTAL = int(os.getenv("REQUEST_MAX_OPEN_TOTAL", "3"))
    REQUEST_MAX_PER_DAY = int(os.getenv("REQUEST_MAX_PER_DAY", "5"))


# ---------------------------------------------------------------------------
# IT 107 — Information Assurance and Security 1
#
# These settings drive the secure registration / authentication / monitoring
# layer. They are read live from the environment so tests and staging can
# change them without a restart (matching database_uri()).
# ---------------------------------------------------------------------------

APP_TIMEZONE = "Asia/Manila"


def env_bool(name: str, default: bool = True) -> bool:
    raw = os.getenv(name)
    if raw is None:
        return default
    return raw.strip().lower() not in ("0", "false", "no", "off", "")


def it107_enforce() -> bool:
    """True when the IT 107 secure flow is mandatory.

    Legacy auth (email + password only, no OTP) is kept for the original
    test suite and for local product work. The demo/staging environment sets
    IT107_ENFORCE=1, and then every registration, login and reset follows the
    handout.
    """
    return env_bool("IT107_ENFORCE", True)


def system_name() -> str:
    return os.getenv("SYSTEM_NAME", "BarangayFlow").strip() or "BarangayFlow"


def field_encryption_key() -> str:
    """Base64 or passphrase for the AES-256 field key.

    Production must set FIELD_ENCRYPTION_KEY to a random 32-byte value
    (base64). The fallback derives a key from SECRET_KEY so a developer can
    run the app, and logs a warning in the crypto service.
    """
    return os.getenv("FIELD_ENCRYPTION_KEY", "").strip()


def smtp_settings() -> dict:
    return {
        "host": os.getenv("SMTP_HOST", "").strip(),
        "port": int(os.getenv("SMTP_PORT", "587") or 587),
        "username": os.getenv("SMTP_USERNAME", "").strip(),
        "password": os.getenv("SMTP_PASSWORD", ""),
        "from_address": os.getenv("SMTP_FROM", "").strip()
        or os.getenv("SMTP_USERNAME", "").strip(),
        "use_tls": env_bool("SMTP_USE_TLS", True),
        "use_ssl": env_bool("SMTP_USE_SSL", False),
        "dev_mode": env_bool("MAIL_DEV_MODE", not bool(os.getenv("SMTP_HOST"))),
    }


def is_production() -> bool:
    """True when this process is a deployed environment, not a laptop."""
    env = (os.getenv("FLASK_ENV") or os.getenv("APP_ENV") or "development").strip().lower()
    return env in ("production", "prod")


def mail_log_copy() -> bool:
    """Keep a plain-text copy of every message in backend/logs/mail.log.

    On outside production, because the log holds live OTPs; set
    ``MAIL_LOG_COPY=0`` there and rely on the SMTP provider's own archive.
    """
    return env_bool("MAIL_LOG_COPY", not is_production())


def mail_fallback_on_failure() -> bool:
    """Let the OTP flow continue when SMTP fails outside production.

    The message is already in ``backend/logs/mail.log`` at that point, so a
    network hiccup should not dead-end a local test. Production still fails
    closed and shows the caller "we could not send the code".
    """
    return env_bool("MAIL_FALLBACK_ON_FAILURE", not is_production())


def recaptcha_settings() -> dict:
    return {
        "enabled": env_bool("RECAPTCHA_ENABLED", True),
        "site_key": os.getenv("RECAPTCHA_SITE_KEY", "").strip(),
        "secret_key": os.getenv("RECAPTCHA_SECRET_KEY", "").strip(),
        "verify_url": "https://www.google.com/recaptcha/api/siteverify",
    }


def log_dir() -> str:
    return os.getenv("LOG_DIR", "").strip()


def demo_inbox() -> str:
    """Where security alerts go when a seeded account has no real inbox."""
    return os.getenv("DEMO_ALERT_INBOX", "").strip()
