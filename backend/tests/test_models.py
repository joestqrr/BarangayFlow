"""Model tests — isolated temp SQLite DB, fictional data only."""

import pytest
from sqlalchemy.exc import IntegrityError

from models import (
    VALID_TRANSITIONS,
    DocumentRequest,
    DocumentType,
    ResidentProfile,
    User,
    permissions_for,
)
from services.catalog import build_snapshot
from tests.factories import (
    default_barangay,
    make_document_type,
    make_user,
    second_barangay,
    seed_roles,
)


def _role(db, name="resident"):
    return seed_roles(db)[name]


def test_unique_email_and_reference(db):
    _role(db)
    barangay = default_barangay(db)
    u = User(
        email="phase3a@example.com", password_hash="x", role_id=1,
        barangay_id=barangay.id,
    )
    db.add(u)
    db.flush()
    db.add(ResidentProfile(user_id=u.id, full_name="A", address="Addr"))
    dt = make_document_type(db, "Phase3 Test Clearance", barangay=barangay)
    version = dt.published_version
    db.flush()
    db.add(
        DocumentRequest(
            reference_number="BF-2026-000001",
            barangay_id=barangay.id,
            resident_user_id=u.id,
            document_type_id=dt.id,
            document_type_version_id=version.id,
            terms_snapshot=build_snapshot(version),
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
                barangay_id=barangay.id,
                resident_user_id=u.id,
                document_type_id=dt.id,
                document_type_version_id=version.id,
                terms_snapshot=build_snapshot(version),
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


def test_document_type_name_is_unique_per_barangay(db):
    """Two barangays may both offer "Barangay Clearance" (Phase A rule)."""
    first = default_barangay(db)
    second = second_barangay(db)
    make_document_type(db, "Barangay Clearance", barangay=first)
    make_document_type(db, "Barangay Clearance", barangay=second)
    assert db.query(DocumentType).filter_by(name="Barangay Clearance").count() == 2

    with pytest.raises(IntegrityError):
        db.add(DocumentType(barangay_id=first.id, name="Barangay Clearance"))
        db.commit()
    db.rollback()


def test_permissions_default_to_role_and_allow_overrides(db):
    resident = make_user(db, "perm.resident@example.com", role_name="resident")
    staff = make_user(db, "perm.staff@example.com", role_name="staff")
    admin = make_user(db, "perm.admin@example.com", role_name="admin")
    platform = make_user(db, "perm.platform@example.com", role_name="super_admin")

    assert permissions_for(resident) == set()
    assert permissions_for(staff) == {"requests.review", "requests.decide"}
    assert "catalog.edit" in permissions_for(admin)
    assert {"staff.manage", "settings.edit", "audit.view"} <= permissions_for(admin)
    assert permissions_for(platform) == set()

    # An explicit list is authoritative, including revocation.
    staff.permissions = ["requests.review"]
    db.commit()
    assert permissions_for(staff) == {"requests.review"}
    # Unknown keys are ignored rather than granted.
    staff.permissions = ["requests.review", "platform.everything"]
    db.commit()
    assert permissions_for(staff) == {"requests.review"}


def test_super_admin_may_omit_barangay_but_nobody_else(db):
    platform = make_user(db, "sa@example.com", role_name="super_admin")
    assert platform.barangay_id is None

    # The invariant is enforced by the service layer, not the column.
    from services.tenancy import assert_user_barangay

    with pytest.raises(ValueError):
        assert_user_barangay("resident", None)
    with pytest.raises(ValueError):
        assert_user_barangay("staff", None)
    with pytest.raises(ValueError):
        assert_user_barangay("admin", None)
    with pytest.raises(ValueError):
        assert_user_barangay("super_admin", default_barangay(db).id)
    assert_user_barangay("resident", default_barangay(db).id)
    assert_user_barangay("super_admin", None)
