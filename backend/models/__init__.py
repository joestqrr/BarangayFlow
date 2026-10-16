"""Normalized PostgreSQL schema for BarangayFlow MVP (Phase 3).

Follows docs/requirements.md sections 2-5. PostgreSQL is authoritative;
SQLite is only a local-dev fallback when DATABASE_URL is unset.
File bytes live in secured storage, never in these tables.
"""

from datetime import datetime, timezone

from sqlalchemy import Index

from extensions import db


def _now():
    return datetime.now(timezone.utc)


# Canonical statuses from docs/requirements.md section 5.
STATUSES = (
    "Submitted",
    "Under Review",
    "Needs Correction",
    "Processing",
    "Ready for Pickup",
    "Completed",
    "Rejected",
    "Cancelled",
)

# Valid transitions (from -> set of to). Enforced in Phase 5 service layer.
VALID_TRANSITIONS = {
    "Submitted": {"Under Review", "Cancelled"},
    "Under Review": {"Needs Correction", "Processing", "Rejected"},
    "Needs Correction": {"Under Review", "Cancelled"},
    "Processing": {"Ready for Pickup", "Needs Correction"},
    "Ready for Pickup": {"Completed", "Needs Correction"},
    "Completed": set(),
    "Rejected": set(),
    "Cancelled": set(),
}


class Role(db.Model):
    __tablename__ = "roles"

    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(50), unique=True, nullable=False)  # resident, staff, admin
    description = db.Column(db.String(255), nullable=True)

    users = db.relationship("User", back_populates="role")


class User(db.Model):
    __tablename__ = "users"

    id = db.Column(db.Integer, primary_key=True)
    email = db.Column(db.String(255), unique=True, nullable=False, index=True)
    password_hash = db.Column(db.String(255), nullable=False)
    role_id = db.Column(db.Integer, db.ForeignKey("roles.id", ondelete="RESTRICT"), nullable=False)
    is_active = db.Column(db.Boolean, nullable=False, default=True)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now)
    updated_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    role = db.relationship("Role", back_populates="users")
    resident_profile = db.relationship(
        "ResidentProfile", back_populates="user", uselist=False, cascade="all, delete-orphan"
    )
    requests = db.relationship(
        "DocumentRequest",
        back_populates="resident",
        foreign_keys="DocumentRequest.resident_user_id",
        cascade="all, delete-orphan",
    )
    notifications = db.relationship(
        "Notification", back_populates="user", cascade="all, delete-orphan"
    )


class ResidentProfile(db.Model):
    __tablename__ = "resident_profiles"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(
        db.Integer, db.ForeignKey("users.id", ondelete="CASCADE"), unique=True, nullable=False
    )
    full_name = db.Column(db.String(255), nullable=False)
    address = db.Column(db.Text, nullable=False)
    contact_number = db.Column(db.String(50), nullable=True)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now)
    updated_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    user = db.relationship("User", back_populates="resident_profile")


class DocumentType(db.Model):
    __tablename__ = "document_types"

    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(150), unique=True, nullable=False)
    description = db.Column(db.Text, nullable=True)
    fee_note = db.Column(db.String(255), nullable=False, default="To be confirmed")
    processing_time_note = db.Column(db.String(255), nullable=False, default="To be confirmed")
    pickup_note = db.Column(db.Text, nullable=True)
    is_active = db.Column(db.Boolean, nullable=False, default=True)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now)
    updated_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    requirements = db.relationship(
        "DocumentRequirement",
        back_populates="document_type",
        cascade="all, delete-orphan",
        order_by="DocumentRequirement.sort_order",
    )
    requests = db.relationship("DocumentRequest", back_populates="document_type")


