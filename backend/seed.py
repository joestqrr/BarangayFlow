"""Fictional seed data for local demo. Never use real resident PII.

Phase A seeds the whole Cabadbaran City directory (31 barangays) so the public
list is accurate, but only the pilot barangays accept registrations. Demo
accounts are fictional and local-development only.

Phase B gives each pilot barangay a published catalog with its **own** form
fields and attachment slots (plan sections 5.3 and 13). Two barangays offering
"Barangay Clearance" ask for materially different things with zero code
changes — that is the point of the feature. Seeding is idempotent: a published
version is immutable, so a re-run never rewrites it.
"""

import os
import re
import sys
from datetime import datetime, timezone

from werkzeug.security import generate_password_hash

from dotenv import load_dotenv

load_dotenv()

from database import SessionLocal
from models import (
    ROLE_ADMIN,
    ROLE_RESIDENT,
    ROLE_STAFF,
    ROLE_SUPER_ADMIN,
    VERSION_DRAFT,
    VERSION_PUBLISHED,
    AuthQuestion,
    Barangay,
    DocumentType,
    DocumentTypeVersion,
    PasswordHistory,
    ResidentProfile,
    Role,
    User,
)
from services.it107 import AUTH_QUESTIONS
from services.tenancy import assert_user_barangay

# Cabadbaran City, Agusan del Norte, Caraga (Region XIII).
CITY = "Cabadbaran City"
PROVINCE = "Agusan del Norte"
REGION = "Caraga (Region XIII)"
CITY_PSGC = "160203000"

# (psgc_code, name) — the 31 barangays of Cabadbaran City, PSGC 160203000.
CABADBARAN_BARANGAYS = (
    ("160203002", "Antonio Luna"),
    ("160203005", "Bay-ang"),
    ("160203006", "Bayabas"),
    ("160203007", "Caasinan"),
    ("160203009", "Cabinet"),
    ("160203010", "Calamba"),
    ("160203011", "Calibunan"),
    ("160203012", "Comagascas"),
    ("160203013", "Concepcion"),
    ("160203014", "Del Pilar"),
    ("160203016", "Katugasan"),
    ("160203017", "Kauswagan"),
    ("160203018", "La Union"),
    ("160203019", "Mabini"),
    ("160203021", "Poblacion 1"),
    ("160203025", "Poblacion 2"),
    ("160203026", "Poblacion 3"),
    ("160203027", "Poblacion 4"),
    ("160203028", "Poblacion 5"),
    ("160203029", "Poblacion 6"),
    ("160203030", "Poblacion 7"),
    ("160203031", "Poblacion 8"),
    ("160203032", "Poblacion 9"),
    ("160203022", "Poblacion 10"),
    ("160203023", "Poblacion 11"),
    ("160203024", "Poblacion 12"),
    ("160203033", "Puting Bato"),
    ("160203037", "Sanghan"),
    ("160203038", "Soriano"),
    ("160203040", "Tolosa"),
    ("160203041", "Mahaba"),
)

# Only these five barangays are open for self-registration in the pilot.
# Everything else is active in the directory but closed to signup.
PILOT_PREFIXES = {
    "Poblacion 9": "POB9",
    "Poblacion 4": "POB4",
    "La Union": "LAU",
    "Sanghan": "SNGH",
    "Bay-ang": "BAY",
}

DEFAULT_PREFIX = "BF"

# Demo inboxes. Set these in .env to real addresses for the demo; the defaults
# keep the fictional seed and the test suite stable. The admin and the two
# residents are the accounts used in the live demo, so their inboxes are the
# ones that must be able to receive OTPs.
DEMO_ADMIN_EMAIL = (
    os.getenv("DEMO_ADMIN_EMAIL", "p9.admin@example.com").strip().lower()
    or "p9.admin@example.com"
)
DEMO_RESIDENT1_EMAIL = (
    os.getenv("DEMO_RESIDENT1_EMAIL", "maria.santos@example.com").strip().lower()
    or "maria.santos@example.com"
)
DEMO_RESIDENT2_EMAIL = (
    os.getenv("DEMO_RESIDENT2_EMAIL", "launion.resident@example.com").strip().lower()
    or "launion.resident@example.com"
)

