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
    Date,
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


# Verification states (plan section 8.2). `users.verification_status` is the fast
# gate; an `identity_verifications` row is the auditable evidence record.
VERIFICATION_NOT_REQUIRED = "not_required"
VERIFICATION_NOT_SUBMITTED = "not_submitted"
VERIFICATION_PENDING = "pending_review"
VERIFICATION_NEEDS_RESUBMISSION = "needs_resubmission"
VERIFICATION_VERIFIED = "verified"
VERIFICATION_REJECTED = "rejected"
VERIFICATION_EXPIRED = "expired"

VERIFICATION_STATUSES = (
    VERIFICATION_NOT_REQUIRED,
    VERIFICATION_NOT_SUBMITTED,
    VERIFICATION_PENDING,
    VERIFICATION_NEEDS_RESUBMISSION,
    VERIFICATION_VERIFIED,
    VERIFICATION_REJECTED,
    VERIFICATION_EXPIRED,
)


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
    # Fast gate (plan section 8.2). Every transition is decided by
    # services/verification.py; the column is denormalized for cheap checks.
    verification_status = Column(
        String(30), nullable=False, default=VERIFICATION_NOT_REQUIRED, index=True
    )
    # Consent to the privacy notice in force when the account was created.
    consent_version = Column(String(20), nullable=True)
    consent_at = Column(DateTime(timezone=True), nullable=True)

    # IT 107 secure authentication. `username` is the unique login key and is
    # case-sensitive exactly as typed at registration.
    #
    # `id_number` is legacy: the handout's 4-4 "ID Number" is a student-number
    # pattern and real residents have no such number, so registration no longer
    # collects it (design-decisions.md §12). Seeded demo rows still carry one,
    # which is why the nullable unique column stays.
    username = Column(String(18), unique=True, nullable=True, index=True)
    id_number = Column(String(9), unique=True, nullable=True, index=True)
    first_name = Column(String(22), nullable=True)
    middle_name = Column(String(22), nullable=True)
    family_name = Column(String(22), nullable=True)
    name_extension = Column(String(10), nullable=True)
    email_verified = Column(Boolean, nullable=False, default=False)
    failed_login_count = Column(Integer, nullable=False, default=0)
    lockout_tier = Column(Integer, nullable=False, default=0)
    locked_until = Column(DateTime(timezone=True), nullable=True)
    last_login_at = Column(DateTime(timezone=True), nullable=True)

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
    verifications = relationship(
        "IdentityVerification",
        back_populates="user",
        foreign_keys="IdentityVerification.user_id",
        cascade="all, delete-orphan",
    )
    auth_questions = relationship(
        "AuthQuestion", back_populates="user", cascade="all, delete-orphan"
    )
    otp_codes = relationship(
        "OtpCode", back_populates="user", cascade="all, delete-orphan"
    )
    password_history = relationship(
        "PasswordHistory", back_populates="user", cascade="all, delete-orphan"
    )
    security_sessions = relationship(
        "SecuritySession", back_populates="user", cascade="all, delete-orphan"
    )


class ResidentProfile(Base):
    __tablename__ = "resident_profiles"

    id = Column(Integer, primary_key=True)
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), unique=True, nullable=False
    )
    full_name = Column(String(255), nullable=False)
    address = Column(Text, nullable=False)
    birthdate = Column(Date, nullable=True)
    purok = Column(String(120), nullable=True)
    contact_number = Column(String(50), nullable=True)

    # IT 107 structured address and system fields. `full_name` and `address`
    # above stay populated for the rest of the product (documents, staff
    # views); these columns are the validated registration record.
    street = Column(String(50), nullable=True)
    barangay_name = Column(String(50), nullable=True)
    municipality = Column(String(50), nullable=True)
    province = Column(String(50), nullable=True)
    country = Column(String(50), nullable=True)
    zip_code = Column(String(4), nullable=True)
    civil_status = Column(String(20), nullable=True)
    purok_zone = Column(String(20), nullable=True)
    years_of_residency = Column(Integer, nullable=True)
    household_size = Column(Integer, nullable=True)

    # Protection 13: AES-256-GCM ciphertext plus the last four digits for
    # display. The plaintext Government ID Number is never stored. The type
    # (PhilSys, UMID, ...) is not sensitive and decides which shape the
    # number had when it was accepted.
    government_id_encrypted = Column(Text, nullable=True)
    government_id_last4 = Column(String(4), nullable=True)
    government_id_type = Column(String(32), nullable=True)

    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    user = relationship("User", back_populates="resident_profile")


