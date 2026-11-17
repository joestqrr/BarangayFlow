"""Government ID types — one number shape per issuer, fictional data only.

The form asks which ID the resident is holding and then accepts that ID's
printed shape. These tests pin the shapes and the round trip through
registration, because a wrong pattern silently rejects a real resident.
"""

from __future__ import annotations

import pytest

from config import Config
from models import ResidentProfile, User
from services.it107 import (
    GOV_ID_BY_KEY,
    GOV_ID_TYPES,
    validate_government_id,
    validate_government_id_type,
    validate_registration,
)
from tests.factories import default_barangay, seed_roles


@pytest.fixture(autouse=True)
def _it107(monkeypatch):
    monkeypatch.setenv("IT107_ENFORCE", "1")
    monkeypatch.setenv("RECAPTCHA_ENABLED", "0")
    monkeypatch.setattr(Config, "RATELIMIT_AUTH_PER_MINUTE", 1000, raising=False)


def _registration(**overrides) -> dict:
    data = {
        "first_name": "Juan",
        "middle_name": "Carlo",
        "family_name": "Dela Cruz",
        "name_extension": "",
        "birthdate": "1990-05-10",
        "street": "12 Mabini St",
        "barangay_name": "Poblacion",
        "municipality": "Cabadbaran City",
        "province": "Agusan Del Norte",
        "country": "Philippines",
        "zip_code": "8600",
        "email": "juan@example.com",
        "username": "juandelacruz",
        "password": "StrongPass1!",
        "re_enter_password": "StrongPass1!",
        "civil_status": "Single",
        "purok": "Purok 1",
        "years_of_residency": 5,
        "government_id_type": "philsys",
        "government_id": "1234-5678-9012-3456",
        "contact_number": "09171234567",
        "household_size": 4,
        "answers": {"3": "Mrs Santos", "6": "Bahay Kubo", "8": "Adobo"},
        "consent": True,
        "consent_version": "privacy-2026-11",
        "barangay_id": 1,
    }
    data.update(overrides)
    return data


def test_every_type_has_one_shape_and_one_label():
    keys = [spec["key"] for spec in GOV_ID_TYPES]
    assert len(keys) == len(set(keys))
    assert set(keys) == set(GOV_ID_BY_KEY)
    for spec in GOV_ID_TYPES:
        assert spec["label"] and spec["number_label"]
        assert spec["hint"] and spec["pattern"]
        # Auto-formatting only works for a pure-digit number.
        if spec["groups"]:
            assert sum(spec["groups"]) > 0


@pytest.mark.parametrize(
    "id_type,value",
    [
        ("philsys", "1234-5678-9012-3456"),
        ("umid", "0123-1234567-1"),
        ("philhealth", "12-123456789-1"),
        ("tin", "123-456-789"),
        ("drivers_license", "N01-23-456789"),
        ("passport", "P1234567A"),
        ("passport", "AB1234567"),
        ("senior_citizen", "SC-2024-00123"),
        ("pwd", "PWD 2024 00123"),
        ("other", "PRC-0123456"),
    ],
)
def test_accepts_the_printed_shape(id_type, value):
    cleaned, error = validate_government_id(value, id_type)
    assert error is None
    assert cleaned == value


@pytest.mark.parametrize(
    "id_type,value",
    [
        # The old generic shape is no longer anybody's format.
        ("philsys", "12-123456789-1"),
        ("philsys", "1234-5678-9012-345"),
        ("umid", "123456789012"),
        ("philhealth", "1234-5678-9012"),
        ("tin", "123-456-789-00000"),
        ("drivers_license", "N0123456789"),
        ("passport", "P1234567"),
        ("senior_citizen", "A"),  # too short to be a number
    ],
)
def test_rejects_a_number_that_is_not_that_ids_shape(id_type, value):
    cleaned, error = validate_government_id(value, id_type)
    assert cleaned is None
    assert error == (
        f"{GOV_ID_BY_KEY[id_type]['number_label']} must look like "
        f"{GOV_ID_BY_KEY[id_type]['hint']}."
    )


def test_lto_and_passport_numbers_are_stored_uppercase():
    assert validate_government_id("n01-23-456789", "drivers_license")[0] == "N01-23-456789"
    assert validate_government_id("p1234567a", "passport")[0] == "P1234567A"


def test_the_type_itself_is_required_and_must_be_known():
    assert validate_government_id_type("")[1] == (
        "Choose the kind of government ID you will enter."
    )
    assert validate_government_id_type("voters")[1] == (
        "Choose a valid kind of government ID."
    )
    assert validate_government_id_type("philsys") == ("philsys", None)


def test_registration_reports_the_type_and_the_number_separately():
    _, errors = validate_registration(_registration(government_id_type=""))
    fields = {e["field"] for e in errors}
    assert "government_id_type" in fields
    # One actionable message per step, not two about the same field pair.
    assert "government_id" not in fields
    assert all("look like" not in e["message"] for e in errors)


def test_a_philsys_number_no_longer_passes_as_philhealth():
    _, errors = validate_registration(
        _registration(government_id_type="philhealth")
    )
    messages = [e["message"] for e in errors]
    assert (
        "PhilHealth Number must look like 00-000000000-0." in messages
    )


def test_registration_stores_the_type_and_the_number(client, db, monkeypatch):
    monkeypatch.setattr("services.otp.mailer.send_otp", lambda *a, **k: True)
    roles = seed_roles(db)
    barangay = default_barangay(db)
    assert roles  # roles are seeded by the factory
    res = client.post(
        "/api/secure/register",
        json=_registration(barangay_id=barangay.id, username="juandelacruz"),
    )
    assert res.status_code == 200, res.json()

    user = db.query(User).filter_by(username="juandelacruz").first()
    profile = db.query(ResidentProfile).filter_by(user_id=user.id).first()
    assert profile.government_id_type == "philsys"
    assert profile.government_id_last4 == "3456"


def test_config_publishes_the_shapes_the_client_formats(client):
    res = client.get("/api/secure/config")
    assert res.status_code == 200
    types = res.json()["data"]["government_id_types"]
    by_key = {entry["key"]: entry for entry in types}
    assert list(by_key) == [spec["key"] for spec in GOV_ID_TYPES]
    assert by_key["philsys"]["groups"] == [4, 4, 4, 4]
    assert by_key["philsys"]["pattern"] == r"^\d{4}-\d{4}-\d{4}-\d{4}$"
    assert by_key["passport"]["groups"] is None