class DocumentRequirement(db.Model):
    __tablename__ = "document_requirements"

    id = db.Column(db.Integer, primary_key=True)
    document_type_id = db.Column(
        db.Integer, db.ForeignKey("document_types.id", ondelete="CASCADE"), nullable=False, index=True
    )
    label = db.Column(db.String(255), nullable=False)
    detail = db.Column(db.String(255), nullable=True)
    is_required = db.Column(db.Boolean, nullable=False, default=True)
    sort_order = db.Column(db.Integer, nullable=False, default=0)

    document_type = db.relationship("DocumentType", back_populates="requirements")


class DocumentRequest(db.Model):
    __tablename__ = "document_requests"

    id = db.Column(db.Integer, primary_key=True)
    reference_number = db.Column(db.String(32), unique=True, nullable=False, index=True)
    resident_user_id = db.Column(
        db.Integer, db.ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    document_type_id = db.Column(
        db.Integer, db.ForeignKey("document_types.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    purpose = db.Column(db.Text, nullable=False)
    request_type = db.Column(db.String(100), nullable=True)
    status = db.Column(db.String(50), nullable=False, default="Submitted", index=True)
    staff_remarks = db.Column(db.Text, nullable=True)
    pickup_instructions = db.Column(db.Text, nullable=True)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now)
    updated_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    resident = db.relationship(
        "User", back_populates="requests", foreign_keys=[resident_user_id]
    )
    document_type = db.relationship("DocumentType", back_populates="requests")
    history = db.relationship(
        "RequestStatusHistory",
        back_populates="request",
        cascade="all, delete-orphan",
        order_by="RequestStatusHistory.created_at",
    )
    attachments = db.relationship(
        "RequestAttachment", back_populates="request", cascade="all, delete-orphan"
    )

    __table_args__ = (
        Index("ix_requests_resident_status", "resident_user_id", "status"),
    )


class RequestStatusHistory(db.Model):
    __tablename__ = "request_status_history"

    id = db.Column(db.Integer, primary_key=True)
    request_id = db.Column(
        db.Integer, db.ForeignKey("document_requests.id", ondelete="CASCADE"), nullable=False, index=True
    )
    actor_user_id = db.Column(
        db.Integer, db.ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    prev_status = db.Column(db.String(50), nullable=True)
    new_status = db.Column(db.String(50), nullable=False)
    remarks = db.Column(db.Text, nullable=True)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now)

    request = db.relationship("DocumentRequest", back_populates="history")


class RequestAttachment(db.Model):
    """Metadata only. File bytes live in secured storage, never here."""

    __tablename__ = "request_attachments"

    id = db.Column(db.Integer, primary_key=True)
    request_id = db.Column(
        db.Integer, db.ForeignKey("document_requests.id", ondelete="CASCADE"), nullable=False, index=True
    )
    file_name = db.Column(db.String(255), nullable=False)
    mime_type = db.Column(db.String(100), nullable=False)
    size_bytes = db.Column(db.Integer, nullable=False)
    storage_path = db.Column(db.String(500), nullable=False)
    uploaded_by_user_id = db.Column(
        db.Integer, db.ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now)

    request = db.relationship("DocumentRequest", back_populates="attachments")


class Notification(db.Model):
    __tablename__ = "notifications"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(
        db.Integer, db.ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    request_id = db.Column(
        db.Integer, db.ForeignKey("document_requests.id", ondelete="CASCADE"), nullable=True
    )
    title = db.Column(db.String(255), nullable=False)
    body = db.Column(db.Text, nullable=False)
    is_read = db.Column(db.Boolean, nullable=False, default=False)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now)

    user = db.relationship("User", back_populates="notifications")


class AuditLog(db.Model):
    __tablename__ = "audit_logs"

    id = db.Column(db.Integer, primary_key=True)
    actor_user_id = db.Column(
        db.Integer, db.ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    action = db.Column(db.String(100), nullable=False, index=True)
    request_id = db.Column(
        db.Integer, db.ForeignKey("document_requests.id", ondelete="SET NULL"), nullable=True
    )
    details = db.Column(db.Text, nullable=True)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=_now)
