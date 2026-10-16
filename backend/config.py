"""BarangayFlow backend configuration.

Reads all secrets from environment variables.
Never hardcode passwords or keys here. See /.env.example
"""

import os


class Config:
    # Flask
    FLASK_ENV = os.getenv("FLASK_ENV", "development")
    SECRET_KEY = os.getenv("SECRET_KEY", "dev-only-change-me")

    # Database — PostgreSQL is authoritative (Master Context section 9).
    # Example: postgresql://user:password@localhost:5432/barangayflow
    DATABASE_URL = os.getenv("DATABASE_URL", "postgresql://postgres:postgres@localhost:5432/barangayflow")

    # Auth (used starting Phase 4)
    JWT_SECRET_KEY = os.getenv("JWT_SECRET_KEY", "dev-only-change-me")
    JWT_EXPIRES_HOURS = int(os.getenv("JWT_EXPIRES_HOURS", "12"))

    # CORS — Flutter app origin(s), comma-separated
    CORS_ORIGINS = os.getenv("CORS_ORIGINS", "*")