# Demo-only passwords (local development, fictional accounts).
DEMO_PASSWORDS = {
    DEMO_RESIDENT1_EMAIL: "Resident123!",
    "alex.rivera@example.com": "Staff123!",
    DEMO_ADMIN_EMAIL: "Admin123!",
    DEMO_RESIDENT2_EMAIL: "Resident123!",
    "launion.staff@example.com": "Staff123!",
    "admin@example.com": "Admin123!",
}

# email, role, barangay name (None = platform-level), full name, address, contact
DEMO_USERS = (
    (
        DEMO_RESIDENT1_EMAIL,
        ROLE_RESIDENT,
        "Poblacion 9",
        "Maria Santos",
        "18 Sampaguita St., Poblacion 9",
        "0917 123 4567",
    ),
    ("alex.rivera@example.com", ROLE_STAFF, "Poblacion 9", None, None, None),
    (DEMO_ADMIN_EMAIL, ROLE_ADMIN, "Poblacion 9", None, None, None),
    (
        DEMO_RESIDENT2_EMAIL,
        ROLE_RESIDENT,
        "La Union",
        "Lito Manalo",
        "7 Mabini St., La Union",
        "0918 222 3333",
    ),
    ("launion.staff@example.com", ROLE_STAFF, "La Union", None, None, None),
    # Platform administrator: no barangay membership by design.
    ("admin@example.com", ROLE_SUPER_ADMIN, None, None, None, None),
)

# IT 107 demo accounts: a username and an ID Number are required to sign in
# through the secure flow. The security answers are all "Bantay" for the demo;
# they are still hashed exactly like a real registration.
DEMO_IT107 = {
    DEMO_RESIDENT1_EMAIL: ("mariasantos", "2023-0101", "Maria", "Santos"),
    "alex.rivera@example.com": ("alexrivera", "2023-0102", "Alex", "Rivera"),
    DEMO_ADMIN_EMAIL: ("p9admin", "2023-0103", "Poblacion", "Admin"),
    DEMO_RESIDENT2_EMAIL: ("litomanalo", "2023-0104", "Lito", "Manalo"),
    "launion.staff@example.com": ("launionstaff", "2023-0105", "La Union", "Staff"),
    "admin@example.com": ("platformadmin", "2023-0106", "Platform", "Admin"),
}
DEMO_SECURITY_ANSWER = "Bantay"

# Attachment-slot shortcuts. Every slot is fictional policy for the demo.
SLOT_VALID_ID = {
    "key": "valid_id",
    "label": "Valid government ID",
    "required": True,
    "max_mb": 5,
    "accept": ["jpg", "jpeg", "png", "pdf"],
}