# Version lifecycle (plan section 5.3). A published version is immutable:
# editing always creates a new draft.
VERSION_DRAFT = "draft"
VERSION_PUBLISHED = "published"
VERSION_RETIRED = "retired"
VERSION_STATUSES = (VERSION_DRAFT, VERSION_PUBLISHED, VERSION_RETIRED)


def empty_schema() -> dict:
    """The minimal valid schema (plan section 6.1): no fields, no slots.

    Legacy document types backfill to this shape so old requests and old
    catalogs keep working without inventing requirements for them.
    """
    return {"version": 1, "fields": [], "attachments": []}


class DocumentType(Base):
    """The logical service. Resident-facing content lives in a version row.

    ``name`` is the admin-facing stable label (unique per barangay). What a
    resident sees is ``published_version.name``.
    """

    __tablename__ = "document_types"

    id = Column(Integer, primary_key=True)
    barangay_id = Column(
        Integer, ForeignKey("barangays.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    name = Column(String(150), nullable=False)
    is_active = Column(Boolean, nullable=False, default=True)
    # Points at the version residents currently see. No database-level foreign
    # key: the pair with document_type_versions.document_type_id is circular.
    # services/catalog.py keeps it consistent (validated by tests).
    published_version_id = Column(Integer, nullable=True, index=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(DateTime(timezone=True), nullable=False, default=_now, onupdate=_now)

    barangay = relationship("Barangay")
    versions = relationship(
        "DocumentTypeVersion",
        back_populates="document_type",
        cascade="all, delete-orphan",
        order_by="DocumentTypeVersion.version_number",
    )
    published_version = relationship(
        "DocumentTypeVersion",
        primaryjoin="DocumentType.published_version_id == DocumentTypeVersion.id",
        foreign_keys=[published_version_id],
        post_update=True,
        uselist=False,
    )
    requests = relationship("DocumentRequest", back_populates="document_type")

    __table_args__ = (
        UniqueConstraint(
            "barangay_id", "name", name="uq_document_types_barangay_name"
        ),
    )


class DocumentTypeVersion(Base):
    """One immutable snapshot of a document type's resident-facing content."""

    __tablename__ = "document_type_versions"

    id = Column(Integer, primary_key=True)
    document_type_id = Column(
        Integer,
        ForeignKey("document_types.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )
    version_number = Column(Integer, nullable=False)
    status = Column(String(20), nullable=False, default=VERSION_DRAFT)
    # What residents see (the type's own name is the admin-facing label).
    name = Column(String(150), nullable=False)
    description = Column(Text, nullable=True)
    fee_note = Column(String(255), nullable=True)
    processing_time_note = Column(String(255), nullable=True)
    eligibility_note = Column(Text, nullable=True)
    pickup_note = Column(Text, nullable=True)
    instructions = Column(Text, nullable=True)
    # Validated dynamic form + attachment slot definition (plan section 6.1).
    schema = Column(JSON, nullable=False, default=empty_schema)
    created_by_user_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    published_by_user_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    published_at = Column(DateTime(timezone=True), nullable=True)

    document_type = relationship("DocumentType", back_populates="versions")

    __table_args__ = (
        UniqueConstraint(
            "document_type_id",
            "version_number",
            name="uq_document_type_versions_number",
        ),
    )

    def schema_dict(self) -> dict:
        raw = self.schema
        return raw if isinstance(raw, dict) else empty_schema()


class DocumentRequirement(Base):
    """Legacy v0.1 requirement labels.

    Superseded by ``document_type_versions.schema['attachments']`` in Phase B.
    Kept (unused) so a downgrade still finds the table; nothing writes to it.
    """

    __tablename__ = "document_requirements"

    id = Column(Integer, primary_key=True)
    document_type_id = Column(
        Integer, ForeignKey("document_types.id", ondelete="CASCADE"), nullable=False, index=True
    )
    label = Column(String(255), nullable=False)
    detail = Column(String(255), nullable=True)
    is_required = Column(Boolean, nullable=False, default=True)
    sort_order = Column(Integer, nullable=False, default=0)

    # No back_populates: Phase B stopped treating this table as the catalog.
    document_type = relationship("DocumentType")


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
    # The exact version the resident submitted against. Old requests keep this
    # (and their snapshot) forever, even after a newer version publishes.
    document_type_version_id = Column(
        Integer,
        ForeignKey("document_type_versions.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    # Stable label of the type at submission time (rename-proof lists).
    document_type_name_snapshot = Column(String(150), nullable=True)
    # Validated answers to the published schema's fields.
    form_data = Column(JSON, nullable=True)
    # What the resident saw: name/description, exact schema, attachment slots,
    # fee/processing/pickup/eligibility/instructions, version + timestamps.
    terms_snapshot = Column(JSON, nullable=False)
    requirements_complete = Column(Boolean, nullable=False, default=False)
    # Which verification policy was in force at submission (plan section 5.4).
    # Phase D stamps it so a later policy change never rewrites history.
    verification_policy_version = Column(Integer, nullable=True)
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
    # Which schema attachment slot this file satisfies (plan section 5.5).
    # NULL for legacy files uploaded before Phase B and for free extras.
    requirement_key = Column(String(80), nullable=True, index=True)
    file_name = Column(String(255), nullable=False)
    mime_type = Column(String(100), nullable=False)
    size_bytes = Column(Integer, nullable=False)
    storage_path = Column(String(500), nullable=False)
    uploaded_by_user_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    request = relationship("DocumentRequest", back_populates="attachments")


class IdentityVerification(Base):
    """Auditable identity evidence record (plan section 5.6).

    ``users.verification_status`` is the fast gate; this row is what a reviewer
    inspects and what the audit trail points at. File bytes live only in private
    storage — these columns hold paths, never content.
    """

    __tablename__ = "identity_verifications"

    id = Column(Integer, primary_key=True)
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    # Denormalized tenant key: a forgotten join cannot leak evidence rows.
    barangay_id = Column(
        Integer, ForeignKey("barangays.id", ondelete="RESTRICT"), nullable=False, index=True
    )
    policy_version = Column(Integer, nullable=True)
    status = Column(String(30), nullable=False, default=VERIFICATION_PENDING, index=True)
    id_type = Column(String(80), nullable=True)
    id_front_path = Column(String(500), nullable=True)
    id_back_path = Column(String(500), nullable=True)
    selfie_path = Column(String(500), nullable=True)
    proof_of_residency_path = Column(String(500), nullable=True)
    # Never the plaintext number: the last four digits for staff confirmation
    # plus a keyed HMAC (secret outside the database) for optional duplicate
    # detection. A bare hash of a predictable number is not anonymization.
    id_number_hmac = Column(String(128), nullable=True, index=True)
    id_number_last4 = Column(String(4), nullable=True)
    extracted_fields = Column(JSON, nullable=True)  # OCR/prefill: untrusted
    match_score = Column(Integer, nullable=True)
    match_details = Column(JSON, nullable=True)
    reviewer_user_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    reviewed_at = Column(DateTime(timezone=True), nullable=True)
    decision_reason = Column(Text, nullable=True)
    submitted_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    user = relationship("User", back_populates="verifications", foreign_keys=[user_id])
    barangay = relationship("Barangay")

    __table_args__ = (
        Index("ix_verifications_barangay_status", "barangay_id", "status"),
    )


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


# ---------------------------------------------------------------------------
# IT 107 — secure registration, authentication and monitoring
# ---------------------------------------------------------------------------


class AuthQuestion(Base):
    """Three security questions per account; answers are hashed, never text."""

    __tablename__ = "auth_questions"

    id = Column(Integer, primary_key=True)
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    question_key = Column(Integer, nullable=False)
    question_text = Column(String(255), nullable=False)
    answer_hash = Column(String(255), nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    user = relationship("User", back_populates="auth_questions")

    __table_args__ = (
        UniqueConstraint("user_id", "question_key", name="uq_auth_questions_user_key"),
    )


class OtpCode(Base):
    """A single-use, hashed 6-digit code with purpose, expiry and attempts."""

    __tablename__ = "otp_codes"

    id = Column(Integer, primary_key=True)
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    purpose = Column(String(20), nullable=False)  # register / login / reset
    code_hash = Column(String(255), nullable=False)
    #: Opaque value returned to the client so the next step cannot be guessed.
    challenge = Column(String(64), unique=True, nullable=False, index=True)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    attempts = Column(Integer, nullable=False, default=0)
    used_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    user = relationship("User", back_populates="otp_codes")

    __table_args__ = (Index("ix_otp_user_purpose", "user_id", "purpose"),)


class PasswordHistory(Base):
    """The last three password hashes, used to refuse reuse."""

    __tablename__ = "password_history"

    id = Column(Integer, primary_key=True)
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    password_hash = Column(String(255), nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    user = relationship("User", back_populates="password_history")


class LoginAttempt(Base):
    """Every password attempt, including attempts for unknown usernames."""

    __tablename__ = "login_attempts"

    id = Column(Integer, primary_key=True)
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    username_typed = Column(String(255), nullable=True, index=True)
    ip_address = Column(String(64), nullable=True)
    user_agent = Column(String(500), nullable=True)
    success = Column(Boolean, nullable=False, default=False)
    reason = Column(String(40), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    __table_args__ = (
        Index("ix_login_attempts_ip_time", "ip_address", "created_at"),
        Index("ix_login_attempts_username_time", "username_typed", "created_at"),
    )


class IpBlock(Base):
    """A network temporarily refused after too many failures across accounts."""

    __tablename__ = "ip_blocks"

    id = Column(Integer, primary_key=True)
    ip_address = Column(String(64), unique=True, nullable=False, index=True)
    failures = Column(Integer, nullable=False, default=0)
    blocked_until = Column(DateTime(timezone=True), nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    updated_at = Column(
        DateTime(timezone=True), nullable=False, default=_now, onupdate=_now
    )


class SecuritySession(Base):
    """Server-side session record backing the JWT.

    ``purpose='session'`` is a normal signed-in session. ``purpose='reset'`` is
    the short-lived grant that opens Change Password after a correct OTP.
    """

    __tablename__ = "security_sessions"

    #: Random opaque id. It is the JWT ``jti`` for normal sessions and the
    #: one-time reset token for password recovery.
    id = Column(String(64), primary_key=True)
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    purpose = Column(String(20), nullable=False, default="session")
    csrf_token = Column(String(64), nullable=False)
    ip_address = Column(String(64), nullable=True)
    user_agent = Column(String(500), nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    last_seen_at = Column(DateTime(timezone=True), nullable=False, default=_now)
    expires_at = Column(DateTime(timezone=True), nullable=True)
    revoked_at = Column(DateTime(timezone=True), nullable=True)

    user = relationship("User", back_populates="security_sessions")


class ActivityLog(Base):
    """Append-only security event log read by the admin dashboard.

    There is intentionally no update or delete route. On PostgreSQL the
    migration adds a trigger that refuses UPDATE and DELETE outright.
    """

    __tablename__ = "activity_log"

    id = Column(Integer, primary_key=True)
    event_type = Column(String(40), nullable=False, index=True)
    username_typed = Column(String(255), nullable=True, index=True)
    user_id = Column(
        Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    ip_address = Column(String(64), nullable=True, index=True)
    user_agent = Column(String(500), nullable=True)
    details = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now, index=True)

    __table_args__ = (Index("ix_activity_event_time", "event_type", "created_at"),)


class SecurityFlag(Base):
    """A finding written by scripts/monitor.py."""

    __tablename__ = "security_flags"

    id = Column(Integer, primary_key=True)
    pattern = Column(String(40), nullable=False)
    severity = Column(String(10), nullable=False)
    target = Column(String(255), nullable=False)
    details = Column(Text, nullable=True)
    flag_date = Column(Date, nullable=False)
    created_at = Column(DateTime(timezone=True), nullable=False, default=_now)

    __table_args__ = (
        UniqueConstraint(
            "pattern", "target", "flag_date", name="uq_security_flags_day"
        ),
    )
