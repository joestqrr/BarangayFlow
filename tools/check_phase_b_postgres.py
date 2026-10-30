"""Phase B migration round-trip against a real PostgreSQL scratch database.

Mirrors ``backend/tests/test_migration.py`` (which covers the SQLite dev
fallback) but runs whatever ``DATABASE_URL`` points at. Fictional rows only.

Usage — never point this at a database you care about:

    $env:DATABASE_URL = "postgresql://postgres@127.0.0.1:55433/bf_scratch_b"
    python tools/check_phase_b_postgres.py

It upgrades to Phase A, inserts legacy rows, upgrades to Phase B (version 1 +
terms snapshots), checks the schema and constraints, downgrades with data,
re-upgrades, and finally exercises the seed twice for idempotency.
"""

import sys
from datetime import datetime, timezone
from pathlib import Path

import sqlalchemy as sa
from alembic import command
from alembic.config import Config

BACKEND = Path(__file__).resolve().parents[1] / "backend"
if str(BACKEND) not in sys.path:
    sys.path.insert(0, str(BACKEND))

from config import database_uri  # noqa: E402

PHASE_A = "c3f1a7b90d24"
# Pinned to the Phase B revision: the checks below assert that Phase D
# columns are absent, so "head" stopped meaning "Phase B" after Phase D.
PHASE_B = "b4e7c1a90f26"
URL = database_uri()
assert URL.startswith("postgresql://"), URL.split("@")[-1]


def cfg() -> Config:
    c = Config(str(BACKEND / "alembic.ini"))
    c.set_main_option("script_location", str(BACKEND / "migrations"))
    return c


def engine():
    return sa.create_engine(URL)


def scalar(sql, **params):
    eng = engine()
    try:
        with eng.connect() as conn:
            return conn.execute(sa.text(sql), params).scalar()
    finally:
        eng.dispose()


def exec_sql(sql, **params):
    eng = engine()
    try:
        with eng.begin() as conn:
            result = conn.execute(sa.text(sql), params)
            return result.scalar() if result.returns_rows else None
    finally:
        eng.dispose()


def columns(table):
    eng = engine()
    try:
        return {c["name"]: c for c in sa.inspect(eng).get_columns(table)}
    finally:
        eng.dispose()


def tables():
    eng = engine()
    try:
        return set(sa.inspect(eng).get_table_names())
    finally:
        eng.dispose()


def indexes(table):
    eng = engine()
    try:
        return {i["name"] for i in sa.inspect(eng).get_indexes(table)}
    finally:
        eng.dispose()


def foreign_keys(table):
    eng = engine()
    try:
        return {
            (fk["constrained_columns"][0], fk["referred_table"])
            for fk in sa.inspect(eng).get_foreign_keys(table)
        }
    finally:
        eng.dispose()


def check(label, ok, detail=""):
    print(("PASS  " if ok else "FAIL  ") + label + (f"  [{detail}]" if detail else ""))
    if not ok:
        raise SystemExit(1)


print("PostgreSQL:", scalar("select version()").split(",")[0])

# 1. fresh upgrade to Phase A, then legacy rows -----------------------------
command.upgrade(cfg(), PHASE_A)
now = datetime.now(timezone.utc)
for name in ("resident", "staff", "admin"):
    exec_sql(
        "INSERT INTO roles (name, description) VALUES (:n, 'test')"
        " ON CONFLICT (name) DO NOTHING",
        n=name,
    )
barangay_id = scalar(
    "select id from barangays where slug = 'poblacion-9-cabadbaran'"
)
check("Phase A tenant present", barangay_id is not None)
resident_id = exec_sql(
    "INSERT INTO users (email, password_hash, role_id, barangay_id, is_active,"
    " created_at, updated_at) VALUES (:e, 'x',"
    "  (select id from roles where name='resident'), :b, :a, :c, :c) RETURNING id",
    e="legacy.resident@example.com",
    b=barangay_id,
    a=True,
    c=now,
)
exec_sql(
    "INSERT INTO resident_profiles (user_id, full_name, address, created_at,"
    " updated_at) VALUES (:u, 'Legacy Resident', 'Old St.', :c, :c)",
    u=resident_id,
    c=now,
)
type_id = exec_sql(
    "INSERT INTO document_types (barangay_id, name, description, fee_note,"
    " processing_time_note, pickup_note, is_active, created_at, updated_at)"
    " VALUES (:b, 'Barangay Clearance', 'Legacy description', 'Free', '1 day',"
    " 'Bring ID', :a, :c, :c) RETURNING id",
    b=barangay_id,
    a=True,
    c=now,
)
request_id = exec_sql(
    "INSERT INTO document_requests (reference_number, barangay_id,"
    " resident_user_id, document_type_id, purpose, status, created_at,"
    " updated_at) VALUES ('POB9-2026-000001', :b, :u, :d, 'Employment',"
    " 'Submitted', :c, :c) RETURNING id",
    b=barangay_id,
    u=resident_id,
    d=type_id,
    c=now,
)
exec_sql(
    "INSERT INTO request_attachments (request_id, file_name, mime_type,"
    " size_bytes, storage_path, created_at)"
    " VALUES (:r, 'legacy.png', 'image/png', 10, 'legacy.png', :c)",
    r=request_id,
    c=now,
)

