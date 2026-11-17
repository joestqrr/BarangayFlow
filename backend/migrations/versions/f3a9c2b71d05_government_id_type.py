"""Record which government ID the resident presented

The number's shape depends on the issuer, so the registration form now asks
for the kind first and validates against that kind's pattern. Rows that
already hold a number were captured with the old generic ``xx-xxxxxxxxx-x``
rule, which is the PhilHealth 2-9-1 shape, so they are labelled accordingly.

Revision ID: f3a9c2b71d05
Revises: e5a1c7d20f93
Create Date: 2026-11-18 10:00:00.000000

"""
from alembic import op
import sqlalchemy as sa


revision = "f3a9c2b71d05"
down_revision = "e5a1c7d20f93"
branch_labels = None
depends_on = None


def upgrade():
    with op.batch_alter_table("resident_profiles", schema=None) as batch_op:
        batch_op.add_column(
            sa.Column("government_id_type", sa.String(length=32), nullable=True)
        )
    # Only an existing number needs a type; the old pattern was PhilHealth's.
    op.execute(
        "UPDATE resident_profiles SET government_id_type = 'philhealth' "
        "WHERE government_id_encrypted IS NOT NULL "
        "AND government_id_type IS NULL"
    )


def downgrade():
    with op.batch_alter_table("resident_profiles", schema=None) as batch_op:
        batch_op.drop_column("government_id_type")
