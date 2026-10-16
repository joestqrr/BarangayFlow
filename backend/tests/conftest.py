"""Shared pytest fixtures — isolated temp SQLite DB per test, FastAPI TestClient."""

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

from app import create_app
from database import Base, get_db
from services.rate_limit import reset_limiter


@pytest.fixture()
def _test_session(tmp_path):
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
    app = create_app()

    def _override():
        yield _test_session

    app.dependency_overrides[get_db] = _override
    reset_limiter()
    with TestClient(app) as test_client:
        yield test_client
    reset_limiter()


@pytest.fixture(autouse=True)
def _reset_rate_limiter():
    reset_limiter()
    yield
    reset_limiter()
