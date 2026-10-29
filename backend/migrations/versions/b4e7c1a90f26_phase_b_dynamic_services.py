"""Phase B: dynamic document services (versions, schemas, snapshots)

Moves resident-facing content out of ``document_types`` and into immutable
``document_type_versions`` rows, and freezes what each resident saw into
``document_requests.terms_snapshot``.

Backfill discipline (same as Phase A):

1. Create ``document_type_versions`` and ``document_types.published_version_id``.
2. Every existing document type gets **version 1**, ``status='published'``,
   copying its current name/description/fee/processing/pickup notes and an
   empty-but-valid schema; ``published_version_id`` points at it.
3. Every existing request is linked to its type's version 1 and gets a complete
   ``terms_snapshot``; ``requirements_complete`` is ``true`` because legacy
   requests had no requirement slots.
4. The backfill is verified (no request without a version or snapshot, every
   snapshot belonging to the request's own type/barangay) **before** the
   non-null constraints are added and the superseded content columns dropped.

``document_types.published_version_id`` deliberately has **no** database
foreign key: the pair with ``document_type_versions.document_type_id`` is
circular (plan section 5.3 explicitly allows omitting it). The service layer
keeps it consistent and the tests cover it.

Revision ID: b4e7c1a90f26
Revises: c3f1a7b90d24
Create Date: 2026-11-06 09:00:00.000000

"""
from datetime import datetime, timezone

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = 'b4e7c1a90f26'
down_revision = 'c3f1a7b90d24'
branch_labels = None
depends_on = None

REQUEST_FK = "fk_document_requests_document_type_version_id"
REQUEST_VERSION_INDEX = "ix_document_requests_document_type_version_id"
VERSIONS_TYPE_INDEX = "ix_document_type_versions_document_type_id"
PUBLISHED_INDEX = "ix_document_types_published_version_id"
ATTACHMENT_KEY_INDEX = "ix_request_attachments_requirement_key"
REQUIREMENT_KEY_COLUMN = "requirement_key"

# The empty-but-valid schema every legacy type is promoted with.
EMPTY_SCHEMA = {"version": 1, "fields": [], "attachments": []}

CONTENT_COLUMNS = ("description", "fee_note", "processing_time_note", "pickup_note")

REQUEST_COLUMNS = (
    ("document_type_version_id", sa.Integer(), True),
    ("form_data", sa.JSON(), True),
    ("terms_snapshot", sa.JSON(), True),
    ("document_type_name_snapshot", sa.String(length=150), True),
)

DEFAULT_FEE = "To be confirmed"
DEFAULT_PROCESSING = "To be confirmed"


def _now():
    return datetime.now(timezone.utc)


def _is_sqlite(conn) -> bool:
    return conn.dialect.name == "sqlite"


def _scalar(conn, sql, **params):
    return conn.execute(sa.text(sql), params).scalar() or 0


def _versions_table():
    """Lightweight handle for the backfill inserts/selects."""
    return sa.table(
        "document_type_versions",
        sa.column("id", sa.Integer),
        sa.column("document_type_id", sa.Integer),
        sa.column("version_number", sa.Integer),
        sa.column("status", sa.String),
        sa.column("name", sa.String),
        sa.column("description", sa.Text),
        sa.column("fee_note", sa.String),
        sa.column("processing_time_note", sa.String),
        sa.column("eligibility_note", sa.Text),
        sa.column("pickup_note", sa.Text),
        sa.column("instructions", sa.Text),
        sa.column("schema", sa.JSON),
        sa.column("created_by_user_id", sa.Integer),
        sa.column("published_by_user_id", sa.Integer),
        sa.column("created_at", sa.DateTime),
        sa.column("published_at", sa.DateTime),
    )


