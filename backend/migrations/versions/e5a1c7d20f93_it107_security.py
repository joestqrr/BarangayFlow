"""IT 107 secure registration, authentication and monitoring

Adds the schema the handout requires:

* structured registration fields on ``users`` / ``resident_profiles``;
* hashed auth questions, OTPs and password history;
* login attempts, IP blocks and server-side sessions;
* an append-only ``activity_log`` and the ``security_flags`` table read by
  the admin dashboard and written by ``scripts/monitor.py``.

The activity log gets a PostgreSQL trigger that refuses UPDATE and DELETE.
SQLite (dev/test only) keeps the application-level rule: no route writes to
the table after INSERT.

Revision ID: e5a1c7d20f93
Revises: d7b4e2c91a38
Create Date: 2026-11-16 10:00:00.000000

"""
from alembic import op
import sqlalchemy as sa


revision = "e5a1c7d20f93"
down_revision = "d7b4e2c91a38"
branch_labels = None
depends_on = None


def _user_columns():
    with op.batch_alter_table("users", schema=None) as batch_op:
        batch_op.add_column(sa.Column("username", sa.String(length=18), nullable=True))
        batch_op.add_column(sa.Column("id_number", sa.String(length=9), nullable=True))
        batch_op.add_column(sa.Column("first_name", sa.String(length=22), nullable=True))
        batch_op.add_column(sa.Column("middle_name", sa.String(length=22), nullable=True))
        batch_op.add_column(sa.Column("family_name", sa.String(length=22), nullable=True))
        batch_op.add_column(sa.Column("name_extension", sa.String(length=10), nullable=True))
        batch_op.add_column(
            sa.Column(
                "email_verified",
                sa.Boolean(),
                nullable=False,
                server_default=sa.false(),
            )
        )
        batch_op.add_column(
            sa.Column(
                "failed_login_count",
                sa.Integer(),
                nullable=False,
                server_default=sa.text("0"),
            )
        )
        batch_op.add_column(
            sa.Column(
                "lockout_tier",
                sa.Integer(),
                nullable=False,
                server_default=sa.text("0"),
            )
        )
        batch_op.add_column(
            sa.Column("locked_until", sa.DateTime(timezone=True), nullable=True)
        )
        batch_op.add_column(
            sa.Column("last_login_at", sa.DateTime(timezone=True), nullable=True)
        )
        batch_op.create_index("ix_users_username", ["username"], unique=True)
        batch_op.create_index("ix_users_id_number", ["id_number"], unique=True)


def _profile_columns():
    with op.batch_alter_table("resident_profiles", schema=None) as batch_op:
        batch_op.add_column(sa.Column("street", sa.String(length=50), nullable=True))
        batch_op.add_column(
            sa.Column("barangay_name", sa.String(length=50), nullable=True)
        )
        batch_op.add_column(
            sa.Column("municipality", sa.String(length=50), nullable=True)
        )
        batch_op.add_column(sa.Column("province", sa.String(length=50), nullable=True))
        batch_op.add_column(sa.Column("country", sa.String(length=50), nullable=True))
        batch_op.add_column(sa.Column("zip_code", sa.String(length=4), nullable=True))
        batch_op.add_column(
            sa.Column("civil_status", sa.String(length=20), nullable=True)
        )
        batch_op.add_column(
            sa.Column("purok_zone", sa.String(length=20), nullable=True)
        )
        batch_op.add_column(
            sa.Column("years_of_residency", sa.Integer(), nullable=True)
        )
        batch_op.add_column(
            sa.Column("household_size", sa.Integer(), nullable=True)
        )
        batch_op.add_column(
            sa.Column("government_id_encrypted", sa.Text(), nullable=True)
        )
        batch_op.add_column(
            sa.Column("government_id_last4", sa.String(length=4), nullable=True)
        )


