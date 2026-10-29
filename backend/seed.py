"""Fictional seed data for local demo. Never use real resident PII.

Phase A seeds the whole Cabadbaran City directory (31 barangays) so the public
list is accurate, but only the pilot barangays accept registrations. Demo
accounts are fictional and local-development only.
"""

import re
import sys

from werkzeug.security import generate_password_hash

from database import SessionLocal
from models import (
    ROLE_ADMIN,
    ROLE_RESIDENT,
    ROLE_STAFF,
    ROLE_SUPER_ADMIN,
    Barangay,
    DocumentRequirement,
    DocumentType,
    ResidentProfile,
    Role,
    User,
)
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

# Demo-only passwords (local development, fictional accounts).
DEMO_PASSWORDS = {
    "maria.santos@example.com": "Resident123!",
    "alex.rivera@example.com": "Staff123!",
    "p9.admin@example.com": "Admin123!",
    "launion.resident@example.com": "Resident123!",
    "launion.staff@example.com": "Staff123!",
    "admin@example.com": "Admin123!",
}

# email, role, barangay name (None = platform-level), full name, address, contact
DEMO_USERS = (
    (
        "maria.santos@example.com",
        ROLE_RESIDENT,
        "Poblacion 9",
        "Maria Santos",
        "18 Sampaguita St., Poblacion 9",
        "0917 123 4567",
    ),
    ("alex.rivera@example.com", ROLE_STAFF, "Poblacion 9", None, None, None),
    ("p9.admin@example.com", ROLE_ADMIN, "Poblacion 9", None, None, None),
    (
        "launion.resident@example.com",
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

STARTER_DOCUMENT_TYPES = (
    (
        "Barangay Clearance",
        "Official certification of good standing within the barangay.",
        "To be confirmed",
        "2-3 business days (to be confirmed with barangay)",
        "Bring original ID at pickup. Wait for Ready for Pickup notice.",
        [
            ("Valid government ID", "Photo or scanned copy", True),
            ("Proof of residency", "Utility bill or barangay ID", True),
            ("Purpose of request", "A short description is enough", True),
        ],
    ),
    (
        "Certificate of Residency",
        "Certifies residency at the stated address.",
        "To be confirmed",
        "To be confirmed with barangay",
        "Bring original ID at pickup.",
        [
            ("Valid government ID", "Photo or scanned copy", True),
            ("Address confirmation", "Utility bill or lease", True),
        ],
    ),
    (
        "Certificate of Indigency",
        "Certifies indigency status for assistance applications.",
        "To be confirmed",
        "To be confirmed with barangay",
        "Bring original ID at pickup.",
        [
            ("Valid government ID", "Photo or scan", True),
            ("Brief purpose", "What the certificate is for", True),
        ],
    ),
)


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
    for email, role_name, barangay_name, full_name, address, contact in DEMO_USERS:
        barangay = barangays.get(barangay_name) if barangay_name else None
        barangay_id = barangay.id if barangay else None
        # Demo data must satisfy the same invariant as real signups.
        assert_user_barangay(role_name, barangay_id)

        user = db.query(User).filter_by(email=email).first()
        if user is None:
            user = User(
                email=email,
                password_hash=generate_password_hash(DEMO_PASSWORDS[email]),
                role_id=roles[role_name].id,
                barangay_id=barangay_id,
            )
            db.add(user)
            db.flush()
        else:
            if user.password_hash.startswith("NOT_SET_PHASE4:"):
                # Placeholder hashes from the Phase 3 seed.
                user.password_hash = generate_password_hash(DEMO_PASSWORDS[email])
            user.role_id = roles[role_name].id
            user.barangay_id = barangay_id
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
    db.flush()
    return users


def _seed_document_types(db, barangay) -> int:
    """Starter catalog for one barangay. Names are unique per barangay."""
    created = 0
    for name, desc, fee, proc, pickup, reqs in STARTER_DOCUMENT_TYPES:
        doc = (
            db.query(DocumentType)
            .filter_by(barangay_id=barangay.id, name=name)
            .first()
        )
        if doc is None:
            doc = DocumentType(
                barangay_id=barangay.id,
                name=name,
                description=desc,
                fee_note=fee,
                processing_time_note=proc,
                pickup_note=pickup,
                is_active=True,
            )
            db.add(doc)
            db.flush()
            created += 1
        for i, (label, detail, required) in enumerate(reqs):
            exists = (
                db.query(DocumentRequirement)
                .filter_by(document_type_id=doc.id, label=label)
                .first()
            )
            if exists is None:
                db.add(
                    DocumentRequirement(
                        document_type_id=doc.id,
                        label=label,
                        detail=detail,
                        is_required=required,
                        sort_order=i,
                    )
                )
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

        db.commit()
        return {
            "roles": len(roles),
            "barangays": len(barangays),
            "accepting_barangays": sum(
                1 for b in barangays.values() if b.accepting_registrations
            ),
            "users": len(users),
            "document_types": (
                db.query(DocumentType)
                .filter(DocumentType.barangay_id.in_([b.id for b in pilot]))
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
