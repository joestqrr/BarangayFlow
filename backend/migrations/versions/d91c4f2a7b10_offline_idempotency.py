"""Offline outbox idempotency key on document_requests

Adds `client_token`, the device-generated key that makes a queued request
safe to replay after a reconnect. The unique pair (resident, token) means a
retry can never create a second request/reference number.

Revision ID: d91c4f2a7b10
Revises: ac7763002e07
Create Date: 2026-10-22 10:00:00.000000

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = 'd91c4f2a7b10'
down_revision = 'ac7763002e07'
branch_labels = None
depends_on = None


def upgrade():
    # batch_alter_table so this also works on the SQLite dev fallback,
    # which cannot ALTER a table to add a constraint in place.
    with op.batch_alter_table('document_requests', schema=None) as batch_op:
        batch_op.add_column(sa.Column('client_token', sa.String(length=64), nullable=True))
        batch_op.create_index(
            batch_op.f('ix_document_requests_client_token'), ['client_token'], unique=False
        )
        batch_op.create_unique_constraint(
            'uq_requests_resident_client_token', ['resident_user_id', 'client_token']
        )


def downgrade():
    with op.batch_alter_table('document_requests', schema=None) as batch_op:
        batch_op.drop_constraint('uq_requests_resident_client_token', type_='unique')
        batch_op.drop_index(batch_op.f('ix_document_requests_client_token'))
        batch_op.drop_column('client_token')
