"""Phase A migration round-trip against a real PostgreSQL scratch database.

Mirrors backend/tests/test_migration.py (which covers the SQLite dev fallback),
but runs whatever DATABASE_URL points at. Fictional rows only.

Usage — never point this at a database you care about:

    $env:DATABASE_URL = "postgresql://postgres@127.0.0.1:55432/bf_scratch"
    python tools/check_phase_a_postgres.py

It upgrades, downgrades, inserts pre-Phase-A rows, re-upgrades (backfill),
downgrades with data, and re-upgrades again. It drops nothing except the
Phase A schema; use a throwaway database.
"""

import os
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

PRE_PHASE_A = "d91c4f2a7b10"
# Pinned to the Phase A revision on purpose: this script proves the *Phase A*
# migration round-trip. Using "head" made it validate whatever phase landed
# last, so it started failing the moment Phase B added a table it asserts is
# absent.
PHASE_A = "c3f1a7b90d24"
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
        return {c["name"] for c in sa.inspect(eng).get_columns(table)}
    finally:
        eng.dispose()


def tables():
    eng = engine()
    try:
        return set(sa.inspect(eng).get_table_names())
    finally:
        eng.dispose()


def unique_cols(table):
    eng = engine()
    try:
        return [
            tuple(u["column_names"])
            for u in sa.inspect(eng).get_unique_constraints(table)
        ]
    finally:
        eng.dispose()


def check(label, ok, detail=""):
    print(("PASS  " if ok else "FAIL  ") + label + (f"  [{detail}]" if detail else ""))
    if not ok:
        raise SystemExit(1)


print("PostgreSQL:", scalar("select version()").split(",")[0])

# 1. fresh upgrade -----------------------------------------------------------
command.upgrade(cfg(), PHASE_A)
names = tables()
check("barangays table created", "barangays" in names)
for t in ("users", "document_types", "document_requests", "notifications", "audit_logs"):
    check(f"{t}.barangay_id", "barangay_id" in columns(t))
check("users.permissions", "permissions" in columns("users"))
check("no Phase B tables", "document_type_versions" not in names)
check(
    "default tenant seeded",
    scalar("select slug from barangays") == "poblacion-9-cabadbaran",
)
check("default PSGC", scalar("select psgc_code from barangays") == "160203032")
check(
    "super_admin role exists",
    scalar("select count(*) from roles where name = 'super_admin'") == 1,
)
uc = unique_cols("document_types")
check("unique (barangay_id, name)", ("barangay_id", "name") in uc, str(uc))
check("global name unique removed", ("name",) not in uc, str(uc))

# 2. downgrade ---------------------------------------------------------------
command.downgrade(cfg(), "-1")
names = tables()
check("barangays dropped", "barangays" not in names)
for t in ("users", "document_types", "document_requests", "notifications", "audit_logs"):
    check(f"{t}.barangay_id dropped", "barangay_id" not in columns(t))
check("users.permissions dropped", "permissions" not in columns("users"))
uc = unique_cols("document_types")
check("legacy unique(name) restored", ("name",) in uc, str(uc))

# 3. legacy backfill ---------------------------------------------------------
command.upgrade(cfg(), PHASE_A)
command.downgrade(cfg(), PRE_PHASE_A)

now = datetime.now(timezone.utc)
role_ids = {}
for name in ("resident", "staff", "admin"):
    role_ids[name] = exec_sql(
        "INSERT INTO roles (name, description) VALUES (:n, :n) RETURNING id", n=name
    )
resident_id = exec_sql(
    "INSERT INTO users (email, password_hash, role_id, is_active, created_at,"
    " updated_at) VALUES (:e, 'x', :r, :a, :c, :c) RETURNING id",
    e="legacy.resident@example.com",
    r=role_ids["resident"],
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
    "INSERT INTO document_types (name, description, fee_note,"
    " processing_time_note, is_active, created_at, updated_at)"
    " VALUES ('Barangay Clearance', 'd', 'Free', '1 day', :a, :c, :c) RETURNING id",
    a=True,
    c=now,
)
request_id = exec_sql(
    "INSERT INTO document_requests (reference_number, resident_user_id,"
    " document_type_id, purpose, status, created_at, updated_at)"
    " VALUES ('BF-2026-000001', :u, :d, 'Employment', 'Submitted', :c, :c)"
    " RETURNING id",
    u=resident_id,
    d=type_id,
    c=now,
)
exec_sql(
    "INSERT INTO notifications (user_id, request_id, title, body, is_read,"
    " created_at) VALUES (:u, :r, 'T', 'B', :f, :c)",
    u=resident_id,
    r=request_id,
    f=False,
    c=now,
)
exec_sql(
    "INSERT INTO audit_logs (actor_user_id, action, request_id, details,"
    " created_at) VALUES (:u, 'request.submitted', :r, 'ok', :c)",
    u=resident_id,
    r=request_id,
    c=now,
)

command.upgrade(cfg(), PHASE_A)

default_id = scalar(
    "select id from barangays where slug = 'poblacion-9-cabadbaran'"
)
check("backfill tenant exists", default_id is not None)
for t in ("users", "document_types", "document_requests", "notifications", "audit_logs"):
    check(
        f"{t} backfilled",
        scalar(f"select barangay_id from {t}") == default_id,
        str(scalar(f"select barangay_id from {t}")),
    )
check(
    "reference number preserved",
    scalar("select reference_number from document_requests") == "BF-2026-000001",
)
check("profile preserved", scalar("select count(*) from resident_profiles") == 1)
check(
    "barangay_id is NOT NULL",
    "NO" in str(scalar(
        "select is_nullable from information_schema.columns"
        " where table_name='document_requests' and column_name='barangay_id'"
    )),
)

# 4. downgrade with data, then re-upgrade ------------------------------------
command.downgrade(cfg(), "-1")
check(
    "rows survive downgrade",
    scalar("select count(*) from document_requests") == 1,
)
check(
    "reference survives downgrade",
    scalar("select reference_number from document_requests") == "BF-2026-000001",
)
check("barangays dropped again", "barangays" not in tables())
command.upgrade(cfg(), PHASE_A)
check(
    "rows survive re-upgrade",
    scalar("select count(*) from document_requests") == 1,
)

print("\nALL POSTGRES MIGRATION CHECKS PASSED")