def _create_tables():
    op.create_table(
        "auth_questions",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("question_key", sa.Integer(), nullable=False),
        sa.Column("question_text", sa.String(length=255), nullable=False),
        sa.Column("answer_hash", sa.String(length=255), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["user_id"], ["users.id"], name="fk_auth_questions_user", ondelete="CASCADE"
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "user_id", "question_key", name="uq_auth_questions_user_key"
        ),
    )
    op.create_index("ix_auth_questions_user_id", "auth_questions", ["user_id"])

    op.create_table(
        "otp_codes",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("purpose", sa.String(length=20), nullable=False),
        sa.Column("code_hash", sa.String(length=255), nullable=False),
        sa.Column("challenge", sa.String(length=64), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("attempts", sa.Integer(), nullable=False, server_default=sa.text("0")),
        sa.Column("used_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["user_id"], ["users.id"], name="fk_otp_codes_user", ondelete="CASCADE"
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("challenge", name="uq_otp_codes_challenge"),
    )
    op.create_index("ix_otp_codes_user_id", "otp_codes", ["user_id"])
    op.create_index("ix_otp_codes_challenge", "otp_codes", ["challenge"], unique=True)
    op.create_index("ix_otp_user_purpose", "otp_codes", ["user_id", "purpose"])

    op.create_table(
        "password_history",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("password_hash", sa.String(length=255), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_password_history_user",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_password_history_user_id", "password_history", ["user_id"])

    op.create_table(
        "login_attempts",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=True),
        sa.Column("username_typed", sa.String(length=255), nullable=True),
        sa.Column("ip_address", sa.String(length=64), nullable=True),
        sa.Column("user_agent", sa.String(length=500), nullable=True),
        sa.Column("success", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("reason", sa.String(length=40), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_login_attempts_user",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_login_attempts_user_id", "login_attempts", ["user_id"])
    op.create_index("ix_login_attempts_username_typed", "login_attempts", ["username_typed"])
    op.create_index(
        "ix_login_attempts_ip_time", "login_attempts", ["ip_address", "created_at"]
    )
    op.create_index(
        "ix_login_attempts_username_time",
        "login_attempts",
        ["username_typed", "created_at"],
    )

    op.create_table(
        "ip_blocks",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("ip_address", sa.String(length=64), nullable=False),
        sa.Column("failures", sa.Integer(), nullable=False, server_default=sa.text("0")),
        sa.Column("blocked_until", sa.DateTime(timezone=True), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint("ip_address", name="uq_ip_blocks_address"),
    )
    op.create_index("ix_ip_blocks_ip_address", "ip_blocks", ["ip_address"], unique=True)

    op.create_table(
        "security_sessions",
        sa.Column("id", sa.String(length=64), nullable=False),
        sa.Column("user_id", sa.Integer(), nullable=False),
        sa.Column("purpose", sa.String(length=20), nullable=False, server_default="session"),
        sa.Column("csrf_token", sa.String(length=64), nullable=False),
        sa.Column("ip_address", sa.String(length=64), nullable=True),
        sa.Column("user_agent", sa.String(length=500), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("last_seen_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_security_sessions_user",
            ondelete="CASCADE",
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_security_sessions_user_id", "security_sessions", ["user_id"])

    op.create_table(
        "activity_log",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("event_type", sa.String(length=40), nullable=False),
        sa.Column("username_typed", sa.String(length=255), nullable=True),
        sa.Column("user_id", sa.Integer(), nullable=True),
        sa.Column("ip_address", sa.String(length=64), nullable=True),
        sa.Column("user_agent", sa.String(length=500), nullable=True),
        sa.Column("details", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["user_id"],
            ["users.id"],
            name="fk_activity_log_user",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_activity_log_event_type", "activity_log", ["event_type"])
    op.create_index("ix_activity_log_username_typed", "activity_log", ["username_typed"])
    op.create_index("ix_activity_log_user_id", "activity_log", ["user_id"])
    op.create_index("ix_activity_log_ip_address", "activity_log", ["ip_address"])
    op.create_index("ix_activity_log_created_at", "activity_log", ["created_at"])
    op.create_index(
        "ix_activity_event_time", "activity_log", ["event_type", "created_at"]
    )

    op.create_table(
        "security_flags",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("pattern", sa.String(length=40), nullable=False),
        sa.Column("severity", sa.String(length=10), nullable=False),
        sa.Column("target", sa.String(length=255), nullable=False),
        sa.Column("details", sa.Text(), nullable=True),
        sa.Column("flag_date", sa.Date(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "pattern", "target", "flag_date", name="uq_security_flags_day"
        ),
    )


def _append_only_trigger():
    if op.get_bind().dialect.name != "postgresql":
        return
    op.execute(
        """
        CREATE OR REPLACE FUNCTION prevent_activity_log_mutation()
        RETURNS trigger AS $$
        BEGIN
            RAISE EXCEPTION 'activity_log is append-only';
        END;
        $$ LANGUAGE plpgsql;
        """
    )
    op.execute(
        """
        CREATE TRIGGER activity_log_append_only
        BEFORE UPDATE OR DELETE ON activity_log
        FOR EACH ROW EXECUTE FUNCTION prevent_activity_log_mutation();
        """
    )


def upgrade():
    _user_columns()
    _profile_columns()
    _create_tables()
    _append_only_trigger()


def downgrade():
    if op.get_bind().dialect.name == "postgresql":
        op.execute("DROP TRIGGER IF EXISTS activity_log_append_only ON activity_log")
        op.execute("DROP FUNCTION IF EXISTS prevent_activity_log_mutation()")

    op.drop_table("security_flags")
    op.drop_index("ix_activity_event_time", table_name="activity_log")
    op.drop_index("ix_activity_log_created_at", table_name="activity_log")
    op.drop_index("ix_activity_log_ip_address", table_name="activity_log")
    op.drop_index("ix_activity_log_user_id", table_name="activity_log")
    op.drop_index("ix_activity_log_username_typed", table_name="activity_log")
    op.drop_index("ix_activity_log_event_type", table_name="activity_log")
    op.drop_table("activity_log")

    op.drop_index("ix_security_sessions_user_id", table_name="security_sessions")
    op.drop_table("security_sessions")

    op.drop_index("ix_ip_blocks_ip_address", table_name="ip_blocks")
    op.drop_table("ip_blocks")

    op.drop_index("ix_login_attempts_username_time", table_name="login_attempts")
    op.drop_index("ix_login_attempts_ip_time", table_name="login_attempts")
    op.drop_index("ix_login_attempts_username_typed", table_name="login_attempts")
    op.drop_index("ix_login_attempts_user_id", table_name="login_attempts")
    op.drop_table("login_attempts")

    op.drop_index("ix_password_history_user_id", table_name="password_history")
    op.drop_table("password_history")

    op.drop_index("ix_otp_user_purpose", table_name="otp_codes")
    op.drop_index("ix_otp_codes_challenge", table_name="otp_codes")
    op.drop_index("ix_otp_codes_user_id", table_name="otp_codes")
    op.drop_table("otp_codes")

    op.drop_index("ix_auth_questions_user_id", table_name="auth_questions")
    op.drop_table("auth_questions")

    with op.batch_alter_table("resident_profiles", schema=None) as batch_op:
        batch_op.drop_column("government_id_last4")
        batch_op.drop_column("government_id_encrypted")
        batch_op.drop_column("household_size")
        batch_op.drop_column("years_of_residency")
        batch_op.drop_column("purok_zone")
        batch_op.drop_column("civil_status")
        batch_op.drop_column("zip_code")
        batch_op.drop_column("country")
        batch_op.drop_column("province")
        batch_op.drop_column("municipality")
        batch_op.drop_column("barangay_name")
        batch_op.drop_column("street")

    with op.batch_alter_table("users", schema=None) as batch_op:
        batch_op.drop_index("ix_users_id_number")
        batch_op.drop_index("ix_users_username")
        batch_op.drop_column("last_login_at")
        batch_op.drop_column("locked_until")
        batch_op.drop_column("lockout_tier")
        batch_op.drop_column("failed_login_count")
        batch_op.drop_column("email_verified")
        batch_op.drop_column("name_extension")
        batch_op.drop_column("family_name")
        batch_op.drop_column("middle_name")
        batch_op.drop_column("first_name")
        batch_op.drop_column("id_number")
        batch_op.drop_column("username")
