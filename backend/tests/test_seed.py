"""Cabadbaran City seed test — 31 barangays, only 5 open for registration."""

from models import (
    VERSION_DRAFT,
    VERSION_PUBLISHED,
    Barangay,
    DocumentType,
    DocumentTypeVersion,
    User,
    role_name,
)
from seed import CABADBARAN_BARANGAYS, PILOT_PREFIXES, seed_all

EXPECTED_ACCEPTING = {
    "Poblacion 9",
    "Poblacion 4",
    "La Union",
    "Sanghan",
    "Bay-ang",
}


def test_seed_creates_all_31_barangays(db):
    result = seed_all(db)
    assert result["barangays"] == 31
    assert result["accepting_barangays"] == 5
    assert db.query(Barangay).count() == 31

    rows = db.query(Barangay).all()
    names = {b.name for b in rows}
    codes = {b.psgc_code for b in rows}
    assert names == {name for _code, name in CABADBARAN_BARANGAYS}
    assert codes == {code for code, _name in CABADBARAN_BARANGAYS}
    assert len(codes) == 31
    for barangay in rows:
        assert barangay.city_municipality == "Cabadbaran City"
        assert barangay.province == "Agusan del Norte"
        assert barangay.region == "Caraga (Region XIII)"
        assert barangay.is_active is True
        assert barangay.slug.endswith("-cabadbaran")


def test_only_the_five_pilot_barangays_accept_registrations(db):
    seed_all(db)
    accepting = {
        b.name
        for b in db.query(Barangay).filter(Barangay.accepting_registrations.is_(True))
    }
    assert accepting == EXPECTED_ACCEPTING
    assert set(PILOT_PREFIXES) == EXPECTED_ACCEPTING

    # The rest are visible but closed.
    closed = db.query(Barangay).filter(
        Barangay.accepting_registrations.is_(False)
    ).all()
    assert len(closed) == 26
    assert all(b.is_active for b in closed)

    # Reference prefixes are unique per pilot barangay.
    prefixes = [
        b.reference_prefix
        for b in db.query(Barangay).filter(Barangay.accepting_registrations.is_(True))
    ]
    assert len(set(prefixes)) == 5


def test_seed_demo_users_and_tenant_isolation(db):
    seed_all(db)

    def user(email):
        return db.query(User).filter_by(email=email).first()

    def barangay_of(email):
        return user(email).barangay.name

    # Poblacion 9: resident, staff, barangay admin.
    assert barangay_of("maria.santos@example.com") == "Poblacion 9"
    assert role_name(user("maria.santos@example.com")) == "resident"
    assert barangay_of("alex.rivera@example.com") == "Poblacion 9"
    assert role_name(user("alex.rivera@example.com")) == "staff"
    assert barangay_of("p9.admin@example.com") == "Poblacion 9"
    assert role_name(user("p9.admin@example.com")) == "admin"

    # La Union: a resident and a staff member, to prove isolation.
    assert barangay_of("launion.resident@example.com") == "La Union"
    assert role_name(user("launion.resident@example.com")) == "resident"
    assert barangay_of("launion.staff@example.com") == "La Union"
    assert role_name(user("launion.staff@example.com")) == "staff"

    # Platform administrator: no barangay at all.
    platform = user("admin@example.com")
    assert role_name(platform) == "super_admin"
    assert platform.barangay_id is None

    # Every non-super_admin account has a barangay.
    for row in db.query(User).all():
        if role_name(row) != "super_admin":
            assert row.barangay_id is not None, row.email


def test_seed_starter_catalog_is_per_barangay(db):
    seed_all(db)
    by_name = {b.name: b for b in db.query(Barangay).all()}
    p9 = by_name["Poblacion 9"]
    la_union = by_name["La Union"]

    p9_types = db.query(DocumentType).filter_by(barangay_id=p9.id).all()
    lu_types = db.query(DocumentType).filter_by(barangay_id=la_union.id).all()
    assert len(p9_types) == 3
    assert len(lu_types) == 3
    # Same service name in two barangays must not collide.
    assert {t.name for t in p9_types} == {t.name for t in lu_types}
    assert p9_types[0].id != lu_types[0].id

    # Non-pilot barangays have an empty catalog until they are onboarded.
    bayabas = by_name["Bayabas"]
    assert db.query(DocumentType).filter_by(barangay_id=bayabas.id).count() == 0


# --------------------------------------------------------------------------
# Phase B: published catalogs that actually differ
# --------------------------------------------------------------------------

def _published(db, doc):
    return db.get(DocumentTypeVersion, doc.published_version_id)


def _type_by_name(db, barangay, name):
    return db.query(DocumentType).filter_by(barangay_id=barangay.id, name=name).one()