# Per-barangay catalogs (plan section 13 Phase B). Keys are the admin-facing
# stable labels; the values are the published version 1 content, including the
# schema residents fill in. Two barangays differ on purpose.
CATALOGS = {
    "Poblacion 9": {
        "Barangay Clearance": {
            "name": "Barangay Clearance",
            "description": "Official certification of good standing within Barangay Poblacion 9.",
            "fee_note": "PHP 50.00 (demo; confirm with the barangay)",
            "processing_time_note": "2-3 business days",
            "eligibility_note": "Residents of Barangay Poblacion 9 only.",
            "pickup_note": "Bring an original ID at pickup. Wait for the Ready for Pickup notice.",
            "instructions": "Answer every required field, then attach a clear photo of your ID after submitting.",
            "schema": {
                "version": 1,
                "fields": [
                    {
                        "key": "purpose",
                        "type": "select",
                        "label": "Purpose of request",
                        "required": True,
                        "options": [
                            "Employment",
                            "Scholarship",
                            "Business permit",
                            "Other",
                        ],
                    },
                    {
                        "key": "complete_address",
                        "type": "textarea",
                        "label": "Complete address in the barangay",
                        "required": True,
                        "max_length": 200,
                    },
                    {
                        "key": "years_of_residency",
                        "type": "number",
                        "label": "Years of residency",
                        "required": True,
                    },
                    {
                        "key": "birthdate",
                        "type": "date",
                        "label": "Birthdate",
                        "required": True,
                    },
                    {
                        "key": "information_is_true",
                        "type": "checkbox",
                        "label": "I certify the information above is true",
                        "required": True,
                    },
                ],
                "attachments": [
                    SLOT_VALID_ID,
                    {
                        "key": "proof_of_residency",
                        "label": "Proof of residency",
                        "required": False,
                        "max_mb": 5,
                        "accept": ["jpg", "jpeg", "png", "pdf"],
                    },
                ],
            },
        },
        "Certificate of Residency": {
            "name": "Certificate of Residency",
            "description": "Certifies residency at the stated address in Poblacion 9.",
            "fee_note": "PHP 30.00 (demo; confirm with the barangay)",
            "processing_time_note": "1-2 business days",
            "eligibility_note": "Residents of Barangay Poblacion 9 only.",
            "pickup_note": "Bring an original ID at pickup.",
            "instructions": "Attach proof of residency after submitting.",
            "schema": {
                "version": 1,
                "fields": [
                    {
                        "key": "purpose",
                        "type": "select",
                        "label": "Purpose of request",
                        "required": True,
                        "options": ["School enrollment", "Employment", "Government assistance"],
                    },
                    {
                        "key": "complete_address",
                        "type": "textarea",
                        "label": "Complete address in the barangay",
                        "required": True,
                        "max_length": 200,
                    },
                    {
                        "key": "months_of_residency",
                        "type": "number",
                        "label": "Months of residency",
                        "required": True,
                    },
                ],
                "attachments": [
                    SLOT_VALID_ID,
                    {
                        "key": "proof_of_residency",
                        "label": "Proof of residency (bill or barangay ID)",
                        "required": True,
                        "max_mb": 5,
                        "accept": ["jpg", "jpeg", "png", "pdf"],
                    },
                ],
            },
        },
        "Certificate of Indigency": {
            "name": "Certificate of Indigency",
            "description": "Certifies indigency status for assistance applications.",
            "fee_note": "Free (demo; confirm with the barangay)",
            "processing_time_note": "3-5 business days",
            "eligibility_note": "Low-income residents of Barangay Poblacion 9.",
            "pickup_note": "Bring an original ID at pickup.",
            "instructions": "Attach a valid ID after submitting.",
            "schema": {
                "version": 1,
                "fields": [
                    {
                        "key": "purpose",
                        "type": "select",
                        "label": "Purpose of request",
                        "required": True,
                        "options": ["Medical assistance", "Educational assistance", "Other"],
                    },
                    {
                        "key": "monthly_income",
                        "type": "number",
                        "label": "Monthly household income (PHP)",
                        "required": True,
                    },
                    {
                        "key": "household_size",
                        "type": "number",
                        "label": "Number of people in the household",
                        "required": False,
                    },
                ],
                "attachments": [SLOT_VALID_ID],
            },
        },
    },
    "La Union": {
        # Same service name as Poblacion 9, different requirements and policy.
        "Barangay Clearance": {
            "name": "Barangay Clearance",
            "description": "Barangay La Union clearance for employment and local transactions.",
            "fee_note": "PHP 75.00 (demo; confirm with the barangay)",
            "processing_time_note": "Same day if filed before 2:00 PM",
            "eligibility_note": "Residents of Barangay La Union only.",
            "pickup_note": "Claim at the barangay hall window 2.",
            "instructions": "La Union requires a cedula copy and a photo of your barangay ID.",
            "schema": {
                "version": 1,
                "fields": [
                    {
                        "key": "purpose",
                        "type": "text",
                        "label": "Purpose of request",
                        "required": True,
                        "max_length": 120,
                    },
                    {
                        "key": "contact_number",
                        "type": "text",
                        "label": "Contact number",
                        "required": True,
                        "max_length": 30,
                    },
                    {
                        "key": "years_in_barangay",
                        "type": "number",
                        "label": "Years living in La Union",
                        "required": False,
                    },
                    {
                        "key": "release_mode",
                        "type": "select",
                        "label": "How will you claim it?",
                        "required": True,
                        "options": ["Pick up at barangay hall", "Authorized representative"],
                    },
                ],
                "attachments": [
                    {
                        "key": "barangay_id_photo",
                        "label": "Photo of your barangay ID",
                        "required": True,
                        "max_mb": 3,
                        "accept": ["jpg", "jpeg", "png"],
                    },
                    {
                        "key": "cedula_copy",
                        "label": "Copy of your cedula",
                        "required": True,
                        "max_mb": 5,
                        "accept": ["jpg", "jpeg", "png", "pdf"],
                    },
                ],
            },
        },
        "Certificate of Residency": {
            "name": "Certificate of Residency",
            "description": "Certifies residency in Barangay La Union.",
            "fee_note": "PHP 40.00 (demo; confirm with the barangay)",
            "processing_time_note": "2 business days",
            "eligibility_note": "Residents of Barangay La Union only.",
            "pickup_note": "Claim at the barangay hall.",
            "instructions": "No file upload is required for residency in La Union.",
            "schema": {
                "version": 1,
                "fields": [
                    {
                        "key": "complete_address",
                        "type": "text",
                        "label": "Complete address",
                        "required": True,
                        "max_length": 200,
                    },
                    {
                        "key": "years_of_residency",
                        "type": "number",
                        "label": "Years of residency",
                        "required": True,
                    },
                ],
                "attachments": [
                    {
                        "key": "supporting_document",
                        "label": "Supporting document (optional)",
                        "required": False,
                        "max_mb": 5,
                        "accept": ["jpg", "jpeg", "png", "pdf"],
                    }
                ],
            },
        },
        "Certificate of Indigency": {
            "name": "Certificate of Indigency",
            "description": "Certifies indigency for assistance in Barangay La Union.",
            "fee_note": "Free (demo; confirm with the barangay)",
            "processing_time_note": "3 business days",
            "eligibility_note": "Low-income residents of Barangay La Union.",
            "pickup_note": "Claim at the barangay hall.",
            "instructions": "Attach a valid ID after submitting.",
            "schema": {
                "version": 1,
                "fields": [
                    {
                        "key": "household_income",
                        "type": "number",
                        "label": "Monthly household income (PHP)",
                        "required": True,
                    },
                    {
                        "key": "household_size",
                        "type": "number",
                        "label": "Number of people in the household",
                        "required": True,
                    },
                ],
                "attachments": [SLOT_VALID_ID],
            },
        },
    },
}

