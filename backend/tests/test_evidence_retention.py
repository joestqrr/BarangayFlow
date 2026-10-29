"""Retention: the only code that deletes evidence.

The tools script is tested here rather than in `test_verification.py` because it
is an operator command, not a request path — and because deleting files is the
one action worth pinning down with its own tests.

What these prove:

- the default is a dry run;
- only evidence past the *policy's* retention window is touched;
- the row, the decision and its reason survive; only the paths are cleared;
- one audit row per barangay per run, and none when there was nothing to do.
"""

import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

from config import Config  # noqa: E402
from models import (  # noqa: E402
    AuditLog,
    Barangay,
    IdentityVerification,
    ResidentProfile,
    Role,
    User,
)
from services import evidence  # noqa: E402
from services.auth import hash_password  # noqa: E402
from tools.purge_verification_evidence import purge_for_barangay  # noqa: E402

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 16


@pytest.fixture(autouse=True)
def _private_storage(tmp_path, monkeypatch):
    monkeypatch.setattr(
        Config, "VERIFICATION_UPLOAD_DIR", str(tmp_path / "private"), raising=False
    )
    monkeypatch.setattr(Config, "VERIFICATION_HMAC_SECRET", "test-secret", raising=False)


def make_barangay(db, retention_days=30):
    barangay = Barangay(
        name="Barangay Retention",
        slug="retention",
        city_municipality="Cabadbaran City",
        province="Agusan del Norte",
        reference_prefix="RET",
        is_active=True,
        verification_policy={
            "mode": "all",
            "retention_days": retention_days,
            "policy_version": 1,
        },
    )
    db.add(barangay)
    role = db.query(Role).filter_by(name="resident").first()
    if role is None:
        role = Role(name="resident", description="resident")
        db.add(role)
        db.flush()
    user = User(
        email="retention.resident@example.com",
        password_hash=hash_password("SI_SECRET_PASSWORD_RET1"),
        role_id=role.id,
        barangay_id=barangay.id,
        verification_status="verified",
    )
    db.add(user)
    db.flush()
    db.add(ResidentProfile(user_id=user.id, full_name="Retention Resident", address="Purok 1"))
    db.commit()
    return barangay, user


def make_evidence_row(db, barangay, user, *, age_days, status="verified"):
    """One submission with two files on disk, dated `age_days` ago."""
    stamp = datetime.now(timezone.utc) - timedelta(days=age_days)
    # Write the same layout `save_evidence` produces (relative path under the
    # private root); the tool must not care how the file got there.
    relatives = []
    for slot in ("id_front", "proof_of_residency"):
        folder = Path(evidence.private_root()) / str(barangay.id) / "retention-check"
        folder.mkdir(parents=True, exist_ok=True)
        name = f"{slot}.png"
        (folder / name).write_bytes(PNG)
        relatives.append(f"{barangay.id}/retention-check/{name}")
    row = IdentityVerification(
        user_id=user.id,
        barangay_id=barangay.id,
        policy_version=1,
        status=status,
        id_type="PhilID",
        id_front_path=relatives[0],
        proof_of_residency_path=relatives[1],
        id_number_hmac="0" * 64,
        id_number_last4="1234",
        submitted_at=stamp,
        reviewed_at=stamp if status != "pending_review" else None,
        decision_reason="Matched the PhilID.",
    )
    db.add(row)
    db.commit()
    return row


def _files_exist(row):
    return all(
        evidence.absolute_path(path) and Path(evidence.absolute_path(path)).is_file()
        for path in (row.id_front_path, row.proof_of_residency_path)
    )


def test_dry_run_deletes_nothing(db):
    barangay, user = make_barangay(db, retention_days=30)
    row = make_evidence_row(db, barangay, user, age_days=60)

    summary = purge_for_barangay(db, barangay, apply=False)

    assert summary["rows"] == 1
    assert summary["files"] == 2
    assert _files_exist(row)
    db.refresh(row)
    assert row.id_front_path is not None
    assert db.query(AuditLog).filter_by(action="verification.evidence_purged").count() == 0


def test_apply_deletes_files_and_keeps_the_decision(db):
    barangay, user = make_barangay(db, retention_days=30)
    row = make_evidence_row(db, barangay, user, age_days=60)
    row_id = row.id

    summary = purge_for_barangay(db, barangay, apply=True)
    db.commit()

    assert summary["files"] == 2
    db.expire_all()
    kept = db.get(IdentityVerification, row_id)
    # The row survives with its decision — only the bytes are gone.
    assert kept is not None
    assert kept.status == "verified"
    assert kept.decision_reason == "Matched the PhilID."
    assert kept.id_number_last4 == "1234"
    assert kept.id_front_path is None
    assert kept.proof_of_residency_path is None
    assert not _files_exist(kept)

    audit = db.query(AuditLog).filter_by(action="verification.evidence_purged").one()
    assert "retention 30 days" in audit.details
    assert "2 file(s) deleted" in audit.details
    assert audit.actor_user_id is None


def test_fresh_evidence_is_left_alone(db):
    barangay, user = make_barangay(db, retention_days=30)
    row = make_evidence_row(db, barangay, user, age_days=2)

    summary = purge_for_barangay(db, barangay, apply=True)
    db.commit()

    assert summary["rows"] == 0
    assert _files_exist(row)
    assert db.query(AuditLog).filter_by(action="verification.evidence_purged").count() == 0


def test_retention_comes_from_the_policy(db):
    short, short_user = make_barangay(db, retention_days=7)
    row = make_evidence_row(db, short, short_user, age_days=10)
    assert purge_for_barangay(db, short, apply=False)["rows"] == 1

    long_barangay = Barangay(
        name="Barangay Retention Long",
        slug="retention-long",
        city_municipality="Cabadbaran City",
        province="Agusan del Norte",
        reference_prefix="REL",
        is_active=True,
        verification_policy={"mode": "all", "retention_days": 365, "policy_version": 1},
    )
    db.add(long_barangay)
    db.flush()
    long_user = User(
        email="long.resident@example.com",
        password_hash=hash_password("SI_SECRET_PASSWORD_RET2"),
        role_id=db.query(Role).filter_by(name="resident").one().id,
        barangay_id=long_barangay.id,
    )
    db.add(long_user)
    db.commit()
    make_evidence_row(db, long_barangay, long_user, age_days=10)

    # Same age, different policy: only the strict barangay is due.
    assert purge_for_barangay(db, long_barangay, apply=False)["rows"] == 0
    assert row.id_front_path is not None


def test_a_second_run_is_a_no_op(db):
    barangay, user = make_barangay(db, retention_days=30)
    make_evidence_row(db, barangay, user, age_days=60)

    purge_for_barangay(db, barangay, apply=True)
    db.commit()
    second = purge_for_barangay(db, barangay, apply=True)
    db.commit()

    assert second["rows"] == 0
    assert db.query(AuditLog).filter_by(action="verification.evidence_purged").count() == 1


def test_unreviewed_evidence_ages_from_submission(db):
    """Never reviewed is not a reason to keep files forever."""
    barangay, user = make_barangay(db, retention_days=30)
    make_evidence_row(db, barangay, user, age_days=90, status="pending_review")

    assert purge_for_barangay(db, barangay, apply=False)["rows"] == 1