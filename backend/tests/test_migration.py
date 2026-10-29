"""Phase A + Phase B migration proof.

Runs the real Alembic environment against a throwaway SQLite database
(PostgreSQL is authoritative in production, but the dev fallback is the
strictest case: it cannot ALTER a constraint in place).

Covers:
- fresh ``upgrade head``
- downgrade back to the pre-Phase-A revision, then up again
- ``upgrade head`` over populated pre-Phase-A rows (Phase A backfill)
- ``upgrade head`` over populated Phase A rows (Phase B version 1 + snapshots)
- ``downgrade -1`` (Phase B) with data, then re-upgrade

No real data is used.
"""

from datetime import datetime, timezone
from pathlib import Path

import pytest
import sqlalchemy as sa
from alembic import command
from alembic.config import Config

BACKEND = Path(__file__).resolve().parents[1]
PRE_PHASE_A = "d91c4f2a7b10"
PHASE_A = "c3f1a7b90d24"
PHASE_B = "b4e7c1a90f26"


def _config() -> Config:
    cfg = Config(str(BACKEND / "alembic.ini"))
    # Absolute location so the test does not depend on the working directory.
    cfg.set_main_option("script_location", str(BACKEND / "migrations"))
    return cfg


@pytest.fixture()
def scratch(tmp_path, monkeypatch):
    path = tmp_path / "migration.db"
    monkeypatch.setenv("DATABASE_URL", f"sqlite:///{path.as_posix()}")
    yield path


def _engine(path):
    return sa.create_engine(f"sqlite:///{path.as_posix()}")


def _table_names(path):
    engine = _engine(path)
    try:
        return set(sa.inspect(engine).get_table_names())
    finally:
        engine.dispose()


def _columns(path, table):
    engine = _engine(path)
    try:
        return {c["name"] for c in sa.inspect(engine).get_columns(table)}
    finally:
        engine.dispose()


def _scalar(path, sql, **params):
    engine = _engine(path)
    try:
        with engine.connect() as conn:
            return conn.execute(sa.text(sql), params).scalar()
    finally:
        engine.dispose()


def _exec(path, sql, **params):
    engine = _engine(path)
    try:
        with engine.begin() as conn:
            conn.execute(sa.text(sql), params)
    finally:
        engine.dispose()


def _seed_roles(path):
    """Roles come from ``python -m seed``, not from a migration."""
    for name in ("resident", "staff", "admin"):
        _exec(
            path,
            "INSERT OR IGNORE INTO roles (name, description) VALUES (:n, 'test')",
            n=name,
        )


def _phase_a_rows(path):
    """Populate a database sitting at the Phase A revision."""
    now = datetime.now(timezone.utc).isoformat(sep=" ")
    _seed_roles(path)
    # Phase A already created the default pilot barangay; reuse it so the
    # psgc/slug uniqueness rules hold.
    barangay_id = _scalar(path, "SELECT id FROM barangays")
    if barangay_id is None:  # pragma: no cover - defensive
        _exec(
            path,
            "INSERT INTO barangays (name, slug, psgc_code, city_municipality,"
            " province, is_active, accepting_registrations, reference_prefix,"
            " created_at, updated_at)"
            " VALUES ('Poblacion 9', 'poblacion-9-cabadbaran', '160203032',"
            " 'Cabadbaran City', 'Agusan del Norte', 1, 1, 'POB9', :n, :n)",
            n=now,
        )
        barangay_id = _scalar(path, "SELECT id FROM barangays")

    _exec(
        path,
        "INSERT INTO users (email, password_hash, role_id, barangay_id,"
        " is_active, created_at, updated_at)"
        " VALUES ('legacy.resident@example.com', 'x',"
        "  (SELECT id FROM roles WHERE name = 'resident'), :b, 1, :n, :n)",
        b=barangay_id,
        n=now,
    )
    _exec(
        path,
        "INSERT INTO resident_profiles (user_id, full_name, address, created_at,"
        " updated_at) VALUES (1, 'Legacy Resident', 'Old St.', :n, :n)",
        n=now,
    )
    _exec(
        path,
        "INSERT INTO document_types (barangay_id, name, description, fee_note,"
        " processing_time_note, is_active, created_at, updated_at)"
        " VALUES (:b, 'Barangay Clearance', 'Legacy description', 'Free',"
        " '1 day', 1, :n, :n)",
        b=barangay_id,
        n=now,
    )
    _exec(
        path,
        "INSERT INTO document_requests (reference_number, barangay_id,"
        " resident_user_id, document_type_id, purpose, status, created_at,"
        " updated_at) VALUES ('POB9-2026-000001', :b, 1, 1, 'Employment',"
        " 'Submitted', :n, :n)",
        b=barangay_id,
        n=now,
    )
    _exec(
        path,
        "INSERT INTO notifications (barangay_id, user_id, request_id, title,"
        " body, is_read, created_at)"
        " VALUES (:b, 1, 1, 'T', 'B', 0, :n)",
        b=barangay_id,
        n=now,
    )
    _exec(
        path,
        "INSERT INTO audit_logs (barangay_id, actor_user_id, action, request_id,"
        " details, created_at) VALUES (:b, 1, 'request.submitted', 1, 'ok', :n)",
        b=barangay_id,
        n=now,
    )
    return barangay_id


