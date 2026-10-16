"""SQLAlchemy engine/session/Base for the FastAPI backend.

Replaces Flask-SQLAlchemy (extensions.py). Sync sessions are used
deliberately: the ported service layer stays synchronous and the
table schema is unchanged, so existing PostgreSQL data keeps working.
"""

from sqlalchemy import create_engine
from sqlalchemy.orm import DeclarativeBase, sessionmaker

from config import database_uri


class Base(DeclarativeBase):
    pass


def _connect_args(url: str) -> dict:
    if url.startswith("sqlite"):
        return {"check_same_thread": False}
    return {}


def get_engine():
    url = database_uri()
    kwargs: dict = {"pool_pre_ping": True, "connect_args": _connect_args(url)}
    return create_engine(url, **kwargs)


engine = get_engine()
SessionLocal = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


def get_db():
    """FastAPI dependency yielding a request-scoped Session."""
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def init_db() -> None:
    """Create all tables (dev shortcut; use alembic upgrade for changes)."""
    import models  # noqa: F401 — register tables on Base.metadata

    Base.metadata.create_all(bind=engine)