# A draft-only example so the admin editor has something to show: a proposed
# version 2 of Poblacion 9's Certificate of Indigency (published v1 stays live).
DRAFTS = {
    ("Poblacion 9", "Certificate of Indigency"): {
        "name": "Certificate of Indigency",
        "description": "Certifies indigency status for assistance applications.",
        "fee_note": "Free",
        "processing_time_note": "2 business days",
        "eligibility_note": "Low-income residents of Barangay Poblacion 9.",
        "pickup_note": "Bring an original ID at pickup.",
        "instructions": "Attach a valid ID after submitting. Draft: faster processing.",
        "schema": {
            "version": 1,
            "fields": [
                {
                    "key": "purpose",
                    "type": "select",
                    "label": "Purpose of request",
                    "required": True,
                    "options": ["Medical assistance", "Educational assistance", "Other"],
                },
                {
                    "key": "monthly_income",
                    "type": "number",
                    "label": "Monthly household income (PHP)",
                    "required": True,
                },
                {
                    "key": "household_size",
                    "type": "number",
                    "label": "Number of people in the household",
                    "required": True,
                },
                {
                    "key": "purok",
                    "type": "text",
                    "label": "Purok or sitio",
                    "required": False,
                    "max_length": 120,
                },
            ],
            "attachments": [
                SLOT_VALID_ID,
                {
                    "key": "income_certificate",
                    "label": "Barangay income certificate (optional)",
                    "required": False,
                    "max_mb": 5,
                    "accept": ["jpg", "jpeg", "png", "pdf"],
                },
            ],
        },
    }
}

# The three pilot barangays without a bespoke catalog get the Poblacion 9 one,
# so every pilot barangay has a working, orderable service list.
GENERIC_CATALOG = "Poblacion 9"

# Per-barangay workflow (plan section 13 Phase C). Two pilot tenants run
# visibly different lifecycles with zero code changes: Poblacion 9 renames two
# statuses, La Union keeps the canonical wording but stops residents and staff
# from cancelling and asks for a remark on every approval for processing.
# Seeding never overwrites an existing configuration — an admin's published
# config is the authority after the first run.
WORKFLOW_CONFIGS = {
    "Poblacion 9": {
        "status_labels": {
            "Under Review": "For Review",
            "Ready for Pickup": "Ready for Claim",
        },
        "cancellation_enabled": True,
        "disabled_transitions": [],
        "required_remarks": {"Needs Correction": True, "Rejected": True},
    },
    "La Union": {
        "status_labels": {},
        "cancellation_enabled": False,
        "disabled_transitions": [],
        "required_remarks": {
            "Needs Correction": True,
            "Rejected": True,
            "Processing": True,
        },
    },
}