def test_migration_round_trip_on_fresh_database(scratch):
    cfg = _config()
    command.upgrade(cfg, "head")

    tables = _table_names(scratch)
    assert "barangays" in tables
    for table in ("users", "document_types", "document_requests",
                  "notifications", "audit_logs"):
        assert "barangay_id" in _columns(scratch, table)
    assert "permissions" in _columns(scratch, "users")

    # Phase B: versions exist; requests carry a version + snapshot.
    assert "document_type_versions" in tables
    request_columns = _columns(scratch, "document_requests")
    for column in (
        "document_type_version_id",
        "form_data",
        "terms_snapshot",
        "document_type_name_snapshot",
        "requirements_complete",
    ):
        assert column in request_columns, column
    assert "verification_policy_version" not in request_columns  # Phase D
    assert "requirement_key" in _columns(scratch, "request_attachments")
    # Resident-facing content moved off document_types.
    type_columns = _columns(scratch, "document_types")
    for column in ("description", "fee_note", "processing_time_note", "pickup_note"):
        assert column not in type_columns, column
    assert "published_version_id" in type_columns

    # The default tenant exists and is the first pilot barangay.
    assert _scalar(scratch, "SELECT slug FROM barangays") == "poblacion-9-cabadbaran"
    assert _scalar(scratch, "SELECT psgc_code FROM barangays") == "160203032"
    assert _scalar(scratch, "SELECT name FROM barangays") == "Poblacion 9"
    assert (
        _scalar(scratch, "SELECT accepting_registrations FROM barangays") == 1
    )

    # super_admin exists as a role.
    assert (
        _scalar(scratch, "SELECT COUNT(*) FROM roles WHERE name = 'super_admin'") == 1
    )

    # document_types: unique per barangay, no longer globally unique on name.
    engine = _engine(scratch)
    try:
        insp = sa.inspect(engine)
        unique_cols = [
            tuple(u["column_names"])
            for u in insp.get_unique_constraints("document_types")
        ]
    finally:
        engine.dispose()
    assert ("barangay_id", "name") in unique_cols
    assert ("name",) not in unique_cols


def test_downgrade_removes_phase_b_schema(scratch):
    cfg = _config()
    command.upgrade(cfg, "head")
    command.downgrade(cfg, PHASE_A)

    tables = _table_names(scratch)
    assert "document_type_versions" not in tables
    for column in (
        "document_type_version_id",
        "form_data",
        "terms_snapshot",
        "document_type_name_snapshot",
        "requirements_complete",
    ):
        assert column not in _columns(scratch, "document_requests"), column
    assert "requirement_key" not in _columns(scratch, "request_attachments")
    type_columns = _columns(scratch, "document_types")
    for column in ("description", "fee_note", "processing_time_note", "pickup_note"):
        assert column in type_columns, column

    command.upgrade(cfg, "head")
    assert "document_type_versions" in _table_names(scratch)


def test_downgrade_removes_phase_a_schema(scratch):
    cfg = _config()
    command.upgrade(cfg, "head")
    command.downgrade(cfg, PRE_PHASE_A)

    tables = _table_names(scratch)
    assert "barangays" not in tables
    for table in ("users", "document_types", "document_requests",
                  "notifications", "audit_logs"):
        assert "barangay_id" not in _columns(scratch, table), table
    assert "permissions" not in _columns(scratch, "users")

    engine = _engine(scratch)
    try:
        unique_cols = [
            tuple(u["column_names"])
            for u in sa.inspect(engine).get_unique_constraints("document_types")
        ]
    finally:
        engine.dispose()
    assert ("name",) in unique_cols

    # And it upgrades again cleanly.
    command.upgrade(cfg, "head")
    assert "barangays" in _table_names(scratch)


