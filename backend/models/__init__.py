"""Normalized PostgreSQL schema for BarangayFlow MVP (Phase 3).

Follows docs/requirements.md sections 2-5. PostgreSQL is authoritative;
SQLite is only a local-dev fallback when DATABASE_URL is unset.
File bytes live in secured storage, never in these tables.
"""

from datetime import datetime, timezone

from sqlalchemy import (
    JSON,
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


# Roles (docs/multi-barangay-and-verification-plan.md section 4.2).
# `super_admin` is platform-level and is the only role allowed an empty
# `users.barangay_id`.
ROLE_RESIDENT = "resident"
ROLE_STAFF = "staff"
ROLE_ADMIN = "admin"
ROLE_SUPER_ADMIN = "super_admin"
ROLES = (ROLE_RESIDENT, ROLE_STAFF, ROLE_ADMIN, ROLE_SUPER_ADMIN)

# Permission keys for the MVP pilot.
PERMISSIONS = (
    "requests.review",
    "requests.decide",
    "catalog.edit",
    "catalog.publish",
    "verifications.review",
    "staff.manage",
    "settings.edit",
    "audit.view",
)

# Role defaults. `users.permissions` (JSON list) overrides them when set.
ROLE_PERMISSIONS = {
    ROLE_RESIDENT: (),
    ROLE_STAFF: ("requests.review", "requests.decide"),
    ROLE_ADMIN: PERMISSIONS,
    ROLE_SUPER_ADMIN: (),
}


def role_name(user) -> str:
    """Role name straight from the database row (never a JWT claim)."""
    return user.role.name if user.role is not None else ""


def permissions_for(user) -> set:
    """Effective permission set: explicit grants win, else role defaults."""
    raw = user.permissions
    if isinstance(raw, list):
        return {p for p in raw if isinstance(p, str) and p in PERMISSIONS}
    return set(ROLE_PERMISSIONS.get(role_name(user), ()))


class Barangay(Base):
    """One tenant. City/province are grouping fields, not tenancy levels."""

    __tablename__ = "barangays"

    id = Column(Integer, primary_key=True)
    name = Column(String(150), nullable=False)
    slug = Column(String(80), unique=True, nullable=False, index=True)
    psgc_code = Column(String(12), unique=True, nullable=True, index=True)
    city_municipality = Column(String(120), nullable=False)
    province = Column(String(120), nullable=False)
    region = Column(String(120), nullable=True)
    address = Column(Text, nullable=True)
    public_contact = Column(String(255), nullable=True)
    logo_url = Column(String(500), nullable=True)
    office_hours = Column(Text, nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    # Pilot rule: a barangay is closed to self-registration until the city
    # and barangay are ready to support residents.
    accepting_registrations = Column(Boolean, nullable=False, default=False)
    reference_prefix = Column(String(12), nullable=False, default="BF")
    # Per-barangay policy/configuration blobs (Phases C/D). Never exposed by
    # the public directory endpoint.
    verification_policy = Column(JSON, nullable=True)
    workflow_config = Column(JSON, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    def __repr__(self):  # pragma: no cover - debugging aid only
        return f"<Barangay {self.slug}>"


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
    # resident, staff, admin, super_admin
    name = Column(String(50), unique=True, nullable=False)
    description = Column(String(255), nullable=True)

    users = relationship("User", back_populates="role")


class User(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True)
    email = Column(String(255), unique=True, nullable=False, index=True)
    password_hash = Column(String(255), nullable=False)
    role_id = Column(Integer, ForeignKey("roles.id", ondelete="RESTRICT"), nullable=False)
    # Nullable only for super_admin. Every other role must have a barangay;
    # enforced by services/tenancy.py and covered by tests.
    barangay_id = Column(
        Integer, ForeignKey("barangays.id", ondelete="RESTRICT"), nullable=True, index=True
    )
    # Explicit permission grants. NULL means "use the role defaults".
    permissions = Column(JSON, nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    role = relationship("Role", back_populates="users")
    barangay = relationship("Barangay")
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
    barangay_id = Column(
        Integer, ForeignKey("barangays.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    name = Column(String(150), nullable=False)
    description = Column(Text, nullable=True)
    fee_note = Column(String(255), nullable=False, default="To be confirmed")
    processing_time_note = Column(String(255), nullable=False, default="To be confirmed")
    pickup_note = Column(Text, nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    barangay = relationship("Barangay")
    requirements = relationship(
        "DocumentRequirement",
        back_populates="document_type",
        cascade="all, delete-orphan",
        order_by="DocumentRequirement.sort_order",
    )
    requests = relationship("DocumentRequest", back_populates="document_type")

    __table_args__ = (
        UniqueConstraint(
            "barangay_id", "name", name="uq_document_types_barangay_name"
        ),
    )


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
    barangay_id = Column(
        Integer, ForeignKey("barangays.id", ondelete="RESTRICT"), nullable=False, index=True
    )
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
    barangay = relationship("Barangay")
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
        Index("ix_requests_barangay_status", "barangay_id", "status"),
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
    # Denormalized tenant key: a forgotten join cannot leak cross-tenant rows.
    barangay_id = Column(
        Integer, ForeignKey("barangays.id", ondelete="RESTRICT"), nullable=False, index=True
    )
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
    barangay = relationship("Barangay")


class AuditLog(Base):
    __tablename__ = "audit_logs"

    id = Column(Integer, primary_key=True)
    # Nullable: platform-level (super_admin) actions have no barangay and must
    # never appear in a barangay's audit view.
    barangay_id = Column(
        Integer, ForeignKey("barangays.id", ondelete="RESTRICT"), nullable=True, index=True
    )
    actor_user_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    action = Column(String(100), nullable=False, index=True)
    request_id = Column(
        Integer, ForeignKey("document_requests.id", ondelete="SET NULL"), nullable=True
    )
    details = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