# Per-barangay identity policy (plan section 13 Phase D). These are
# **provisional**: plan §17 items 2–6 (mode, evidence set, reviewer, address
# strictness, retention) are the barangay's decisions, not the seed's. Until
# they are answered, this ships mock/demo data only — no real evidence is ever
# collected against these values.
VERIFICATION_POLICIES = {
    "Poblacion 9": {
        "mode": "all",
        # Same catalogue as the registration form, so a resident can send the
        # card they already registered with.
        "accepted_id_types": [
            "PhilSys / National ID",
            "UMID (SSS / GSIS)",
            "PhilHealth ID",
            "TIN (BIR)",
            "Driver's License (LTO)",
            "Philippine Passport",
            "Senior Citizen ID",
            "PWD ID",
            "Other government ID",
        ],
        "address_match_level": "municipality",
        "require_id_back": False,
        "require_selfie": False,
        "require_proof_of_residency": True,
        "precheck_enabled": False,
        "retention_days": 90,
    },
    # The second pilot proves the bypass path with no code change at all.
    "La Union": {"mode": "none"},
}


def slugify(name: str) -> str:
    """Directory slug, unique per city (``poblacion-9-cabadbaran``)."""
    slug = re.sub(r"[^a-z0-9]+", "-", (name or "").lower()).strip("-")
    return f"{slug}-cabadbaran"


def _seed_roles(db) -> dict:
    roles = {}
    for name, desc in [
        (ROLE_RESIDENT, "Barangay residents (self-register)"),
        (ROLE_STAFF, "Authorized barangay staff (provisioned)"),
        (ROLE_ADMIN, "Barangay administrators"),
        (ROLE_SUPER_ADMIN, "Platform administrators (no barangay)"),
    ]:
        role = db.query(Role).filter_by(name=name).first()
        if role is None:
            role = Role(name=name, description=desc)
            db.add(role)
            db.flush()
        roles[name] = role
    return roles


def _seed_barangays(db) -> dict:
    """Upsert the 31 Cabadbaran barangays. Idempotent on slug/psgc."""
    by_name = {}
    for psgc, name in CABADBARAN_BARANGAYS:
        slug = slugify(name)
        prefix = PILOT_PREFIXES.get(name, DEFAULT_PREFIX)
        accepting = name in PILOT_PREFIXES
        barangay = db.query(Barangay).filter_by(slug=slug).first()
        if barangay is None:
            barangay = db.query(Barangay).filter_by(psgc_code=psgc).first()
        if barangay is None:
            barangay = Barangay(
                name=name,
                slug=slug,
                psgc_code=psgc,
                city_municipality=CITY,
                province=PROVINCE,
                region=REGION,
                reference_prefix=prefix,
                is_active=True,
                accepting_registrations=accepting,
            )
            db.add(barangay)
            db.flush()
        else:
            # Keep the directory truthful on re-seed without touching
            # per-barangay policy blobs.
            barangay.name = name
            barangay.slug = slug
            barangay.psgc_code = psgc
            barangay.city_municipality = CITY
            barangay.province = PROVINCE
            barangay.region = REGION
            barangay.reference_prefix = prefix
            barangay.is_active = True
            barangay.accepting_registrations = accepting
        by_name[name] = barangay
    db.flush()
    return by_name


