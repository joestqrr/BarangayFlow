"""Phase A: multi-barangay foundation

Adds the ``barangays`` tenant table, the denormalized ``barangay_id`` tenant
key on every tenant-owned table, ``users.permissions``, and the
per-barangay document type name uniqueness rule.

Existing rows are backfilled into the first Cabadbaran pilot barangay
(Poblacion 9, PSGC 160203032). The mapping is verified before the non-null
constraints are added, and every step is reversible on SQLite (batch mode)
and PostgreSQL (plain ALTERs).

Revision ID: c3f1a7b90d24
Revises: d91c4f2a7b10
Create Date: 2026-10-30 09:00:00.000000

"""
from datetime import datetime, timezone

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = 'c3f1a7b90d24'
down_revision = 'd91c4f2a7b10'
branch_labels = None
depends_on = None


# The default tenant for every pre-Phase-A row. Values match seed.py's first
# pilot barangay so a seeded database does not gain a duplicate.
DEFAULT_NAME = "Poblacion 9"
DEFAULT_SLUG = "poblacion-9-cabadbaran"
DEFAULT_PSGC = "160203032"
DEFAULT_PREFIX = "POB9"
CITY = "Cabadbaran City"
PROVINCE = "Agusan del Norte"
REGION = "Caraga (Region XIII)"

# Tenant-owned tables that receive a barangay_id column.
# (table, index name, foreign key name, keep nullable)
TENANT_TABLES = (
    ("users", "ix_users_barangay_id", "fk_users_barangay_id_barangays", True),
    (
        "document_types",
        "ix_document_types_barangay_id",
        "fk_document_types_barangay_id_barangays",
        False,
    ),
    (
        "document_requests",
        "ix_document_requests_barangay_id",
        "fk_document_requests_barangay_id_barangays",
        False,
    ),
    (
        "notifications",
        "ix_notifications_barangay_id",
        "fk_notifications_barangay_id_barangays",
        False,
    ),
    (
        "audit_logs",
        "ix_audit_logs_barangay_id",
        "fk_audit_logs_barangay_id_barangays",
        True,
    ),
)


def _now():
    return datetime.now(timezone.utc)


def _barangay_table():
    """Lightweight handle for inserts/selects inside the migration."""
    return sa.table(
        "barangays",
        sa.column("id", sa.Integer),
        sa.column("name", sa.String),
        sa.column("slug", sa.String),
        sa.column("psgc_code", sa.String),
        sa.column("city_municipality", sa.String),
        sa.column("province", sa.String),
        sa.column("region", sa.String),
        sa.column("address", sa.Text),
        sa.column("public_contact", sa.String),
        sa.column("logo_url", sa.String),
        sa.column("office_hours", sa.Text),
        sa.column("is_active", sa.Boolean),
        sa.column("accepting_registrations", sa.Boolean),
        sa.column("reference_prefix", sa.String),
        sa.column("verification_policy", sa.JSON),
        sa.column("workflow_config", sa.JSON),
        sa.column("created_at", sa.DateTime),
        sa.column("updated_at", sa.DateTime),
    )


