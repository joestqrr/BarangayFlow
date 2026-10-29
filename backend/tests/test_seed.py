"""Cabadbaran City seed test — 31 barangays, only 5 open for registration."""

from models import Barangay, DocumentType, User, role_name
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


def test_seed_is_idempotent(db):
    first = seed_all(db)
    second = seed_all(db)
    assert first == second
    assert db.query(Barangay).count() == 31
    assert db.query(User).count() == 6
    assert db.query(DocumentType).count() == 15