def _pre_phase_a_rows(path):
    """Populate a database sitting before Phase A (no tenants at all)."""
    now = datetime.now(timezone.utc).isoformat(sep=" ")
    _seed_roles(path)
    _exec(
        path,
        "INSERT INTO users (email, password_hash, role_id, is_active, created_at,"
        " updated_at) VALUES ('legacy.resident@example.com', 'x',"
        "  (SELECT id FROM roles WHERE name = 'resident'), 1, :n, :n)",
        n=now,
    )
    _exec(
        path,
        "INSERT INTO resident_profiles (user_id, full_name, address, created_at,"
        " updated_at) VALUES (1, 'Legacy Resident', 'Old St.', :n, :n)",
        n=now,
    )
    _exec(
        path,
        "INSERT INTO document_types (name, description, fee_note,"
        " processing_time_note, is_active, created_at, updated_at)"
        " VALUES ('Barangay Clearance', 'Legacy description', 'Free', '1 day',"
        " 1, :n, :n)",
        n=now,
    )
    _exec(
        path,
        "INSERT INTO document_requests (reference_number, resident_user_id,"
        " document_type_id, purpose, status, created_at, updated_at)"
        " VALUES ('BF-2026-000001', 1, 1, 'Employment', 'Submitted', :n, :n)",
        n=now,
    )
    _exec(
        path,
        "INSERT INTO notifications (user_id, request_id, title, body, is_read,"
        " created_at) VALUES (1, 1, 'T', 'B', 0, :n)",
        n=now,
    )
    _exec(
        path,
        "INSERT INTO audit_logs (actor_user_id, action, request_id, details,"
        " created_at) VALUES (1, 'request.submitted', 1, 'ok', :n)",
        n=now,
    )


def test_legacy_rows_are_backfilled(scratch):
    """Existing single-barangay rows must survive and gain the tenant key."""
    cfg = _config()
    command.upgrade(cfg, "head")
    command.downgrade(cfg, PRE_PHASE_A)

    _pre_phase_a_rows(scratch)

    command.upgrade(cfg, "head")

    default_id = _scalar(scratch, "SELECT id FROM barangays WHERE slug = 'poblacion-9-cabadbaran'")
    assert default_id is not None
    assert _scalar(scratch, "SELECT barangay_id FROM users") == default_id
    assert _scalar(scratch, "SELECT barangay_id FROM document_types") == default_id
    assert _scalar(scratch, "SELECT barangay_id FROM document_requests") == default_id
    assert _scalar(scratch, "SELECT barangay_id FROM notifications") == default_id
    assert _scalar(scratch, "SELECT barangay_id FROM audit_logs") == default_id

    # The existing record kept its reference number and history.
    assert (
        _scalar(scratch, "SELECT reference_number FROM document_requests")
        == "BF-2026-000001"
    )
    assert _scalar(scratch, "SELECT COUNT(*) FROM resident_profiles") == 1

    # Phase B also promoted it to version 1 with a frozen snapshot.
    assert _scalar(scratch, "SELECT version_number FROM document_type_versions") == 1
    assert (
        _scalar(scratch, "SELECT status FROM document_type_versions") == "published"
    )
    assert _scalar(scratch, "SELECT document_type_version_id FROM document_requests") == 1
    assert _scalar(scratch, "SELECT requirements_complete FROM document_requests") == 1
    assert (
        _scalar(scratch, "SELECT document_type_name_snapshot FROM document_requests")
        == "Barangay Clearance"
    )

    # ... and back down again: Phase B first, then Phase A. Rows survive.
    command.downgrade(cfg, PHASE_A)
    assert _scalar(scratch, "SELECT COUNT(*) FROM document_requests") == 1
    command.downgrade(cfg, PRE_PHASE_A)
    assert (
        _scalar(scratch, "SELECT reference_number FROM document_requests")
        == "BF-2026-000001"
    )
    assert "barangays" not in _table_names(scratch)

    command.upgrade(cfg, "head")
    assert _scalar(scratch, "SELECT COUNT(*) FROM document_requests") == 1


