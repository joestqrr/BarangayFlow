"""Phase D: identity verification (policy, states, private evidence)

Phase D adds the capability in plan sections 5.2, 5.6 and 8. Nothing here is
enabled by itself: a barangay's ``verification_policy`` (JSON, Phase A) decides
whether evidence is required, and ``mode`` defaults to ``none`` for every
tenant until an admin publishes a policy.

What this migration does:

1. ``users`` gains the fast gate (``verification_status``), plus the consent
   record (``consent_version``, ``consent_at``) that the signup screen needs.
2. ``resident_profiles`` gains ``birthdate`` and ``purok`` (plan section 5.2).
3. ``document_requests`` gains ``verification_policy_version`` so a later
   policy change can never rewrite what a submission was judged against.
4. ``identity_verifications`` is created for the auditable evidence record,
   with the queue index ``(barangay_id, status)``.

**No evidence backfill, deliberately.** Existing accounts get the column
default ``not_required``. Reconciling those accounts against a *new* policy is
a runtime action (plan section 8.7), not something a migration may guess: the
migration cannot know which policy a barangay had in force when each row was
created.

Evidence bytes never live in the database. Path columns point into private
storage, and ``id_number_hmac`` / ``id_number_last4`` exist so the plaintext ID
number is never stored.

Revision ID: d7b4e2c91a38
Revises: b4e7c1a90f26
Create Date: 2026-11-20 09:00:00.000000

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = 'd7b4e2c91a38'
down_revision = 'b4e7c1a90f26'
branch_labels = None
depends_on = None


VERIFICATION_STATUS_DEFAULT = "not_required"
USERS_STATUS_INDEX = "ix_users_verification_status"
VERIFICATIONS_USER_INDEX = "ix_identity_verifications_user_id"
VERIFICATIONS_BARANGAY_INDEX = "ix_identity_verifications_barangay_id"
VERIFICATIONS_STATUS_INDEX = "ix_identity_verifications_status"
VERIFICATIONS_HMAC_INDEX = "ix_identity_verifications_id_number_hmac"
VERIFICATIONS_QUEUE_INDEX = "ix_verifications_barangay_status"


def _add_user_columns():
    with op.batch_alter_table("users", schema=None) as batch_op:
        batch_op.add_column(
            sa.Column(
                "verification_status",
                sa.String(length=30),
                nullable=False,
                server_default=VERIFICATION_STATUS_DEFAULT,
            )
        )
        batch_op.add_column(
            sa.Column("consent_version", sa.String(length=20), nullable=True)
        )
        batch_op.add_column(
            sa.Column("consent_at", sa.DateTime(timezone=True), nullable=True)
        )
        batch_op.create_index(USERS_STATUS_INDEX, ["verification_status"], unique=False)


def _add_profile_columns():
    with op.batch_alter_table("resident_profiles", schema=None) as batch_op:
        batch_op.add_column(sa.Column("birthdate", sa.Date(), nullable=True))
        batch_op.add_column(sa.Column("purok", sa.String(length=120), nullable=True))


def _add_request_column():
    with op.batch_alter_table("document_requests", schema=None) as batch_op:
        batch_op.add_column(
            sa.Column("verification_policy_version", sa.Integer(), nullable=True)
        )


def _create_verifications_table():
    op.create_table(
        "identity_verifications",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("barangay_id", sa.Integer(), nullable=False),
        sa.Column("policy_version", sa.Integer(), nullable=True),
        sa.Column("status", sa.String(length=30), nullable=False),
        sa.Column("id_type", sa.String(length=80), nullable=True),
        sa.Column("id_front_path", sa.String(length=500), nullable=True),
        sa.Column("id_back_path", sa.String(length=500), nullable=True),
        sa.Column("selfie_path", sa.String(length=500), nullable=True),
        sa.Column("proof_of_residency_path", sa.String(length=500), nullable=True),
        sa.Column("id_number_hmac", sa.String(length=128), nullable=True),
        sa.Column("id_number_last4", sa.String(length=4), nullable=True),
        sa.Column("extracted_fields", sa.JSON(), nullable=True),
        sa.Column("match_score", sa.Integer(), nullable=True),
        sa.Column("match_details", sa.JSON(), nullable=True),
        sa.Column("reviewer_user_id", sa.Integer(), nullable=True),
        sa.Column("reviewed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("decision_reason", sa.Text(), nullable=True),
        sa.Column("submitted_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_identity_verifications_user",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["barangay_id"],
            ["barangays.id"],
            name="fk_identity_verifications_barangay",
            ondelete="RESTRICT",
        ),
        sa.ForeignKeyConstraint(
            ["reviewer_user_id"],
            ["users.id"],
            name="fk_identity_verifications_reviewer",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index(VERIFICATIONS_USER_INDEX, "identity_verifications", ["user_id"])
    op.create_index(
        VERIFICATIONS_BARANGAY_INDEX, "identity_verifications", ["barangay_id"]
    )
    op.create_index(VERIFICATIONS_STATUS_INDEX, "identity_verifications", ["status"])
    op.create_index(
        VERIFICATIONS_HMAC_INDEX, "identity_verifications", ["id_number_hmac"]
    )
    op.create_index(
        VERIFICATIONS_QUEUE_INDEX,
        "identity_verifications",
        ["barangay_id", "status"],
    )


def _verify_no_guessed_state(conn):
    """Every pre-existing account must be ``not_required``.

    A migration must not decide that someone is unverified: that is the
    barangay's policy (runtime) and the resident's action (submission). This
    check turns a silent, wrong default into a loud failure.
    """
    users = sa.table("users", sa.column("verification_status", sa.String))
    total = conn.execute(sa.select(sa.func.count()).select_from(users)).scalar() or 0
    marked = (
        conn.execute(
            sa.select(sa.func.count())
            .select_from(users)
            .where(
                sa.or_(
                    users.c.verification_status.is_(None),
                    users.c.verification_status != VERIFICATION_STATUS_DEFAULT,
                )
            )
        ).scalar()
        or 0
    )
    if marked:
        raise RuntimeError(
            f"Phase D backfill left {marked} of {total} accounts without the "
            f"{VERIFICATION_STATUS_DEFAULT!r} default; refusing to continue."
        )


def upgrade():
    conn = op.get_bind()

    _add_user_columns()
    _add_profile_columns()
    _add_request_column()
    _create_verifications_table()

    _verify_no_guessed_state(conn)


def downgrade():
    # 1. Evidence table first: it references users and barangays.
    op.drop_index(VERIFICATIONS_QUEUE_INDEX, table_name="identity_verifications")
    op.drop_index(VERIFICATIONS_HMAC_INDEX, table_name="identity_verifications")
    op.drop_index(VERIFICATIONS_STATUS_INDEX, table_name="identity_verifications")
    op.drop_index(VERIFICATIONS_BARANGAY_INDEX, table_name="identity_verifications")
    op.drop_index(VERIFICATIONS_USER_INDEX, table_name="identity_verifications")
    op.drop_table("identity_verifications")

    # 2. Request-side addition (historical stamp only, no data loss beyond it).
    with op.batch_alter_table("document_requests", schema=None) as batch_op:
        batch_op.drop_column("verification_policy_version")

    # 3. Profile additions.
    with op.batch_alter_table("resident_profiles", schema=None) as batch_op:
        batch_op.drop_column("purok")
        batch_op.drop_column("birthdate")

    # 4. User additions. PostgreSQL drops the index with its column; SQLite
    #    needs the explicit drop before the batch rebuild.
    with op.batch_alter_table("users", schema=None) as batch_op:
        batch_op.drop_index(USERS_STATUS_INDEX)
        batch_op.drop_column("consent_at")
        batch_op.drop_column("consent_version")
        batch_op.drop_column("verification_status")