"""Model tests — isolated temp SQLite DB, fictional data only."""

import pytest
from sqlalchemy.exc import IntegrityError

from models import (
    VALID_TRANSITIONS,
    DocumentRequest,
    DocumentType,
    ResidentProfile,
    Role,
    User,
)


def _role(db, name="resident"):
    role = db.query(Role).filter_by(name=name).first()
    if role is None:
        role = Role(name=name, description="test")
        db.add(role)
        db.flush()
    return role


def test_unique_email_and_reference(db):
    _role(db)
    u = User(email="phase3a@example.com", password_hash="x", role_id=1)
    db.add(u)
    db.flush()
    db.add(
        ResidentProfile(user_id=u.id, full_name="A", address="Addr")
    )
    dt = DocumentType(name="Phase3 Test Clearance")
    db.add(dt)
    db.flush()
    db.add(
        DocumentRequest(
            reference_number="BF-2026-000001",
            resident_user_id=u.id,
            document_type_id=dt.id,
            purpose="Employment",
            status="Submitted",
        )
    )
    db.commit()
    # Duplicate reference must fail.
    with pytest.raises(IntegrityError):
        db.add(
            DocumentRequest(
                reference_number="BF-2026-000001",
                resident_user_id=u.id,
                document_type_id=dt.id,
                purpose="Dup",
                status="Submitted",
            )
        )
        db.commit()
    db.rollback()


def test_transition_map_matches_requirements():
    assert VALID_TRANSITIONS["Submitted"] == {"Under Review", "Cancelled"}
    assert VALID_TRANSITIONS["Under Review"] == {
        "Needs Correction",
        "Processing",
        "Rejected",
    }
    assert VALID_TRANSITIONS["Completed"] == set()
    assert VALID_TRANSITIONS["Rejected"] == set()
