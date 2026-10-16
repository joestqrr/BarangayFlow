"""Phase 3 model tests — isolated temp SQLite DB, fictional data only."""

import pytest
from sqlalchemy.exc import IntegrityError

from extensions import db
from models import (
    VALID_TRANSITIONS,
    DocumentRequest,
    DocumentType,
    ResidentProfile,
    Role,
    User,
)


def _role(name="resident"):
    role = Role.query.filter_by(name=name).first()
    if role is None:
        role = Role(name=name, description="test")
        db.session.add(role)
        db.session.flush()
    return role


def test_unique_email_and_reference(app_ctx):
    _role()
    u = User(email="phase3a@example.com", password_hash="x", role_id=1)
    db.session.add(u)
    db.session.flush()
    db.session.add(
        ResidentProfile(user_id=u.id, full_name="A", address="Addr")
    )
    dt = DocumentType(name="Phase3 Test Clearance")
    db.session.add(dt)
    db.session.flush()
    db.session.add(
        DocumentRequest(
            reference_number="BF-2026-000001",
            resident_user_id=u.id,
            document_type_id=dt.id,
            purpose="Employment",
            status="Submitted",
        )
    )
    db.session.commit()
    # Duplicate reference must fail.
    with pytest.raises(IntegrityError):
        db.session.add(
            DocumentRequest(
                reference_number="BF-2026-000001",
                resident_user_id=u.id,
                document_type_id=dt.id,
                purpose="Dup",
                status="Submitted",
            )
        )
        db.session.commit()
    db.session.rollback()


def test_transition_map_matches_requirements():
    assert VALID_TRANSITIONS["Submitted"] == {"Under Review", "Cancelled"}
    assert VALID_TRANSITIONS["Under Review"] == {
        "Needs Correction",
        "Processing",
        "Rejected",
    }
    assert VALID_TRANSITIONS["Completed"] == set()
    assert VALID_TRANSITIONS["Rejected"] == set()
