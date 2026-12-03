"""Align identity-check ID types with the registration catalogue

Registration asks which government ID the resident holds from one catalogue
(PhilSys, UMID, PhilHealth, TIN, LTO, passport, senior, PWD, other). The
identity check was still seeded with its shorter placeholder list
(PhilID / Driver's License / Postal ID / Barangay ID), so a resident could not
send the card they had just registered with.

This migration expands only policies that still have exactly the old seeded
list. A policy an admin customised is left untouched.

Revision ID: a1c7e4d92b30
Revises: f3a9c2b71d05
Create Date: 2026-11-18 12:00:00.000000

"""
from alembic import op
import sqlalchemy as sa


revision = "a1c7e4d92b30"
down_revision = "f3a9c2b71d05"
branch_labels = None
depends_on = None


LEGACY = ("PhilID", "Driver's License", "Postal ID", "Barangay ID")
CATALOGUE = (
    "PhilSys / National ID",
    "UMID (SSS / GSIS)",
    "PhilHealth ID",
    "TIN (BIR)",
    "Driver's License (LTO)",
    "Philippine Passport",
    "Senior Citizen ID",
    "PWD ID",
    "Other government ID",
)

barangays = sa.table(
    "barangays",
    sa.column("id", sa.Integer),
    sa.column("verification_policy", sa.JSON),
)


def upgrade():
    conn = op.get_bind()
    rows = conn.execute(
        sa.select(barangays.c.id, barangays.c.verification_policy)
    ).mappings().all()
    for row in rows:
        policy = row["verification_policy"]
        if not isinstance(policy, dict):
            continue
        types = policy.get("accepted_id_types")
        if not isinstance(types, list):
            continue
        if tuple(str(entry) for entry in types) != LEGACY:
            continue
        updated = dict(policy)
        updated["accepted_id_types"] = list(CATALOGUE)
        try:
            updated["policy_version"] = int(policy.get("policy_version") or 1) + 1
        except (TypeError, ValueError):
            updated["policy_version"] = 2
        conn.execute(
            barangays.update()
            .where(barangays.c.id == row["id"])
            .values(verification_policy=updated)
        )


def downgrade():
    # Data migration: the old four-label list omitted real registration types,
    # so putting it back would re-create the bug. Nothing to undo.
    pass