# 2. upgrade to Phase B ------------------------------------------------------
command.upgrade(cfg(), PHASE_B)
names = tables()
check("document_type_versions created", "document_type_versions" in names)
req_cols = columns("document_requests")
for column in (
    "document_type_version_id",
    "form_data",
    "terms_snapshot",
    "document_type_name_snapshot",
    "requirements_complete",
):
    check(f"document_requests.{column}", column in req_cols)
check(
    "no Phase D column",
    "verification_policy_version" not in req_cols,
)
check(
    "document_type_version_id NOT NULL",
    req_cols["document_type_version_id"]["nullable"] is False,
)
check("terms_snapshot NOT NULL", req_cols["terms_snapshot"]["nullable"] is False)
check(
    "requirements_complete NOT NULL",
    req_cols["requirements_complete"]["nullable"] is False,
)
check(
    "request_attachments.requirement_key",
    "requirement_key" in columns("request_attachments"),
)
type_cols = columns("document_types")
for column in ("description", "fee_note", "processing_time_note", "pickup_note"):
    check(f"document_types.{column} dropped", column not in type_cols)
check("document_types.published_version_id", "published_version_id" in type_cols)
check(
    "request -> version FK",
    ("document_type_version_id", "document_type_versions")
    in foreign_keys("document_requests"),
)
check(
    "version -> type FK",
    ("document_type_id", "document_types")
    in foreign_keys("document_type_versions"),
)
check(
    "requirement_key index",
    "ix_request_attachments_requirement_key"
    in indexes("request_attachments"),
)

# 3. backfill correctness ---------------------------------------------------
check("one version created", scalar("select count(*) from document_type_versions") == 1)
check(
    "version 1 published",
    scalar("select version_number from document_type_versions") == 1
    and scalar("select status from document_type_versions") == "published",
)
check(
    "version copies legacy content",
    scalar("select fee_note from document_type_versions") == "Free"
    and scalar("select processing_time_note from document_type_versions") == "1 day"
    and scalar("select pickup_note from document_type_versions") == "Bring ID",
)
check(
    "published pointer set",
    scalar("select published_version_id from document_types")
    == scalar("select id from document_type_versions"),
)
check(
    "request bound to version",
    scalar("select document_type_version_id from document_requests")
    == scalar("select id from document_type_versions"),
)
check(
    "request snapshot frozen",
    scalar("select terms_snapshot->>'name' from document_requests")
    == "Barangay Clearance"
    and scalar("select terms_snapshot->>'schema_version' from document_requests") == "1"
    and scalar("select terms_snapshot->>'submitted_at' from document_requests") is not None,
)
check(
    "legacy requests complete by default",
    scalar("select requirements_complete from document_requests") is True,
)
check(
    "name snapshot set",
    scalar("select document_type_name_snapshot from document_requests")
    == "Barangay Clearance",
)
check(
    "legacy attachment kept without a slot",
    scalar("select requirement_key from request_attachments") is None,
)
check(
    "snapshot tenant matches",
    scalar(
        "select count(*) from document_requests r"
        " join document_type_versions v on v.id = r.document_type_version_id"
        " join document_types d on d.id = v.document_type_id"
        " where d.barangay_id = r.barangay_id"
    )
    == 1,
)

# 4. downgrade with data, then re-upgrade -----------------------------------
command.downgrade(cfg(), PHASE_A)
check("rows survive downgrade", scalar("select count(*) from document_requests") == 1)
check(
    "reference survives downgrade",
    scalar("select reference_number from document_requests") == "POB9-2026-000001",
)
check(
    "content restored to document_types",
    scalar("select fee_note from document_types") == "Free"
    and scalar("select description from document_types") == "Legacy description"
    and scalar("select pickup_note from document_types") == "Bring ID",
)
check("version table dropped", "document_type_versions" not in tables())
check(
    "requirement_key dropped",
    "requirement_key" not in columns("request_attachments"),
)

command.upgrade(cfg(), PHASE_B)
check("rows survive re-upgrade", scalar("select count(*) from document_requests") == 1)
check(
    "exactly one version after re-upgrade",
    scalar("select count(*) from document_type_versions") == 1,
)

# 5. seed is idempotent on PostgreSQL too -----------------------------------
# The seed exercises every phase, including Phase D's verification columns, so
# this step runs at the current head rather than at the Phase B revision.
command.upgrade(cfg(), "head")

import seed as seed_module  # noqa: E402

from database import SessionLocal  # noqa: E402

session = SessionLocal()
try:
    first = seed_module.seed_all(session)
    second = seed_module.seed_all(session)
finally:
    session.close()
check("seed idempotent", first == second, str(first))
check("seed published 15 versions", first["document_type_versions"] == 16, str(first))
check(
    "two barangays differ",
    scalar(
        "select count(distinct v.schema::text) from document_type_versions v"
        " join document_types d on d.id = v.document_type_id"
        " join barangays b on b.id = d.barangay_id"
        " where b.name in ('Poblacion 9', 'La Union') and d.name = 'Barangay Clearance'"
    )
    >= 2,
)

print("\nALL POSTGRES PHASE B CHECKS PASSED")
