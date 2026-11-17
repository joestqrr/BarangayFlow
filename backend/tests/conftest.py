"""Shared pytest fixtures — isolated temp SQLite DB per test, FastAPI TestClient.

Phase E adds an explicit PostgreSQL mode for the staging rehearsal. Set
``TEST_DATABASE_URL`` (not ``DATABASE_URL``) to opt in; the suite then runs in
one throwaway schema, truncating between tests. The separate name is
deliberate: ``DATABASE_URL`` may point at a development or production database,
and a test run must never be able to wipe it by accident. Everything below the
fixture is unchanged, and an unset variable keeps the SQLite path exactly as it
was.
"""

import os

# The original product test suite exercises the legacy email+password flow.
# The IT 107 suite opts back in with monkeypatch.setenv("IT107_ENFORCE", "1").
os.environ.setdefault("IT107_ENFORCE", "0")
os.environ.setdefault("RECAPTCHA_ENABLED", "0")
os.environ.setdefault("MAIL_DEV_MODE", "1")
# seed.py loads backend/.env, which on a demo machine holds real inboxes.
# Pin the fictional seed identities first so the suite never depends on what
# the developer configured for the demonstration.
os.environ.setdefault("DEMO_ADMIN_EMAIL", "p9.admin@example.com")
os.environ.setdefault("DEMO_RESIDENT1_EMAIL", "maria.santos@example.com")
os.environ.setdefault("DEMO_RESIDENT2_EMAIL", "launion.resident@example.com")
os.environ.setdefault("DEMO_ALERT_INBOX", "")
# The anti-spam caps in services/request_limits.py have their own test file.
# The rest of the suite builds bulk fixtures (twelve requests for pagination,
# repeated submissions for report totals) that a real resident could not
# create, so the caps are lifted here and restored by test_request_limits.py.
os.environ.setdefault("REQUEST_MAX_OPEN_PER_TYPE", "100")
os.environ.setdefault("REQUEST_MAX_OPEN_TOTAL", "100")
os.environ.setdefault("REQUEST_MAX_PER_DAY", "100")
# Deterministic test-only encryption key (32 zero bytes, base64).
os.environ.setdefault(
    "FIELD_ENCRYPTION_KEY", "MDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDA="
)

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, text
from sqlalchemy.orm import sessionmaker

#: Opt-in PostgreSQL mode for the Phase E staging rehearsal.
TEST_DATABASE_URL = os.getenv("TEST_DATABASE_URL", "").strip()
#: One schema per run; created before the first test, dropped after the last.
PG_TEST_SCHEMA = "bf_pytest"

from app import create_app
from database import Base, get_db
from services.rate_limit import reset_limiter


@pytest.fixture(scope="session")
def _pg_engine():
    """The PostgreSQL engine for the rehearsal run, or ``None`` on SQLite."""
    if not TEST_DATABASE_URL.startswith("postgresql"):
        yield None
        return
    engine = create_engine(
        TEST_DATABASE_URL,
        pool_pre_ping=True,
        connect_args={"options": f"-csearch_path={PG_TEST_SCHEMA}"},
    )
    with engine.begin() as conn:
        conn.execute(text(f'DROP SCHEMA IF EXISTS "{PG_TEST_SCHEMA}" CASCADE'))
        conn.execute(text(f'CREATE SCHEMA "{PG_TEST_SCHEMA}"'))
    Base.metadata.create_all(bind=engine)
    try:
        yield engine
    finally:
        with engine.begin() as conn:
            conn.execute(text(f'DROP SCHEMA IF EXISTS "{PG_TEST_SCHEMA}" CASCADE'))
        engine.dispose()


def _truncate(engine) -> None:
    """Empty every table, resetting sequences so ids stay predictable."""
    names = ", ".join(f'"{table.name}"' for table in Base.metadata.sorted_tables)
    with engine.begin() as conn:
        conn.execute(text(f"TRUNCATE TABLE {names} RESTART IDENTITY CASCADE"))


@pytest.fixture()
def _test_session(tmp_path, _pg_engine):
    if _pg_engine is not None:
        _truncate(_pg_engine)
        TestingSession = sessionmaker(
            bind=_pg_engine, autoflush=False, expire_on_commit=False
        )
        session = TestingSession()
        yield session
        session.close()
        return

    url = f"sqlite:///{tmp_path}/test.db"
    engine = create_engine(
        url, connect_args={"check_same_thread": False}, pool_pre_ping=True
    )
    TestingSession = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)
    Base.metadata.create_all(bind=engine)
    session = TestingSession()
    yield session
    session.close()
    Base.metadata.drop_all(bind=engine)
    engine.dispose()


@pytest.fixture()
def db(_test_session):
    return _test_session


@pytest.fixture()
def client(_test_session):
    import database
    from sqlalchemy.orm import sessionmaker as _sessionmaker

    # The CSRF middleware opens its own session. Point it at the same test
    # database as the request dependency so an authenticated mutation is
    # checked against the session row the test just created.
    previous_factory = database.SessionLocal
    database.SessionLocal = _sessionmaker(
        bind=_test_session.get_bind(), autoflush=False, expire_on_commit=False
    )

    app = create_app()

    def _override():
        yield _test_session

    app.dependency_overrides[get_db] = _override
    reset_limiter()
    with TestClient(app) as test_client:
        yield test_client
    reset_limiter()
    database.SessionLocal = previous_factory


@pytest.fixture(autouse=True)
def _reset_rate_limiter():
    reset_limiter()
    yield
    reset_limiter()