def _seed_users(db, roles, barangays) -> dict:
    users = {}
    now = datetime.now(timezone.utc)
    for email, role_name, barangay_name, full_name, address, contact in DEMO_USERS:
        barangay = barangays.get(barangay_name) if barangay_name else None
        barangay_id = barangay.id if barangay else None
        # Demo data must satisfy the same invariant as real signups.
        assert_user_barangay(role_name, barangay_id)
        username, id_number, first_name, family_name = DEMO_IT107.get(
            email, (None, None, None, None)
        )

        user = db.query(User).filter_by(email=email).first()
        if user is None and username:
            # Re-running the seed after changing DEMO_*_EMAIL must update the
            # existing demo account, not create a second row that collides on
            # the unique username.
            user = db.query(User).filter_by(username=username).first()
            if user is not None:
                user.email = email
        if user is None:
            user = User(
                email=email,
                password_hash=generate_password_hash(DEMO_PASSWORDS[email]),
                role_id=roles[role_name].id,
                barangay_id=barangay_id,
                username=username,
                id_number=id_number,
                first_name=first_name,
                family_name=family_name,
                email_verified=True,
                consent_version="privacy-2026-11",
                consent_at=now,
            )
            db.add(user)
            db.flush()
        else:
            if user.password_hash.startswith("NOT_SET_PHASE4:"):
                # Placeholder hashes from the Phase 3 seed.
                user.password_hash = generate_password_hash(DEMO_PASSWORDS[email])
            user.role_id = roles[role_name].id
            user.barangay_id = barangay_id
            user.username = username or user.username
            user.id_number = id_number or user.id_number
            user.first_name = first_name or user.first_name
            user.family_name = family_name or user.family_name
            user.email_verified = True
            if not user.consent_version:
                user.consent_version = "privacy-2026-11"
                user.consent_at = now
            db.flush()
        users[email] = user
        if full_name and getattr(user, "resident_profile", None) is None:
            db.add(
                ResidentProfile(
                    user_id=user.id,
                    full_name=full_name,
                    address=address or "",
                    contact_number=contact,
                )
            )

        # IT 107: every demo account can use the secure flow, including the
        # forgot-password questions. Re-running the seed never duplicates them.
        if db.query(PasswordHistory).filter_by(user_id=user.id).count() == 0:
            db.add(PasswordHistory(user_id=user.id, password_hash=user.password_hash))
        for question in AUTH_QUESTIONS:
            exists = (
                db.query(AuthQuestion)
                .filter_by(user_id=user.id, question_key=question["key"])
                .first()
            )
            if exists is None:
                db.add(
                    AuthQuestion(
                        user_id=user.id,
                        question_key=question["key"],
                        question_text=question["text"],
                        answer_hash=generate_password_hash(
                            DEMO_SECURITY_ANSWER.lower()
                        ),
                    )
                )
    db.flush()
    return users


def _next_version_number(db, doc) -> int:
    latest = (
        db.query(DocumentTypeVersion)
        .filter_by(document_type_id=doc.id)
        .order_by(DocumentTypeVersion.version_number.desc())
        .first()
    )
    return (latest.version_number + 1) if latest else 1


def _publish_version(db, doc, content: dict, now) -> DocumentTypeVersion:
    version = DocumentTypeVersion(
        document_type_id=doc.id,
        version_number=_next_version_number(db, doc),
        status=VERSION_PUBLISHED,
        schema=content["schema"],
        published_at=now,
        created_at=now,
        **{
            field: content.get(field)
            for field in (
                "name",
                "description",
                "fee_note",
                "processing_time_note",
                "eligibility_note",
                "pickup_note",
                "instructions",
            )
        },
    )
    db.add(version)
    db.flush()
    doc.published_version_id = version.id
    return version


def _create_draft(db, doc, content: dict, now) -> DocumentTypeVersion:
    version = DocumentTypeVersion(
        document_type_id=doc.id,
        version_number=_next_version_number(db, doc),
        status=VERSION_DRAFT,
        schema=content["schema"],
        created_at=now,
        **{
            field: content.get(field)
            for field in (
                "name",
                "description",
                "fee_note",
                "processing_time_note",
                "eligibility_note",
                "pickup_note",
                "instructions",
            )
        },
    )
    db.add(version)
    db.flush()
    return version


def _seed_document_types(db, barangay) -> int:
    """Published catalog for one barangay (plan section 13 Phase B).

    Idempotent: an existing published version is never rewritten, because
    published versions are immutable and old requests point at them.
    """
    catalog = CATALOGS.get(barangay.name)
    if catalog is None:
        catalog = CATALOGS[GENERIC_CATALOG]
    now = datetime.now(timezone.utc)
    created = 0
    for type_name, content in catalog.items():
        doc = (
            db.query(DocumentType)
            .filter_by(barangay_id=barangay.id, name=type_name)
            .first()
        )
        if doc is None:
            doc = DocumentType(
                barangay_id=barangay.id,
                name=type_name,
                is_active=True,
            )
            db.add(doc)
            db.flush()
            created += 1
        if doc.published_version_id is None:
            _publish_version(db, doc, content, now)
        draft_content = DRAFTS.get((barangay.name, type_name))
        if draft_content is not None:
            has_draft = (
                db.query(DocumentTypeVersion)
                .filter_by(document_type_id=doc.id, status=VERSION_DRAFT)
                .first()
            )
            if has_draft is None:
                _create_draft(db, doc, draft_content, now)
    return created