def _document_types_phase_b():
    """Post-Phase-B document_types (no resident-facing content columns)."""
    return sa.Table(
        "document_types",
        sa.MetaData(),
        sa.Column("id", sa.Integer(), primary_key=True),
        sa.Column("barangay_id", sa.Integer(), nullable=False),
        sa.Column("name", sa.String(length=150), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False),
        sa.Column("published_version_id", sa.Integer(), nullable=True),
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


def _document_types_phase_a():
    """Phase A document_types, restored by the downgrade (SQLite rebuild)."""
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


# --------------------------------------------------------------------------
# upgrade
# --------------------------------------------------------------------------

def _create_versions_table():
    op.create_table(
        "document_type_versions",
        sa.Column("id", sa.Integer(), nullable=False),
        sa.Column("document_type_id", sa.Integer(), nullable=False),
        sa.Column("version_number", sa.Integer(), nullable=False),
        sa.Column("status", sa.String(length=20), nullable=False),
        sa.Column("name", sa.String(length=150), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("fee_note", sa.String(length=255), nullable=True),
        sa.Column("processing_time_note", sa.String(length=255), nullable=True),
        sa.Column("eligibility_note", sa.Text(), nullable=True),
        sa.Column("pickup_note", sa.Text(), nullable=True),
        sa.Column("instructions", sa.Text(), nullable=True),
        sa.Column("schema", sa.JSON(), nullable=False),
        sa.Column("created_by_user_id", sa.Integer(), nullable=True),
        sa.Column("published_by_user_id", sa.Integer(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("published_at", sa.DateTime(timezone=True), nullable=True),
        sa.ForeignKeyConstraint(
            ["document_type_id"],
            ["document_types.id"],
            name="fk_document_type_versions_document_type_id",
            ondelete="CASCADE",
        ),
        sa.ForeignKeyConstraint(
            ["created_by_user_id"],
            ["users.id"],
            name="fk_document_type_versions_created_by_user_id",
            ondelete="SET NULL",
        ),
        sa.ForeignKeyConstraint(
            ["published_by_user_id"],
            ["users.id"],
            name="fk_document_type_versions_published_by_user_id",
            ondelete="SET NULL",
        ),
        sa.PrimaryKeyConstraint("id"),
        sa.UniqueConstraint(
            "document_type_id",
            "version_number",
            name="uq_document_type_versions_number",
        ),
    )
    op.create_index(
        VERSIONS_TYPE_INDEX, "document_type_versions", ["document_type_id"]
    )


def _backfill_versions(conn) -> int:
    """Give every existing document type a published version 1."""
    types = sa.table(
        "document_types",
        sa.column("id", sa.Integer),
        sa.column("name", sa.String),
        sa.column("description", sa.Text),
        sa.column("fee_note", sa.String),
        sa.column("processing_time_note", sa.String),
        sa.column("pickup_note", sa.Text),
        sa.column("created_at", sa.DateTime),
        sa.column("updated_at", sa.DateTime),
    )
    versions = _versions_table()
    rows = conn.execute(
        sa.select(
            types.c.id,
            types.c.name,
            types.c.description,
            types.c.fee_note,
            types.c.processing_time_note,
            types.c.pickup_note,
            types.c.created_at,
        ).order_by(types.c.id)
    ).fetchall()
    now = _now()
    for row in rows:
        created_at = row[6] or now
        conn.execute(
            sa.insert(versions).values(
                document_type_id=row[0],
                version_number=1,
                status="published",
                name=row[1] or "Document type",
                description=row[2],
                fee_note=row[3] or DEFAULT_FEE,
                processing_time_note=row[4] or DEFAULT_PROCESSING,
                eligibility_note=None,
                pickup_note=row[5],
                instructions=None,
                schema=dict(EMPTY_SCHEMA),
                created_by_user_id=None,
                published_by_user_id=None,
                created_at=created_at,
                published_at=created_at,
            )
        )
        # Portable: a bare ``sa.table()`` has no primary-key metadata, so the
        # new id is read back explicitly instead of via inserted_primary_key.
        new_id = _scalar(
            conn,
            "SELECT id FROM document_type_versions WHERE document_type_id = :d"
            " AND version_number = 1",
            d=row[0],
        )
        conn.execute(
            sa.text(
                "UPDATE document_types SET published_version_id = :v WHERE id = :d"
            ),
            {"v": new_id, "d": row[0]},
        )
    return len(rows)


def _add_request_columns():
    for name, column_type, nullable in REQUEST_COLUMNS:
        op.add_column("document_requests", sa.Column(name, column_type, nullable=nullable))
    # Existing rows have no requirement slots, so they are complete by
    # definition. New rows default to false.
    op.add_column(
        "document_requests",
        sa.Column(
            "requirements_complete",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
    )
    op.create_index(REQUEST_VERSION_INDEX, "document_requests", ["document_type_version_id"])


def _snapshot_for(version_row) -> dict:
    """The terms blob a legacy request would have frozen at submission."""
    published_at = version_row.published_at or version_row.created_at
    created_at = version_row.created_at or published_at
    return {
        "document_type_id": version_row.document_type_id,
        "document_type_version_id": version_row.id,
        "version_number": version_row.version_number,
        "name": version_row.name,
        "description": version_row.description,
        "schema_version": 1,
        "schema": dict(EMPTY_SCHEMA),
        "attachments": [],
        "requirement_labels": [],
        "fee_note": version_row.fee_note,
        "fee_amount": None,
        "processing_time_note": version_row.processing_time_note,
        "eligibility_note": version_row.eligibility_note,
        "pickup_note": version_row.pickup_note,
        "instructions": version_row.instructions,
        "published_at": published_at.isoformat() if published_at else None,
        "submitted_at": created_at.isoformat() if created_at else None,
    }


def _backfill_requests(conn) -> int:
    """Link every request to its type's version 1 and freeze its terms."""
    versions = _versions_table()
    requests_table = sa.table(
        "document_requests",
        sa.column("id", sa.Integer),
        sa.column("document_type_id", sa.Integer),
        sa.column("document_type_version_id", sa.Integer),
        sa.column("document_type_name_snapshot", sa.String),
        sa.column("terms_snapshot", sa.JSON),
        sa.column("requirements_complete", sa.Boolean),
    )
    request_ids = conn.execute(
        sa.select(requests_table.c.id).order_by(requests_table.c.id)
    ).fetchall()
    for (request_id,) in request_ids:
        type_id = conn.execute(
            sa.text(
                "SELECT document_type_id FROM document_requests WHERE id = :i"
            ),
            {"i": request_id},
        ).scalar()
        version = conn.execute(
            sa.select(versions)
            .where(versions.c.document_type_id == type_id)
            .order_by(versions.c.version_number)
            .limit(1)
        ).fetchone()
        if version is None:
            raise RuntimeError(
                f"backfill failed: document type {type_id} has no version"
            )
        snapshot = _snapshot_for(version)
        conn.execute(
            requests_table.update()
            .where(requests_table.c.id == request_id)
            .values(
                document_type_version_id=version.id,
                document_type_name_snapshot=version.name,
                terms_snapshot=snapshot,
                requirements_complete=True,
            )
        )
    return len(request_ids)


def _verify_backfill(conn):
    """Fail the migration rather than constrain (or drop) bad data."""
    missing_version = _scalar(
        conn,
        "SELECT COUNT(*) FROM document_requests WHERE document_type_version_id IS NULL",
    )
    if missing_version:
        raise RuntimeError(
            f"backfill incomplete: {missing_version} request(s) have no version"
        )
    missing_snapshot = _scalar(
        conn,
        "SELECT COUNT(*) FROM document_requests WHERE terms_snapshot IS NULL",
    )
    if missing_snapshot:
        raise RuntimeError(
            f"backfill incomplete: {missing_snapshot} request(s) have no terms snapshot"
        )
    wrong_type = _scalar(
        conn,
        "SELECT COUNT(*) FROM document_requests r"
        " JOIN document_type_versions v ON v.id = r.document_type_version_id"
        " WHERE COALESCE(v.document_type_id, -1) <> COALESCE(r.document_type_id, -1)",
    )
    if wrong_type:
        raise RuntimeError(
            f"backfill invalid: {wrong_type} request(s) point at another type's version"
        )
    wrong_tenant = _scalar(
        conn,
        "SELECT COUNT(*) FROM document_requests r"
        " JOIN document_type_versions v ON v.id = r.document_type_version_id"
        " JOIN document_types d ON d.id = v.document_type_id"
        " WHERE COALESCE(d.barangay_id, -1) <> COALESCE(r.barangay_id, -1)",
    )
    if wrong_tenant:
        raise RuntimeError(
            f"backfill invalid: {wrong_tenant} request(s) use another barangay's version"
        )
    unlinked_type = _scalar(
        conn,
        "SELECT COUNT(*) FROM document_types WHERE published_version_id IS NULL",
    )
    if unlinked_type:
        raise RuntimeError(
            f"backfill incomplete: {unlinked_type} document type(s) have no published version"
        )
    dangling = _scalar(
        conn,
        "SELECT COUNT(*) FROM document_types d"
        " LEFT JOIN document_type_versions v ON v.id = d.published_version_id"
        " WHERE v.id IS NULL",
    )
    if dangling:
        raise RuntimeError(
            f"backfill invalid: {dangling} document type(s) point at a missing version"
        )


def _enforce_request_columns(conn):
    if _is_sqlite(conn):
        with op.batch_alter_table("document_requests", schema=None) as batch_op:
            batch_op.alter_column(
                "document_type_version_id", existing_type=sa.Integer(), nullable=False
            )
            batch_op.alter_column(
                "terms_snapshot", existing_type=sa.JSON(), nullable=False
            )
            batch_op.create_foreign_key(
                REQUEST_FK,
                "document_type_versions",
                ["document_type_version_id"],
                ["id"],
                ondelete="RESTRICT",
            )
    else:
        op.alter_column(
            "document_requests",
            "document_type_version_id",
            existing_type=sa.Integer(),
            nullable=False,
        )
        op.alter_column(
            "document_requests", "terms_snapshot", existing_type=sa.JSON(), nullable=False
        )
        op.create_foreign_key(
            REQUEST_FK,
            "document_requests",
            "document_type_versions",
            ["document_type_version_id"],
            ["id"],
            ondelete="RESTRICT",
        )


def _drop_document_type_content(conn):
    if _is_sqlite(conn):
        # SQLite cannot drop a column referenced by an unnamed constraint and
        # drops indexes with a rebuild, so recreate from an explicit target.
        with op.batch_alter_table(
            "document_types", recreate="always", copy_from=_document_types_phase_b()
        ):
            pass
        existing_indexes = {
            index["name"] for index in sa.inspect(conn).get_indexes("document_types")
        }
        if "ix_document_types_barangay_id" not in existing_indexes:
            op.create_index(
                "ix_document_types_barangay_id", "document_types", ["barangay_id"]
            )
        if PUBLISHED_INDEX not in existing_indexes:
            op.create_index(
                PUBLISHED_INDEX, "document_types", ["published_version_id"]
            )
    else:
        for name in CONTENT_COLUMNS:
            op.drop_column("document_types", name)


def upgrade():
    conn = op.get_bind()

    _create_versions_table()
    op.add_column(
        "document_types", sa.Column("published_version_id", sa.Integer(), nullable=True)
    )
    op.create_index(PUBLISHED_INDEX, "document_types", ["published_version_id"])
    _backfill_versions(conn)

    _add_request_columns()
    _backfill_requests(conn)
    _verify_backfill(conn)
    _enforce_request_columns(conn)

    op.add_column(
        "request_attachments",
        sa.Column(REQUIREMENT_KEY_COLUMN, sa.String(length=80), nullable=True),
    )
    op.create_index(
        ATTACHMENT_KEY_INDEX, "request_attachments", [REQUIREMENT_KEY_COLUMN]
    )

    _drop_document_type_content(conn)


# --------------------------------------------------------------------------
# downgrade
# --------------------------------------------------------------------------

def _add_document_type_content(conn):
    """Put the resident-facing content back on document_types from version 1.

    Runs while ``published_version_id`` and ``document_type_versions`` still
    exist, because that is where the content is read from.
    """
    for name, column_type in (
        ("description", sa.Text()),
        ("fee_note", sa.String(length=255)),
        ("processing_time_note", sa.String(length=255)),
        ("pickup_note", sa.Text()),
    ):
        op.add_column("document_types", sa.Column(name, column_type, nullable=True))

    conn.execute(
        sa.text(
            "UPDATE document_types SET"
            "  description = (SELECT v.description FROM document_type_versions v"
            "                 WHERE v.id = document_types.published_version_id),"
            "  fee_note = COALESCE((SELECT v.fee_note FROM document_type_versions v"
            "                 WHERE v.id = document_types.published_version_id), :fee),"
            "  processing_time_note = COALESCE((SELECT v.processing_time_note"
            "                 FROM document_type_versions v"
            "                 WHERE v.id = document_types.published_version_id), :proc),"
            "  pickup_note = (SELECT v.pickup_note FROM document_type_versions v"
            "                 WHERE v.id = document_types.published_version_id)"
        ),
        {"fee": DEFAULT_FEE, "proc": DEFAULT_PROCESSING},
    )
    # A draft-only type has no published version to restore from.
    conn.execute(
        sa.text("UPDATE document_types SET fee_note = :fee WHERE fee_note IS NULL"),
        {"fee": DEFAULT_FEE},
    )
    conn.execute(
        sa.text(
            "UPDATE document_types SET processing_time_note = :proc"
            " WHERE processing_time_note IS NULL"
        ),
        {"proc": DEFAULT_PROCESSING},
    )


def _enforce_phase_a_document_types(conn):
    """Restore the Phase A shape: content NOT NULL, no version pointer."""
    if _is_sqlite(conn):
        with op.batch_alter_table(
            "document_types", recreate="always", copy_from=_document_types_phase_a()
        ):
            pass
        existing_indexes = {
            index["name"] for index in sa.inspect(conn).get_indexes("document_types")
        }
        if "ix_document_types_barangay_id" not in existing_indexes:
            op.create_index(
                "ix_document_types_barangay_id", "document_types", ["barangay_id"]
            )
    else:
        op.alter_column(
            "document_types",
            "fee_note",
            existing_type=sa.String(length=255),
            nullable=False,
        )
        op.alter_column(
            "document_types",
            "processing_time_note",
            existing_type=sa.String(length=255),
            nullable=False,
        )


def _drop_request_columns():
    with op.batch_alter_table("document_requests", schema=None) as batch_op:
        batch_op.drop_constraint(REQUEST_FK, type_="foreignkey")
        batch_op.drop_index(REQUEST_VERSION_INDEX)
        for name in (
            "document_type_version_id",
            "form_data",
            "terms_snapshot",
            "document_type_name_snapshot",
            "requirements_complete",
        ):
            batch_op.drop_column(name)


def downgrade():
    conn = op.get_bind()

    # 1. Copy the resident-facing content back out of the published version.
    _add_document_type_content(conn)

    # 2. Remove the request-side additions.
    with op.batch_alter_table("request_attachments", schema=None) as batch_op:
        batch_op.drop_index(ATTACHMENT_KEY_INDEX)
        batch_op.drop_column(REQUIREMENT_KEY_COLUMN)
    _drop_request_columns()

    # 3. Only now can the pointer and the version table go (they were the
    #    source for step 1). PostgreSQL drops an index with its column; SQLite
    #    needs the explicit drop before the rebuild below.
    op.drop_index(PUBLISHED_INDEX, table_name="document_types")
    op.drop_column("document_types", "published_version_id")
    _enforce_phase_a_document_types(conn)

    op.drop_index(VERSIONS_TYPE_INDEX, table_name="document_type_versions")
    op.drop_table("document_type_versions")
