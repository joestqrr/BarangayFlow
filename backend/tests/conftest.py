"""Shared pytest fixtures — isolated temp SQLite DB per test module run."""

import pytest

from app import create_app
from extensions import db
from services.rate_limit import reset_limiter


@pytest.fixture()
def app_ctx(tmp_path):
    app = create_app()
    app.config["SQLALCHEMY_DATABASE_URI"] = f"sqlite:///{tmp_path}/test.db"
    app.config["TESTING"] = True
    reset_limiter()
    with app.app_context():
        db.session.close()
        try:
            db.engine.dispose()
        except Exception:
            pass
        db.drop_all()
        db.create_all()
        yield app
        db.session.remove()
        db.drop_all()
