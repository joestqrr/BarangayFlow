"""Shared fictional fixtures for the backend tests.

Phase A makes every non-``super_admin`` account belong to a barangay and every
tenant-owned row carry ``barangay_id``. These helpers keep that boilerplate in
one place so a test can never accidentally create an unowned account or a
document type with no tenant.

Fictional data only — never real resident PII.
"""

from models import Barangay, DocumentType, ResidentProfile, Role, User
from services.auth import hash_password

CITY = "Cabadbaran City"
PROVINCE = "Agusan del Norte"
REGION = "Caraga (Region XIII)"

# The first pilot barangay: the default tenant for most tests.
DEFAULT_SLUG = "poblacion-9-cabadbaran"
DEFAULT_NAME = "Poblacion 9"
DEFAULT_PSGC = "160203032"
# ``BF`` keeps the historical reference-number shape in existing tests.
DEFAULT_PREFIX = "BF"

SECOND_SLUG = "la-union-cabadbaran"
SECOND_NAME = "La Union"
SECOND_PSGC = "160203018"
SECOND_PREFIX = "LAU"

ROLE_NAMES = ("resident", "staff", "admin", "super_admin")


def make_barangay(
    db,
    name=DEFAULT_NAME,
    slug=DEFAULT_SLUG,
    psgc_code=DEFAULT_PSGC,
    reference_prefix=DEFAULT_PREFIX,
    accepting_registrations=True,
    is_active=True,
):
    """Get-or-create a barangay. Returns the row."""
    existing = db.query(Barangay).filter_by(slug=slug).first()
    if existing is not None:
        return existing
    barangay = Barangay(
        name=name,
        slug=slug,
        psgc_code=psgc_code,
        city_municipality=CITY,
        province=PROVINCE,
        region=REGION,
        reference_prefix=reference_prefix,
        is_active=is_active,
        accepting_registrations=accepting_registrations,
    )
    db.add(barangay)
    db.commit()
    return barangay


def default_barangay(db):
    return make_barangay(db)


def second_barangay(db):
    return make_barangay(
        db,
        name=SECOND_NAME,
        slug=SECOND_SLUG,
        psgc_code=SECOND_PSGC,
        reference_prefix=SECOND_PREFIX,
    )


def closed_barangay(db, name="Bayabas", slug="bayabas-cabadbaran",
                    psgc_code="160203006"):
    return make_barangay(
        db,
        name=name,
        slug=slug,
        psgc_code=psgc_code,
        accepting_registrations=False,
    )


def seed_roles(db):
    roles = {}
    for name in ROLE_NAMES:
        role = db.query(Role).filter_by(name=name).first()
        if role is None:
            role = Role(name=name, description="test")
            db.add(role)
            db.flush()
        roles[name] = role
    return roles


def make_user(
    db,
    email,
    password="Password123",
    role_name="resident",
    barangay=None,
    permissions=None,
    is_active=True,
):
    """Create a user. Non-super_admin roles always get a barangay."""
    roles = seed_roles(db)
    if role_name != "super_admin":
        if barangay is None:
            barangay = default_barangay(db)
        barangay_id = barangay.id
    else:
        barangay_id = None
    user = User(
        email=email,
        password_hash=hash_password(password),
        role_id=roles[role_name].id,
        barangay_id=barangay_id,
        permissions=permissions,
        is_active=is_active,
    )
    db.add(user)
    db.commit()
    return user


def make_resident(
    db, email, password, full_name, address="1 Test St.", barangay=None
):
    user = make_user(db, email, password, "resident", barangay=barangay)
    db.add(ResidentProfile(user_id=user.id, full_name=full_name, address=address))
    db.commit()
    return user


def make_document_type(db, name="Barangay Clearance", barangay=None, **kwargs):
    if barangay is None:
        barangay = default_barangay(db)
    doc = DocumentType(barangay_id=barangay.id, name=name, **kwargs)
    db.add(doc)
    db.commit()
    return doc
