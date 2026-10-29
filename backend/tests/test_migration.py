"""Phase A migration proof.

Runs the real Alembic environment against a throwaway SQLite database
(PostgreSQL is authoritative in production, but the dev fallback is the
strictest case: it cannot ALTER a constraint in place).

Covers:
- fresh ``upgrade head``
- ``downgrade`` back to the pre-Phase-A revision
- ``upgrade head`` over populated pre-Phase-A rows (backfill)
- ``downgrade -1`` then ``upgrade head`` again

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


def test_migration_round_trip_on_fresh_database(scratch):
    cfg = _config()
    command.upgrade(cfg, "head")

    tables = _table_names(scratch)
    assert "barangays" in tables
    for table in ("users", "document_types", "document_requests",
                  "notifications", "audit_logs"):
        assert "barangay_id" in _columns(scratch, table)
    assert "permissions" in _columns(scratch, "users")
    assert "document_type_versions" not in tables  # Phase B, not Phase A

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


def test_downgrade_removes_phase_a_schema(scratch):
    cfg = _config()
    command.upgrade(cfg, "head")
    command.downgrade(cfg, "-1")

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


def test_legacy_rows_are_backfilled(scratch):
    """Existing single-barangay rows must survive and gain the tenant key."""
    cfg = _config()
    command.upgrade(cfg, "head")
    command.downgrade(cfg, PRE_PHASE_A)

    now = datetime.now(timezone.utc).isoformat(sep=" ")
    _exec(scratch, "INSERT INTO roles (name, description) VALUES ('resident', 'r')")
    _exec(scratch, "INSERT INTO roles (name, description) VALUES ('staff', 's')")
    _exec(scratch, "INSERT INTO roles (name, description) VALUES ('admin', 'a')")
    _exec(
        scratch,
        "INSERT INTO users (email, password_hash, role_id, is_active, created_at,"
        " updated_at) VALUES (:e, 'x', 1, 1, :n, :n)",
        e="legacy.resident@example.com",
        n=now,
    )
    _exec(
        scratch,
        "INSERT INTO resident_profiles (user_id, full_name, address, created_at,"
        " updated_at) VALUES (1, 'Legacy Resident', 'Old St.', :n, :n)",
        n=now,
    )
    _exec(
        scratch,
        "INSERT INTO document_types (name, description, fee_note,"
        " processing_time_note, is_active, created_at, updated_at)"
        " VALUES ('Barangay Clearance', 'd', 'Free', '1 day', 1, :n, :n)",
        n=now,
    )
    _exec(
        scratch,
        "INSERT INTO document_requests (reference_number, resident_user_id,"
        " document_type_id, purpose, status, created_at, updated_at)"
        " VALUES ('BF-2026-000001', 1, 1, 'Employment', 'Submitted', :n, :n)",
        n=now,
    )
    _exec(
        scratch,
        "INSERT INTO notifications (user_id, request_id, title, body, is_read,"
        " created_at) VALUES (1, 1, 'T', 'B', 0, :n)",
        n=now,
    )
    _exec(
        scratch,
        "INSERT INTO audit_logs (actor_user_id, action, request_id, details,"
        " created_at) VALUES (1, 'request.submitted', 1, 'ok', :n)",
        n=now,
    )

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

    # Back to the pre-Phase-A shape without losing the rows.
    command.downgrade(cfg, "-1")
    assert _scalar(scratch, "SELECT COUNT(*) FROM document_requests") == 1
    assert (
        _scalar(scratch, "SELECT reference_number FROM document_requests")
        == "BF-2026-000001"
    )
    assert "barangays" not in _table_names(scratch)

    command.upgrade(cfg, "head")
    assert _scalar(scratch, "SELECT COUNT(*) FROM document_requests") == 1