def test_seeded_catalogs_are_published(db):
    seed_all(db)
    by_name = {b.name: b for b in db.query(Barangay).all()}
    for barangay_name in PILOT_PREFIXES:
        barangay = by_name[barangay_name]
        docs = db.query(DocumentType).filter_by(barangay_id=barangay.id).all()
        assert docs, barangay_name
        for doc in docs:
            version = _published(db, doc)
            assert version is not None, (barangay_name, doc.name)
            assert version.status == VERSION_PUBLISHED
            assert version.version_number == 1
            assert version.published_at is not None
            assert version.schema["version"] == 1
    # Every published version belongs to its own type (the circular pointer).
    for version in db.query(DocumentTypeVersion).all():
        owner = db.get(DocumentType, version.document_type_id)
        assert owner is not None
        assert version.status != VERSION_PUBLISHED or owner.published_version_id is not None


def test_two_barangays_publish_materially_different_requirements(db):
    """The Phase B exit criterion: different asks, zero code changes."""
    seed_all(db)
    by_name = {b.name: b for b in db.query(Barangay).all()}

    p9_clearance = _published(db, _type_by_name(db, by_name["Poblacion 9"], "Barangay Clearance"))
    lu_clearance = _published(db, _type_by_name(db, by_name["La Union"], "Barangay Clearance"))

    assert p9_clearance.name == lu_clearance.name == "Barangay Clearance"
    p9_fields = {f["key"]: f["type"] for f in p9_clearance.schema["fields"]}
    lu_fields = {f["key"]: f["type"] for f in lu_clearance.schema["fields"]}
    assert p9_fields != lu_fields
    assert p9_fields["purpose"] == "select"
    assert lu_fields["purpose"] == "text"
    assert "complete_address" in p9_fields
    assert "contact_number" in lu_fields
    assert "birthdate" in p9_fields and "birthdate" not in lu_fields

    p9_slots = {s["key"]: s for s in p9_clearance.schema["attachments"]}
    lu_slots = {s["key"]: s for s in lu_clearance.schema["attachments"]}
    assert set(p9_slots) != set(lu_slots)
    assert "valid_id" in p9_slots
    assert "cedula_copy" in lu_slots
    # Different policy for the same service: size cap and accepted types.
    assert lu_slots["barangay_id_photo"]["max_mb"] == 3
    assert lu_slots["barangay_id_photo"]["accept"] == ["jpg", "jpeg", "png"]
    # Fees/processing differ too and are preserved as historical terms.
    assert p9_clearance.fee_note != lu_clearance.fee_note
    assert p9_clearance.processing_time_note != lu_clearance.processing_time_note

    # A second service also differs between the two barangays.
    p9_residency = _published(
        db, _type_by_name(db, by_name["Poblacion 9"], "Certificate of Residency")
    )
    lu_residency = _published(
        db, _type_by_name(db, by_name["La Union"], "Certificate of Residency")
    )
    assert [f["key"] for f in p9_residency.schema["fields"]] != [
        f["key"] for f in lu_residency.schema["fields"]
    ]


def test_seed_ships_one_draft_for_the_admin_editor(db):
    seed_all(db)
    drafts = db.query(DocumentTypeVersion).filter_by(status=VERSION_DRAFT).all()
    assert len(drafts) == 1
    draft = drafts[0]
    owner = db.get(DocumentType, draft.document_type_id)
    assert owner.name == "Certificate of Indigency"
    assert owner.barangay.name == "Poblacion 9"
    # The live version is untouched and still published.
    published = _published(db, owner)
    assert published is not None
    assert published.status == VERSION_PUBLISHED
    assert draft.version_number == published.version_number + 1
    assert draft.name == "Certificate of Indigency"


def test_seed_is_idempotent(db):
    first = seed_all(db)
    second = seed_all(db)
    assert first == second
    assert db.query(Barangay).count() == 31
    assert db.query(User).count() == 6
    assert db.query(DocumentType).count() == 15
    # Phase B: 15 published versions + 1 draft, no duplicates on re-run.
    assert first["document_type_versions"] == 16
    # Phase D: two provisional identity policies, seeded once.
    assert first["verification_policies"] == 2
    assert db.query(DocumentTypeVersion).count() == 16
    assert db.query(DocumentTypeVersion).filter_by(status=VERSION_PUBLISHED).count() == 15


def test_seed_ships_two_provisional_identity_policies(db):
    """Plan §13 Phase D: two barangays, two materially different policies.

    Provisional until the owner answers plan §17 items 2–6 — but the capability
    must differ by data alone, with no code change.
    """
    result = seed_all(db)
    assert result["verification_policies"] == 2

    p9 = db.query(Barangay).filter_by(slug="poblacion-9-cabadbaran").first()
    la_union = db.query(Barangay).filter_by(slug="la-union-cabadbaran").first()

    assert p9.verification_policy["mode"] == "all"
    assert p9.verification_policy["require_proof_of_residency"] is True
    assert p9.verification_policy["retention_days"] == 90
    assert la_union.verification_policy["mode"] == "none"

    # The gated barangay cannot leave its residents at `not_required`, or the
    # app would show a dead end; the ungated one keeps it.
    residents = [u for u in db.query(User).filter_by(barangay_id=p9.id).all()]
    assert residents and all(
        u.verification_status != "not_required" for u in residents
    )
    others = db.query(User).filter_by(barangay_id=la_union.id).all()
    assert all(u.verification_status == "not_required" for u in others)
