"""Normalized PostgreSQL schema for BarangayFlow MVP (Phase 3).

Follows docs/requirements.md sections 2-5. PostgreSQL is authoritative;
SQLite is only a local-dev fallback when DATABASE_URL is unset.
File bytes live in secured storage, never in these tables.
"""

from datetime import datetime, timezone

from sqlalchemy import (
    Boolean,
    Column,
    DateTime,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import relationship

from database import Base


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


class Role(Base):
    __tablename__ = "roles"

    id = Column(Integer, primary_key=True)
    name = Column(String(50), unique=True, nullable=False)  # resident, staff, admin
    description = Column(String(255), nullable=True)

    users = relationship("User", back_populates="role")


class User(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True)
    email = Column(String(255), unique=True, nullable=False, index=True)
    password_hash = Column(String(255), nullable=False)
    role_id = Column(Integer, ForeignKey("roles.id", ondelete="RESTRICT"), nullable=False)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    role = relationship("Role", back_populates="users")
    resident_profile = relationship(
        "ResidentProfile", back_populates="user", uselist=False, cascade="all, delete-orphan"
    )
    requests = relationship(
        "DocumentRequest",
        back_populates="resident",
        foreign_keys="DocumentRequest.resident_user_id",
        cascade="all, delete-orphan",
    )
    notifications = relationship(
        "Notification", back_populates="user", cascade="all, delete-orphan"
    )


class ResidentProfile(Base):
    __tablename__ = "resident_profiles"

    id = Column(Integer, primary_key=True)
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), unique=True, nullable=False
    )
    full_name = Column(String(255), nullable=False)
    address = Column(Text, nullable=False)
    contact_number = Column(String(50), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    user = relationship("User", back_populates="resident_profile")


class DocumentType(Base):
    __tablename__ = "document_types"

    id = Column(Integer, primary_key=True)
    name = Column(String(150), unique=True, nullable=False)
    description = Column(Text, nullable=True)
    fee_note = Column(String(255), nullable=False, default="To be confirmed")
    processing_time_note = Column(String(255), nullable=False, default="To be confirmed")
    pickup_note = Column(Text, nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    requirements = relationship(
        "DocumentRequirement",
        back_populates="document_type",
        cascade="all, delete-orphan",
        order_by="DocumentRequirement.sort_order",
    )
    requests = relationship("DocumentRequest", back_populates="document_type")


class DocumentRequirement(Base):
    __tablename__ = "document_requirements"

    id = Column(Integer, primary_key=True)
    document_type_id = Column(
        Integer, ForeignKey("document_types.id", ondelete="CASCADE"), nullable=False, index=True
    )
    label = Column(String(255), nullable=False)
    detail = Column(String(255), nullable=True)
    is_required = Column(Boolean, nullable=False, default=True)
    sort_order = Column(Integer, nullable=False, default=0)

    document_type = relationship("DocumentType", back_populates="requirements")


class DocumentRequest(Base):
    __tablename__ = "document_requests"

    id = Column(Integer, primary_key=True)
    reference_number = Column(String(32), unique=True, nullable=False, index=True)
    resident_user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    document_type_id = Column(
        Integer, ForeignKey("document_types.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    purpose = Column(Text, nullable=False)
    request_type = Column(String(100), nullable=True)
    # Idempotency key generated on the device. A queued request that syncs
    # twice (lost response, retry after reconnect) must not create a second
    # row, so the pair (resident, token) is unique. NULL is allowed for
    # clients that submit without one.
    client_token = Column(String(64), nullable=True, index=True)
    status = Column(String(50), nullable=False, default="Submitted", index=True)
    staff_remarks = Column(Text, nullable=True)
    pickup_instructions = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    resident = relationship(
        "User", back_populates="requests", foreign_keys=[resident_user_id]
    )
    document_type = relationship("DocumentType", back_populates="requests")
    history = relationship(
        "RequestStatusHistory",
        back_populates="request",
        cascade="all, delete-orphan",
        order_by="RequestStatusHistory.created_at",
    )
    attachments = relationship(
        "RequestAttachment", back_populates="request", cascade="all, delete-orphan"
    )

    __table_args__ = (
        Index("ix_requests_resident_status", "resident_user_id", "status"),
        UniqueConstraint(
            "resident_user_id",
            "client_token",
            name="uq_requests_resident_client_token",
        ),
    )


class RequestStatusHistory(Base):
    __tablename__ = "request_status_history"

    id = Column(Integer, primary_key=True)
    request_id = Column(
        Integer, ForeignKey("document_requests.id", ondelete="CASCADE"), nullable=False, index=True
    )
    actor_user_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    prev_status = Column(String(50), nullable=True)
    new_status = Column(String(50), nullable=False)
    remarks = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    request = relationship("DocumentRequest", back_populates="history")


class RequestAttachment(Base):
    """Metadata only. File bytes live in secured storage, never here."""

    __tablename__ = "request_attachments"

    id = Column(Integer, primary_key=True)
    request_id = Column(
        Integer, ForeignKey("document_requests.id", ondelete="CASCADE"), nullable=False, index=True
    )
    file_name = Column(String(255), nullable=False)
    mime_type = Column(String(100), nullable=False)
    size_bytes = Column(Integer, nullable=False)
    storage_path = Column(String(500), nullable=False)
    uploaded_by_user_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    request = relationship("DocumentRequest", back_populates="attachments")


class Notification(Base):
    __tablename__ = "notifications"

    id = Column(Integer, primary_key=True)
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    request_id = Column(
        Integer, ForeignKey("document_requests.id", ondelete="CASCADE"), nullable=True
    )
    title = Column(String(255), nullable=False)
    body = Column(Text, nullable=False)
    is_read = Column(Boolean, nullable=False, default=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    user = relationship("User", back_populates="notifications")


class AuditLog(Base):
    __tablename__ = "audit_logs"

    id = Column(Integer, primary_key=True)
    actor_user_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    action = Column(String(100), nullable=False, index=True)
    request_id = Column(
        Integer, ForeignKey("document_requests.id", ondelete="SET NULL"), nullable=True
    )
    details = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