def _document_types_target():
    """Post-Phase-A document_types, used to rebuild the table on SQLite."""
    return sa.Table(
        "document_types",
        sa.MetaData(),
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("barangay_id", sa.Integer(), nullable=False),
        sa.Column("name", sa.String(length=150), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("fee_note", sa.String(length=255), nullable=False),
        sa.Column("processing_time_note", sa.String(length=255), nullable=False),
        sa.Column("pickup_note", sa.Text(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(
            ["barangay_id"],
            ["barangays.id"],
            name="fk_document_types_barangay_id_barangays",
            ondelete="RESTRICT",
        ),
        sa.UniqueConstraint(
            "barangay_id", "name", name="uq_document_types_barangay_name"
        ),
    )


def _document_types_legacy():
    """Pre-Phase-A document_types, used by the downgrade on SQLite."""
    return sa.Table(
        "document_types",
        sa.MetaData(),
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("name", sa.String(length=150), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("fee_note", sa.String(length=255), nullable=False),
        sa.Column("processing_time_note", sa.String(length=255), nullable=False),
        sa.Column("pickup_note", sa.Text(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.UniqueConstraint("name"),
    )


def _is_sqlite(conn) -> bool:
    return conn.dialect.name == "sqlite"


def _scalar(conn, sql, **params):
    return conn.execute(sa.text(sql), params).scalar() or 0


# --------------------------------------------------------------------------
# upgrade
# --------------------------------------------------------------------------

def _create_barangays():
    op.create_table(
        "barangays",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("name", sa.String(length=150), nullable=False),
        sa.Column("slug", sa.String(length=80), nullable=False),
        sa.Column("psgc_code", sa.String(length=12), nullable=True),
        sa.Column("city_municipality", sa.String(length=120), nullable=False),
        sa.Column("province", sa.String(length=120), nullable=False),
        sa.Column("region", sa.String(length=120), nullable=True),
        sa.Column("address", sa.Text(), nullable=True),
        sa.Column("public_contact", sa.String(length=255), nullable=True),
        sa.Column("logo_url", sa.String(length=500), nullable=True),
        sa.Column("office_hours", sa.Text(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("accepting_registrations", sa.Boolean(), nullable=False),
        sa.Column("reference_prefix", sa.String(length=12), nullable=False),
        sa.Column("verification_policy", sa.JSON(), nullable=True),
        sa.Column("workflow_config", sa.JSON(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
        sa.PrimaryKeyConstraint("id"),
    )
    op.create_index("ix_barangays_slug", "barangays", ["slug"], unique=True)
    op.create_index("ix_barangays_psgc_code", "barangays", ["psgc_code"], unique=True)


def _insert_default_barangay(conn) -> int:
    """Create (or find) the tenant every existing row is backfilled into."""
    table = _barangay_table()
    existing = conn.execute(
        sa.select(table.c.id).where(table.c.slug == DEFAULT_SLUG)
    ).scalar()
    if existing is not None:
        return existing
    now = _now()
    conn.execute(
        sa.insert(table).values(
            name=DEFAULT_NAME,
            slug=DEFAULT_SLUG,
            psgc_code=DEFAULT_PSGC,
            city_municipality=CITY,
            province=PROVINCE,
            region=REGION,
            is_active=True,
            accepting_registrations=True,
            reference_prefix=DEFAULT_PREFIX,
            created_at=now,
            updated_at=now,
        )
    )
    return conn.execute(
        sa.select(table.c.id).where(table.c.slug == DEFAULT_SLUG)
    ).scalar()


def _add_tenant_columns():
    for table, index_name, fk_name, _nullable in TENANT_TABLES:
        with op.batch_alter_table(table, schema=None) as batch_op:
            batch_op.add_column(sa.Column("barangay_id", sa.Integer(), nullable=True))
            batch_op.create_index(index_name, ["barangay_id"], unique=False)
            batch_op.create_foreign_key(
                fk_name, "barangays", ["barangay_id"], ["id"], ondelete="RESTRICT"
            )
    with op.batch_alter_table("users", schema=None) as batch_op:
        batch_op.add_column(sa.Column("permissions", sa.JSON(), nullable=True))


def _add_super_admin_role(conn):
    roles = sa.table(
        "roles",
        sa.column("id", sa.Integer),
        sa.column("name", sa.String),
        sa.column("description", sa.String),
    )
    found = conn.execute(
        sa.select(roles.c.id).where(roles.c.name == "super_admin")
    ).scalar()
    if found is None:
        conn.execute(
            sa.insert(roles).values(
                name="super_admin",
                description="Platform administrators (no barangay)",
            )
        )


def _backfill(conn, default_id: int):
    # document_types: every existing service belongs to the single barangay
    # the deployment served before Phase A.
    conn.execute(
        sa.text(
            "UPDATE document_types SET barangay_id = :d WHERE barangay_id IS NULL"
        ),
        {"d": default_id},
    )
    # users: everything pre-existing was a barangay user (no platform role yet).
    conn.execute(
        sa.text("UPDATE users SET barangay_id = :d WHERE barangay_id IS NULL"),
        {"d": default_id},
    )
    # document_requests: inherit the resident's barangay.
    conn.execute(
        sa.text(
            "UPDATE document_requests SET barangay_id = ("
            "  SELECT u.barangay_id FROM users u"
            "  WHERE u.id = document_requests.resident_user_id"
            ") WHERE barangay_id IS NULL"
        )
    )
    # notifications: inherit the recipient's barangay.
    conn.execute(
        sa.text(
            "UPDATE notifications SET barangay_id = ("
            "  SELECT u.barangay_id FROM users u WHERE u.id = notifications.user_id"
            ") WHERE barangay_id IS NULL"
        )
    )
    # audit_logs: prefer the request's tenant, otherwise the actor's.
    conn.execute(
        sa.text(
            "UPDATE audit_logs SET barangay_id = COALESCE("
            "  (SELECT r.barangay_id FROM document_requests r"
            "   WHERE r.id = audit_logs.request_id),"
            "  (SELECT u.barangay_id FROM users u WHERE u.id = audit_logs.actor_user_id),"
            "  :d) WHERE barangay_id IS NULL"
        ),
        {"d": default_id},
    )


def _verify_backfill(conn, default_id: int):
    """Fail the migration rather than add a constraint to bad data."""
    for table in ("users", "document_types", "document_requests", "notifications"):
        missing = _scalar(
            conn, f"SELECT COUNT(*) FROM {table} WHERE barangay_id IS NULL"
        )
        if missing:
            raise RuntimeError(
                f"backfill incomplete: {missing} {table} row(s) have no barangay"
            )
    dangling = _scalar(
        conn,
        "SELECT COUNT(*) FROM users u LEFT JOIN barangays b ON b.id = u.barangay_id"
        " WHERE b.id IS NULL",
    )
    if dangling:
        raise RuntimeError(
            f"backfill invalid: {dangling} user(s) point at a missing barangay"
        )
    wrong_tenant = _scalar(
        conn,
        "SELECT COUNT(*) FROM document_requests r"
        " JOIN users u ON u.id = r.resident_user_id"
        " WHERE COALESCE(r.barangay_id, -1) <> COALESCE(u.barangay_id, -1)",
    )
    if wrong_tenant:
        raise RuntimeError(
            f"backfill invalid: {wrong_tenant} request(s) disagree with their resident"
        )
    wrong_type = _scalar(
        conn,
        "SELECT COUNT(*) FROM document_requests r"
        " JOIN document_types d ON d.id = r.document_type_id"
        " WHERE COALESCE(r.barangay_id, -1) <> COALESCE(d.barangay_id, -1)",
    )
    if wrong_type:
        raise RuntimeError(
            f"backfill invalid: {wrong_type} request(s) use another barangay's type"
        )
    if default_id is None:
        raise RuntimeError("backfill invalid: default barangay was not created")


def _enforce_document_type_tenant(conn):
    """barangay_id NOT NULL + unique (barangay_id, name), portable."""
    if _is_sqlite(conn):
        # SQLite cannot drop or add constraints in place, and the legacy
        # UNIQUE(name) constraint is unnamed, so rebuild from an explicit
        # definition instead of relying on reflection.
        with op.batch_alter_table(
            "document_types", recreate="always", copy_from=_document_types_target()
        ):
            pass
    else:
        op.alter_column(
            "document_types",
            "barangay_id",
            existing_type=sa.Integer(),
            nullable=False,
        )
        inspector = sa.inspect(conn)
        for constraint in inspector.get_unique_constraints("document_types"):
            if list(constraint.get("column_names") or []) == ["name"]:
                op.drop_constraint(
                    constraint.get("name") or "document_types_name_key",
                    "document_types",
                    type_="unique",
                )
        op.create_unique_constraint(
            "uq_document_types_barangay_name",
            "document_types",
            ["barangay_id", "name"],
        )


def upgrade():
    conn = op.get_bind()

    _create_barangays()
    default_id = _insert_default_barangay(conn)
    _add_super_admin_role(conn)
    _add_tenant_columns()
    _backfill(conn, default_id)
    _verify_backfill(conn, default_id)

    # Non-null once the mapping is proven correct.
    for table in ("document_requests", "notifications"):
        with op.batch_alter_table(table, schema=None) as batch_op:
            batch_op.alter_column(
                "barangay_id", existing_type=sa.Integer(), nullable=False
            )
    _enforce_document_type_tenant(conn)

    # The document_types rebuild drops its indexes on SQLite; recreate them.
    # On PostgreSQL the index created with the column still exists, so check
    # rather than assuming (a duplicate CREATE INDEX aborts the migration).
    existing_indexes = {
        index["name"] for index in sa.inspect(conn).get_indexes("document_types")
    }
    if "ix_document_types_barangay_id" not in existing_indexes:
        op.create_index(
            "ix_document_types_barangay_id", "document_types", ["barangay_id"]
        )
    op.create_index(
        "ix_requests_barangay_status",
        "document_requests",
        ["barangay_id", "status"],
    )


# --------------------------------------------------------------------------
# downgrade
# --------------------------------------------------------------------------

def _drop_tenant_column(table, index_name, fk_name):
    """Remove the tenant column with its index and foreign key.

    Batch mode is used on every dialect: SQLite cannot ALTER constraints in
    place, and the explicit drops keep the rebuilt table free of an index or
    foreign key that points at a column which no longer exists.
    """
    with op.batch_alter_table(table, schema=None) as batch_op:
        if table == "users":
            batch_op.drop_column("permissions")
        batch_op.drop_index(index_name)
        batch_op.drop_constraint(fk_name, type_="foreignkey")
        batch_op.drop_column("barangay_id")


def downgrade():
    conn = op.get_bind()

    op.drop_index("ix_requests_barangay_status", table_name="document_requests")

    if _is_sqlite(conn):
        # Unnamed legacy UNIQUE(name) cannot be dropped in place, so rebuild
        # document_types from an explicit legacy definition.
        with op.batch_alter_table(
            "document_types", recreate="always", copy_from=_document_types_legacy()
        ):
            pass
    else:
        for constraint in sa.inspect(conn).get_unique_constraints("document_types"):
            if list(constraint.get("column_names") or []) == ["barangay_id", "name"]:
                op.drop_constraint(
                    constraint.get("name") or "uq_document_types_barangay_name",
                    "document_types",
                    type_="unique",
                )
        op.create_unique_constraint("document_types_name_key", "document_types", ["name"])
        with op.batch_alter_table("document_types", schema=None) as batch_op:
            batch_op.drop_index("ix_document_types_barangay_id")
            batch_op.drop_constraint(
                "fk_document_types_barangay_id_barangays", type_="foreignkey"
            )
            batch_op.drop_column("barangay_id")

    for table, index_name, fk_name, _nullable in TENANT_TABLES:
        if table == "document_types":
            continue
        _drop_tenant_column(table, index_name, fk_name)

    op.drop_index("ix_barangays_psgc_code", table_name="barangays")
    op.drop_index("ix_barangays_slug", table_name="barangays")
    op.drop_table("barangays")