def _seed_workflow_configs(db, barangays) -> int:
    """Publish a workflow configuration for each configured pilot barangay.

    Idempotent in the same way as ``_seed_document_types``: an existing
    configuration is never overwritten, because an admin may have published
    one and the seed is not an authority on a live tenant.

    Both configs are validated *at seed time* with the same rules the API
    enforces, so a bad seed fails loudly here instead of shipping a
    configuration that strands requests.
    """
    from services import workflow

    created = 0
    for name, raw in WORKFLOW_CONFIGS.items():
        barangay = barangays.get(name)
        if barangay is None:  # pragma: no cover - the directory always has them
            raise RuntimeError(f"Seed workflow config for unknown barangay {name!r}.")
        if barangay.workflow_config is not None:
            continue
        config, errors = workflow.validate_config(raw, db, barangay.id)
        if errors:
            raise RuntimeError(
                f"Seed workflow config for {name!r} is invalid: {errors}"
            )
        stranded = workflow.stranding_errors(db, barangay.id, config)
        if stranded:
            raise RuntimeError(
                f"Seed workflow config for {name!r} would strand requests: {stranded}"
            )
        barangay.workflow_config = config
        created += 1
    db.flush()
    return created


def _seed_verification_policies(db, barangays) -> int:
    """Publish an identity policy for each configured pilot barangay.

    Provisional by design (plan §17 items 2–6 are still open): the point of
    seeding *two different* policies is to prove the capability needs no code
    change to differ per barangay. Poblacion 9 requires a check for every
    request; La Union requires none, which keeps the bypass path exercised on
    every demo run.

    Same discipline as ``_seed_workflow_configs``: never overwrite a policy an
    admin published, and validate at seed time so a bad seed fails loudly.
    """
    from services import verification

    created = 0
    for name, raw in VERIFICATION_POLICIES.items():
        barangay = barangays.get(name)
        if barangay is None:  # pragma: no cover - the directory always has them
            raise RuntimeError(f"Seed identity policy for unknown barangay {name!r}.")
        if barangay.verification_policy is not None:
            continue
        policy, errors = verification.validate_policy(raw, db, barangay.id)
        if errors:
            raise RuntimeError(f"Seed identity policy for {name!r} is invalid: {errors}")
        barangay.verification_policy = policy
        # Keep the demo data coherent: residents of a gated barangay must not
        # sit at `not_required`, which would look like a dead end in the app.
        verification.apply_policy_reconciliation(db, barangay.id, policy)
        created += 1
    db.flush()
    return created


def seed_all(db=None):
    close = False
    if db is None:
        db = SessionLocal()
        close = True
    try:
        roles = _seed_roles(db)
        barangays = _seed_barangays(db)
        users = _seed_users(db, roles, barangays)

        pilot = [barangays[name] for name in PILOT_PREFIXES]
        for barangay in pilot:
            _seed_document_types(db, barangay)
        _seed_workflow_configs(db, barangays)
        _seed_verification_policies(db, barangays)

        db.commit()
        return {
            "roles": len(roles),
            "barangays": len(barangays),
            "accepting_barangays": sum(
                1 for b in barangays.values() if b.accepting_registrations
            ),
            "users": len(users),
            # A total, not "created this run": re-seeding must report the same
            # numbers, which is what test_seed asserts.
            "workflow_configs": sum(
                1 for b in barangays.values() if b.workflow_config is not None
            ),
            # Phase D: policies are data, so the count is too.
            "verification_policies": sum(
                1 for b in barangays.values() if b.verification_policy is not None
            ),
            "document_types": (
                db.query(DocumentType)
                .filter(DocumentType.barangay_id.in_([b.id for b in pilot]))
                .count()
            ),
            "document_type_versions": (
                db.query(DocumentTypeVersion)
                .filter(
                    DocumentTypeVersion.document_type_id.in_(
                        db.query(DocumentType.id).filter(
                            DocumentType.barangay_id.in_([b.id for b in pilot])
                        )
                    )
                )
                .count()
            ),
        }
    finally:
        if close:
            db.close()


if __name__ == "__main__":
    from database import init_db

    init_db()
    result = seed_all()
    print(f"seeded: {result}")
    sys.exit(0)