def test_phase_b_backfills_versions_and_snapshots(scratch):
    """A populated Phase A database upgrades without losing request history."""
    cfg = _config()
    command.upgrade(cfg, PHASE_A)
    barangay_id = _phase_a_rows(scratch)

    command.upgrade(cfg, "head")

    # One published version 1 per document type, pointing both ways.
    assert _scalar(scratch, "SELECT COUNT(*) FROM document_type_versions") == 1
    assert _scalar(scratch, "SELECT document_type_id FROM document_type_versions") == 1
    assert (
        _scalar(scratch, "SELECT published_version_id FROM document_types") == 1
    )
    assert _scalar(scratch, "SELECT name FROM document_type_versions") == "Barangay Clearance"
    assert _scalar(scratch, "SELECT fee_note FROM document_type_versions") == "Free"
    assert (
        _scalar(scratch, "SELECT processing_time_note FROM document_type_versions")
        == "1 day"
    )

    # Every request is bound to it with a complete snapshot of its own tenant.
    assert _scalar(scratch, "SELECT document_type_version_id FROM document_requests") == 1
    assert _scalar(scratch, "SELECT requirements_complete FROM document_requests") == 1
    snapshot = _scalar(scratch, "SELECT terms_snapshot FROM document_requests")
    assert '"name": "Barangay Clearance"' in snapshot
    assert '"schema_version": 1' in snapshot
    assert '"submitted_at"' in snapshot
    assert _scalar(scratch, "SELECT barangay_id FROM document_requests") == barangay_id

    # Form answers are unknown for legacy rows, so they stay empty.
    assert _scalar(scratch, "SELECT form_data FROM document_requests") in (None, "null")

    # Non-null constraints really landed.
    engine = _engine(scratch)
    try:
        columns = {
            c["name"]: c
            for c in sa.inspect(engine).get_columns("document_requests")
        }
    finally:
        engine.dispose()
    assert columns["document_type_version_id"]["nullable"] is False
    assert columns["terms_snapshot"]["nullable"] is False
    assert columns["requirements_complete"]["nullable"] is False

    # Downgrade with data restores the Phase A content columns verbatim.
    command.downgrade(cfg, PHASE_A)
    assert _scalar(scratch, "SELECT COUNT(*) FROM document_requests") == 1
    assert (
        _scalar(scratch, "SELECT reference_number FROM document_requests")
        == "POB9-2026-000001"
    )
    assert _scalar(scratch, "SELECT fee_note FROM document_types") == "Free"
    assert (
        _scalar(scratch, "SELECT processing_time_note FROM document_types") == "1 day"
    )
    assert _scalar(scratch, "SELECT description FROM document_types") == "Legacy description"

    # Re-upgrade keeps one request and one version (no duplicates).
    command.upgrade(cfg, "head")
    assert _scalar(scratch, "SELECT COUNT(*) FROM document_requests") == 1
    assert _scalar(scratch, "SELECT COUNT(*) FROM document_type_versions") == 1


def test_phase_b_downgrade_restores_content_without_versions(scratch):
    """Downgrade then upgrade must not invent a second version row."""
    cfg = _config()
    command.upgrade(cfg, "head")
    command.downgrade(cfg, PHASE_A)

    # A type created before Phase B has no version row to copy from.
    now = datetime.now(timezone.utc).isoformat(sep=" ")
    _exec(
        scratch,
        "INSERT INTO barangays (name, slug, city_municipality, province,"
        " is_active, accepting_registrations, reference_prefix, created_at,"
        " updated_at)"
        " VALUES ('La Union', 'la-union-cabadbaran', 'Cabadbaran City',"
        " 'Agusan del Norte', 1, 1, 'LAU', :n, :n)",
        n=now,
    )
    _exec(
        scratch,
        "INSERT INTO document_types (barangay_id, name, description, fee_note,"
        " processing_time_note, is_active, created_at, updated_at)"
        " VALUES ((SELECT id FROM barangays WHERE slug = 'la-union-cabadbaran'),"
        " 'Barangay Clearance', 'd', 'Free', '1 day', 1, :n, :n)",
        n=now,
    )

    command.upgrade(cfg, "head")
    assert _scalar(scratch, "SELECT COUNT(*) FROM document_type_versions") == 1
    assert (
        _scalar(
            scratch,
            "SELECT COUNT(*) FROM document_types d JOIN document_type_versions v"
            " ON v.document_type_id = d.id WHERE d.published_version_id = v.id",
        )
        == 1
    )
