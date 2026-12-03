"""IT 107 secure-flow tests — fictional data only.

These tests run with ``IT107_ENFORCE=1``. The original product suite runs with
it off so its legacy email+password tests keep their meaning.
"""

from __future__ import annotations

from datetime import datetime, timedelta, timezone

import pytest
from werkzeug.security import check_password_hash, generate_password_hash

from config import Config
from models import (
    ActivityLog,
    AuthQuestion,
    OtpCode,
    PasswordHistory,
    ResidentProfile,
    SecuritySession,
    User,
)
from services.auth import create_token, hash_password
from services.crypto import decrypt_field, encrypt_field
from services.it107 import D1, D2, IDLE_TIMEOUT_SECONDS, LOCKOUT_TIERS
from services.secure_session import create_session
from tests.factories import default_barangay, second_barangay, seed_roles


@pytest.fixture(autouse=True)
def _it107(monkeypatch):
    monkeypatch.setenv("IT107_ENFORCE", "1")
    monkeypatch.setenv("RECAPTCHA_ENABLED", "0")
    monkeypatch.setattr(Config, "RATELIMIT_AUTH_PER_MINUTE", 1000, raising=False)


def _payload(barangay_id: int, **overrides) -> dict:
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
        "government_id_type": "philhealth",
        "government_id": "12-123456789-1",
        "contact_number": "09171234567",
        "household_size": 4,
        "answers": {
            "3": "Mrs Santos",
            "6": "Bahay Kubo",
            "8": "Adobo",
        },
        "consent": True,
        "consent_version": "privacy-2026-11",
        "barangay_id": barangay_id,
    }
    data.update(overrides)
    return data


def _capture_otp(monkeypatch) -> list[dict]:
    sent: list[dict] = []

    def fake(to, code, purpose, minutes):
        sent.append({"to": to, "code": code, "purpose": purpose})
        return True

    monkeypatch.setattr("services.otp.mailer.send_otp", fake)
    return sent


def _seed(db):
    roles = seed_roles(db)
    return roles, default_barangay(db)


def _verified_user(db, password="StrongPass1!"):
    roles, barangay = _seed(db)
    user = User(
        email="juan@example.com",
        username="juandelacruz",
        id_number="2023-0147",
        first_name="Juan",
        family_name="Dela Cruz",
        password_hash=hash_password(password),
        role_id=roles["resident"].id,
        barangay_id=barangay.id,
        email_verified=True,
    )
    db.add(user)
    db.flush()
    db.add(
        ResidentProfile(
            user_id=user.id,
            full_name="Juan Dela Cruz",
            address="12 Mabini St, Poblacion",
            street="12 Mabini St",
            barangay_name="Poblacion",
            municipality="Cabadbaran City",
            province="Agusan Del Norte",
            country="Philippines",
            zip_code="8600",
            birthdate=datetime(1990, 5, 10).date(),
        )
    )
    db.add(
        AuthQuestion(
            user_id=user.id,
            question_key=3,
            question_text="Who was your favorite teacher in high school?",
            answer_hash=generate_password_hash("mrs santos"),
        )
    )
    db.add(PasswordHistory(user_id=user.id, password_hash=user.password_hash))
    db.commit()
    db.refresh(user)
    return user


def _admin_user(db):
    roles, barangay = _seed(db)
    user = User(
        email="admin@example.com",
        username="adminuser",
        id_number="2023-0999",
        first_name="Ada",
        family_name="Admin",
        password_hash=hash_password("AdminPass1!"),
        role_id=roles["admin"].id,
        barangay_id=barangay.id,
        email_verified=True,
    )
    db.add(user)
    db.commit()
    db.refresh(user)
    return user


def _session_headers(db, user):
    row, csrf = create_session(db, user, None)
    db.commit()
    return {
        "Authorization": f"Bearer {create_token(user, row.id)}",
        "X-CSRF-Token": csrf,
    }


def test_seed_values_match_student_number():
    assert (D1, D2) == (3, 2)
    # Section 8.3: tiers trip on the 3rd, 6th and 9th consecutive failure.
    # Durations derive from D1 (3), so 18 / 36 / 72 rather than the handout's
    # D1 = 4 example of 19 / 38 / 76.
    assert LOCKOUT_TIERS == ((3, 18), (6, 36), (9, 72))
    assert IDLE_TIMEOUT_SECONDS == 10


def test_registration_validation_uses_exact_messages(client, db):
    _roles, barangay = _seed(db)
    cases = [
        ({"first_name": "juan"}, "First letter of your name must be capital."),
        ({"family_name": "JUAN"}, "Do not use all capital letters."),
        ({"middle_name": "Ju4n"}, "Numbers are not allowed in Middle Name."),
        ({"family_name": "Juan!"}, "Special characters are not allowed in Family Name."),
        ({"first_name": "Juan  Carlo"}, "Double space is not allowed."),
        ({"first_name": "Juaaan"}, "Three consecutive identical letters are not allowed."),
        ({"email": "juan@"}, "Please enter a valid email address."),
        ({"birthdate": "2010-01-01"}, "You must be at least 18 years old to register."),
        ({"consent": False}, "You must agree to the Privacy Notice to register."),
    ]
    for overrides, expected in cases:
        res = client.post(
            "/api/secure/register", json=_payload(barangay.id, **overrides)
        )
        assert res.status_code == 422, (overrides, res.json())
        messages = [e["message"] for e in res.json()["errors"]]
        assert expected in messages, (overrides, messages)


def test_password_needs_every_character_class(client, db):
    """The refusal message promises four classes, so three must not pass.

    Before, a password with no symbol was accepted while the same message told
    the resident to add one — the UI could not honestly list the rules because
    the server was not enforcing them.
    """
    _roles, barangay = _seed(db)
    weak_but_long = [
        "lowercaseonly",      # no upper, no digit, no symbol
        "Lowercaseonly",      # no digit, no symbol
        "Lowercaseonly1",     # no symbol
        "UPPER1!lowercase",   # has all four — control, must pass
    ]
    for candidate in weak_but_long:
        res = client.post(
            "/api/secure/register",
            json=_payload(barangay.id, password=candidate,
                          re_enter_password=candidate),
        )
        messages = [e["message"] for e in res.json().get("errors", [])]
        if candidate == "UPPER1!lowercase":
            assert res.status_code == 200, messages
        else:
            assert res.status_code == 422, (candidate, messages)
            assert (
                "Password is too weak. Add uppercase, lowercase, a number and a symbol."
                in messages
            ), (candidate, messages)


def test_an_accented_letter_is_not_a_symbol(client, db):
    """`ch.isalnum()` is Unicode-aware, so "ü" is a letter, not a symbol.

    The client used an ASCII-only symbol test at first and ticked the
    "special character" rule for a password the server then refused. Keeping
    this pinned on the server side is what makes the two agree.
    """
    _roles, barangay = _seed(db)
    accented_only = "Passw0rd\u00fc\u00fc"  # 10 chars, no real symbol
    res = client.post(
        "/api/secure/register",
        json=_payload(barangay.id, password=accented_only,
                      re_enter_password=accented_only),
    )
    assert res.status_code == 422, res.json()
    messages = [e["message"] for e in res.json()["errors"]]
    assert (
        "Password is too weak. Add uppercase, lowercase, a number and a symbol."
        in messages
    ), messages

    # The same password with a real symbol is accepted.
    fixed = "Passw0rd\u00fc!"
    res = client.post(
        "/api/secure/register",
        json=_payload(barangay.id, password=fixed, re_enter_password=fixed),
    )
    assert res.status_code == 200, res.json()


def test_purok_options_follow_the_chosen_barangay(client, db, monkeypatch):
    _capture_otp(monkeypatch)
    _roles, _p9 = _seed(db)
    la_union = second_barangay(db)

    directory = {
        row["name"]: row for row in client.get("/api/barangays").json()["data"]
    }
    assert directory["Poblacion 9"]["purok_count"] == 5
    assert directory["La Union"]["purok_count"] == 12

    ok = client.post(
        "/api/secure/register",
        json=_payload(
            la_union.id,
            purok="Purok 12",
            email="launion12@example.com",
            username="launion12",
        ),
    )
    assert ok.status_code == 200, ok.json()

    too_high = client.post(
        "/api/secure/register",
        json=_payload(
            la_union.id,
            purok="Purok 13",
            email="launion13@example.com",
            username="launion13",
        ),
    )
    assert too_high.status_code == 422, too_high.json()
    errors = {e["field"]: e["message"] for e in too_high.json()["errors"]}
    assert errors["purok"] == "Please select a valid purok or zone."


def test_a_typed_name_extension_is_saved_exactly_as_typed(client, db, monkeypatch):
    """Handout 4.6: "Other" takes a typed suffix and stores it verbatim."""
    _capture_otp(monkeypatch)
    _roles, barangay = _seed(db)

    res = client.post(
        "/api/secure/register",
        json=_payload(barangay.id, name_extension="III"),
    )
    assert res.status_code == 200, res.json()
    user = db.query(User).filter_by(username="juandelacruz").first()
    assert user.name_extension == "III"


def test_a_typed_name_extension_is_never_added_to_the_dropdown(client, db, monkeypatch):
    from services.it107 import NAME_EXTENSION_OPTIONS

    _capture_otp(monkeypatch)
    _roles, barangay = _seed(db)
    client.post(
        "/api/secure/register",
        json=_payload(barangay.id, name_extension="IV"),
    )
    # The dropdown is a fixed list; a typed suffix never joins it.
    assert "IV" not in NAME_EXTENSION_OPTIONS
    config = client.get("/api/secure/config").json()["data"]
    assert "IV" not in config["name_extension_options"]


def test_name_extension_rejects_digits_and_overlong_input(client, db):
    _roles, barangay = _seed(db)
    cases = [
        ("Jr2", "Name Extension may contain letters, periods and spaces only."),
        ("A" * 11, "Name Extension must be at most 10 characters."),
    ]
    for value, expected in cases:
        res = client.post(
            "/api/secure/register",
            json=_payload(barangay.id, name_extension=value),
        )
        assert res.status_code == 422, res.json()
        errors = {e["field"]: e["message"] for e in res.json()["errors"]}
        assert errors["name_extension"] == expected


def test_lowercase_name_is_refused_with_the_handout_message(client, db, monkeypatch):
    _capture_otp(monkeypatch)
    _roles, barangay = _seed(db)

    res = client.post(
        "/api/secure/register",
        json=_payload(
            barangay.id,
            first_name="juan",
            middle_name="carlo",
            family_name="delarmente",
        ),
    )
    assert res.status_code == 422, res.json()
    errors = {e["field"]: e["message"] for e in res.json()["errors"]}
    assert errors["first_name"] == "First letter of your name must be capital."
    assert errors["middle_name"] == "First letter of your name must be capital."
    assert errors["family_name"] == "First letter of your name must be capital."
    assert db.query(User).filter_by(username="juandelacruz").first() is None


def test_a_capitalised_name_is_saved_exactly_as_typed(client, db, monkeypatch):
    _capture_otp(monkeypatch)
    _roles, barangay = _seed(db)

    res = client.post(
        "/api/secure/register",
        json=_payload(
            barangay.id,
            first_name="Juan",
            middle_name="Carlo",
            family_name="Delarmente",
        ),
    )
    assert res.status_code == 200, res.json()

    user = db.query(User).filter_by(username="juandelacruz").first()
    assert user is not None
    assert (user.first_name, user.middle_name, user.family_name) == (
        "Juan",
        "Carlo",
        "Delarmente",
    )


def test_places_accept_hyphenated_names_and_lowercase_particles(client, db, monkeypatch):
    _capture_otp(monkeypatch)
    _roles, barangay = _seed(db)

    res = client.post(
        "/api/secure/register",
        json=_payload(
            barangay.id,
            barangay_name="Bay-ang",
            municipality="Cabadbaran City",
            province="Agusan del Norte",
            email="bayang@example.com",
            username="bayangresident",
        ),
    )
    assert res.status_code == 200, res.json()


def test_registration_hashes_password_answers_and_encrypts_go_id(client, db, monkeypatch):
    _capture_otp(monkeypatch)
    _roles, barangay = _seed(db)
    res = client.post("/api/secure/register", json=_payload(barangay.id))
    assert res.status_code == 200, res.json()
    body = res.json()["data"]
    assert body["otp_required"] is True
    assert body["challenge"]
    assert "token" not in res.json()["data"]

    user = db.query(User).filter_by(username="juandelacruz").first()
    assert user is not None
    assert user.email_verified is False
    assert user.password_hash != "StrongPass1!"
    assert check_password_hash(user.password_hash, "StrongPass1!")

    profile = db.query(ResidentProfile).filter_by(user_id=user.id).first()
    assert profile.government_id_encrypted.startswith("v1:")
    assert profile.government_id_last4 == "7891"
    assert profile.government_id_type == "philhealth"
    assert decrypt_field(profile.government_id_encrypted) == "12-123456789-1"
    assert "12-123456789-1" not in profile.government_id_encrypted

    answers = db.query(AuthQuestion).filter_by(user_id=user.id).all()
    assert len(answers) == 3
    assert all(row.answer_hash != "mrs santos" for row in answers)
    assert db.query(PasswordHistory).filter_by(user_id=user.id).count() == 1
    assert db.query(ActivityLog).filter_by(event_type="REGISTERED").count() == 1


def test_verify_registration_otp_creates_session(client, db, monkeypatch):
    sent = _capture_otp(monkeypatch)
    _roles, barangay = _seed(db)
    res = client.post("/api/secure/register", json=_payload(barangay.id))
    challenge = res.json()["data"]["challenge"]
    code = sent[-1]["code"]

    verified = client.post(
        "/api/secure/verify-otp", json={"challenge": challenge, "code": code}
    )
    assert verified.status_code == 200, verified.json()
    data = verified.json()["data"]
    assert data["token"]
    assert data["csrf_token"]
    assert data["user"]["email_verified"] is True

    me = client.get(
        "/api/auth/me", headers={"Authorization": f"Bearer {data['token']}"}
    )
    assert me.status_code == 200, me.json()
    assert db.query(ActivityLog).filter_by(event_type="ACCOUNT_VERIFIED").count() == 1


def test_login_needs_otp_and_creates_no_session_before_it(client, db, monkeypatch):
    sent = _capture_otp(monkeypatch)
    _verified_user(db)

    res = client.post(
        "/api/secure/login",
        json={"username": "juandelacruz", "password": "StrongPass1!"},
    )
    assert res.status_code == 200, res.json()
    assert res.json()["data"]["otp_required"] is True
    assert "token" not in res.json()["data"]
    challenge = res.json()["data"]["challenge"]

    # A wrong OTP three times cancels the code, and the right one then fails.
    for _ in range(3):
        bad = client.post(
            "/api/secure/login/verify-otp",
            json={"challenge": challenge, "code": "000000"},
        )
        assert bad.status_code == 400
    code = sent[-1]["code"]
    dead = client.post(
        "/api/secure/login/verify-otp",
        json={"challenge": challenge, "code": code},
    )
    assert dead.status_code == 400

    # A fresh code works.
    row = db.query(OtpCode).filter_by(challenge=challenge).first()
    row.created_at = datetime.now(timezone.utc) - timedelta(minutes=5)
    db.commit()
    again = client.post(
        "/api/secure/resend-otp", json={"challenge": challenge}
    )
    assert again.status_code == 200, again.json()
    fresh = again.json()["data"]["challenge"]
    ok = client.post(
        "/api/secure/login/verify-otp",
        json={"challenge": fresh, "code": sent[-1]["code"]},
    )
    assert ok.status_code == 200, ok.json()
    assert ok.json()["data"]["token"]
    assert db.query(ActivityLog).filter_by(event_type="LOGIN_SUCCESS").count() == 1


def test_username_enumeration_is_identical(client, db):
    _verified_user(db)
    wrong_user = client.post(
        "/api/secure/login",
        json={"username": "ghostuser", "password": "Whatever1!"},
    )
    wrong_pass = client.post(
        "/api/secure/login",
        json={"username": "juandelacruz", "password": "Whatever1!"},
    )
    assert wrong_user.status_code == wrong_pass.status_code == 401
    assert wrong_user.json()["message"] == wrong_pass.json()["message"]
    assert wrong_user.json()["message"] == "Invalid username or password."


def test_forgot_start_refuses_an_unknown_username(client, db):
    _verified_user(db)

    unknown = client.post(
        "/api/secure/forgot/start",
        json={"username": "ghostuser"},
    )
    assert unknown.status_code == 404
    assert unknown.json()["message"] == "No account was found with that username."
    assert "data" not in unknown.json()

    known = client.post(
        "/api/secure/forgot/start",
        json={"username": "juandelacruz"},
    )
    assert known.status_code == 200
    assert len(known.json()["data"]["questions"]) == 3


def test_a_failed_login_reports_the_attempt_counter(client, db):
    _verified_user(db)

    first = client.post(
        "/api/secure/login",
        json={"username": "juandelacruz", "password": "WrongPass1!"},
    )
    assert first.status_code == 401
    body = first.json()
    assert body["failed_attempts"] == 1
    assert body["max_attempts"] == 3

    second = client.post(
        "/api/secure/login",
        json={"username": "juandelacruz", "password": "WrongPass1!"},
    )
    assert second.json()["failed_attempts"] == 2


def test_an_unknown_username_reports_no_counter(client, db):
    _seed(db)
    res = client.post(
        "/api/secure/login",
        json={"username": "ghostuser", "password": "WrongPass1!"},
    )
    assert res.status_code == 401
    # No account to count against — the screen must fall back to the generic
    # message rather than inventing a progress value.
    assert res.json()["failed_attempts"] is None


def test_the_lockout_response_carries_the_tier_and_count(client, db):
    _verified_user(db)
    for _ in range(3):
        client.post(
            "/api/secure/login",
            json={"username": "juandelacruz", "password": "WrongPass1!"},
        )

    locked = client.post(
        "/api/secure/login",
        json={"username": "juandelacruz", "password": "StrongPass1!"},
    )
    assert locked.status_code == 423
    body = locked.json()
    assert body["lockout_tier"] == 1
    assert body["max_attempts"] == 3
    assert body["retry_after"] >= 1


def test_config_exposes_the_lockout_rule(client):
    config = client.get("/api/secure/config").json()["data"]
    assert config["max_login_attempts"] == 3
    assert config["lockout_tiers"][0] == {"failures": 3, "seconds": 18}


def test_a_session_idle_past_the_timeout_is_revoked(client, db):
    user = _verified_user(db)
    headers = _session_headers(db, user)
    assert client.get("/api/secure/session", headers=headers).status_code == 200

    row = db.query(SecuritySession).filter_by(user_id=user.id).first()
    row.last_seen_at = datetime.now(timezone.utc) - timedelta(
        seconds=IDLE_TIMEOUT_SECONDS + 1
    )
    db.commit()

    expired = client.get("/api/secure/session", headers=headers)
    assert expired.status_code == 401


def test_lockout_tiers_are_server_side(client, db):
    _verified_user(db)
    for attempt in range(3):
        res = client.post(
            "/api/secure/login",
            json={"username": "juandelacruz", "password": "WrongPass1!"},
        )
        # The first two are ordinary rejections; the third trips tier 1.
        if attempt < 2:
            assert res.status_code == 401
    user = db.query(User).filter_by(username="juandelacruz").first()
    db.refresh(user)
    assert user.lockout_tier == 1
    assert user.locked_until is not None
    remaining = (user.locked_until.replace(tzinfo=timezone.utc) - datetime.now(timezone.utc)).total_seconds()
    assert 15 <= remaining <= 19

    locked = client.post(
        "/api/secure/login",
        json={"username": "juandelacruz", "password": "StrongPass1!"},
    )
    assert locked.status_code == 423
    assert locked.json()["retry_after"] >= 1
    assert db.query(ActivityLog).filter_by(event_type="LOCKOUT_TIER_1").count() == 1
    assert db.query(ActivityLog).filter_by(event_type="ALERT_EMAIL_SENT").count() >= 1


def test_the_longest_lock_repeats_past_the_last_tier(client, db):
    """Past the 9th failure the 72-second lock keeps being applied.

    The handout's table stops at three rows. Matching tiers by exact equality
    meant the account stopped locking entirely after the ninth failure, so an
    attacker who waited out the IP block had unlimited guesses. The counter is
    advanced directly here so the test does not sit through real cooldowns.
    """
    _verified_user(db)
    user = db.query(User).filter_by(username="juandelacruz").first()
    db.refresh(user)
    user.failed_login_count = 9
    user.lockout_tier = 3
    db.commit()
    db.refresh(user)

    for expected_count in (10, 11, 12):
        res = client.post(
            "/api/secure/login",
            json={"username": "juandelacruz", "password": "WrongPass1!"},
        )
        db.refresh(user)
        # Still refused, and the lock was re-armed at the longest duration.
        assert res.status_code == 401, res.json()
        assert user.failed_login_count == expected_count
        assert user.lockout_tier == 3
        assert user.locked_until is not None
        remaining = (
            user.locked_until.replace(tzinfo=timezone.utc) - datetime.now(timezone.utc)
        ).total_seconds()
        assert 65 <= remaining <= 73, remaining
        # Step past the cooldown so the next attempt is judged, not refused.
        user.locked_until = datetime.now(timezone.utc) - timedelta(seconds=1)
        db.commit()


def test_ip_block_after_threshold_across_accounts(client, db):
    for index in range(10):
        client.post(
            "/api/secure/login",
            json={"username": f"ghost{index}", "password": "Whatever1!"},
        )
    blocked = client.post(
        "/api/secure/login",
        json={"username": "someoneelse", "password": "Whatever1!"},
    )
    assert blocked.status_code == 429
    assert db.query(ActivityLog).filter_by(event_type="IP_BLOCKED").count() == 1


def test_forgot_to_change_password_is_single_use(client, db, monkeypatch):
    sent = _capture_otp(monkeypatch)
    user = _verified_user(db)

    started = client.post("/api/secure/forgot/start", json={"username": "juandelacruz"})
    assert started.status_code == 200
    assert len(started.json()["data"]["questions"]) == 3

    answered = client.post(
        "/api/secure/forgot/answer",
        json={
            "username": "juandelacruz",
            "question_key": 3,
            "answer": "Mrs Santos",
            "re_enter_answer": "Mrs Santos",
        },
    )
    assert answered.status_code == 200, answered.json()
    challenge = answered.json()["data"]["challenge"]

    verified = client.post(
        "/api/secure/forgot/verify-otp",
        json={"challenge": challenge, "code": sent[-1]["code"]},
    )
    assert verified.status_code == 200, verified.json()
    reset_token = verified.json()["data"]["reset_token"]

    direct = client.post(
        "/api/secure/change-password",
        json={
            "password": "NewStrong1!",
            "re_enter_password": "NewStrong1!",
        },
    )
    assert direct.status_code == 403

    changed = client.post(
        "/api/secure/change-password",
        json={
            "reset_token": reset_token,
            "password": "NewStrong1!",
            "re_enter_password": "NewStrong1!",
        },
    )
    assert changed.status_code == 200, changed.json()
    assert changed.json()["message"] == "Successfully Change Password."
    db.refresh(user)
    assert check_password_hash(user.password_hash, "NewStrong1!")

    replay = client.post(
        "/api/secure/change-password",
        json={
            "reset_token": reset_token,
            "password": "Another1!",
            "re_enter_password": "Another1!",
        },
    )
    assert replay.status_code == 403


def test_password_history_refuses_reuse(client, db, monkeypatch):
    sent = _capture_otp(monkeypatch)
    _verified_user(db)
    client.post("/api/secure/forgot/start", json={"username": "juandelacruz"})
    client.post(
        "/api/secure/forgot/answer",
        json={
            "username": "juandelacruz",
            "question_key": 3,
            "answer": "mrs santos",
            "re_enter_answer": "mrs santos",
        },
    )
    challenge = db.query(OtpCode).filter_by(purpose="reset").first().challenge
    verified = client.post(
        "/api/secure/forgot/verify-otp",
        json={"challenge": challenge, "code": sent[-1]["code"]},
    )
    reset_token = verified.json()["data"]["reset_token"]
    res = client.post(
        "/api/secure/change-password",
        json={
            "reset_token": reset_token,
            "password": "StrongPass1!",
            "re_enter_password": "StrongPass1!",
        },
    )
    assert res.status_code == 400
    assert res.json()["message"] == "You cannot reuse a recent password."


def test_dashboard_is_admin_only_and_read_only(client, db):
    resident = _verified_user(db)
    headers = _session_headers(db, resident)
    denied = client.get("/api/admin/security/dashboard", headers=headers)
    assert denied.status_code == 403
    assert denied.json()["message"] == "Access denied"
    assert db.query(ActivityLog).filter_by(event_type="ADMIN_ACCESS_DENIED").count() == 1

    admin = _admin_user(db)
    admin_headers = _session_headers(db, admin)
    ok = client.get("/api/admin/security/dashboard", headers=admin_headers)
    assert ok.status_code == 200, ok.json()
    data = ok.json()["data"]
    for key in ("summary", "hourly_failures", "top_ips", "flags", "events"):
        assert key in data
    assert len(data["hourly_failures"]) == 24
    assert db.query(ActivityLog).filter_by(event_type="ADMIN_VIEWED_DASHBOARD").count() == 1

    assert client.get("/api/admin/security/dashboard").status_code == 401


def test_csrf_token_is_required_on_authenticated_mutations(client, db):
    user = _verified_user(db)
    headers = _session_headers(db, user)
    no_token = client.post(
        "/api/secure/logout",
        headers={"Authorization": headers["Authorization"]},
    )
    assert no_token.status_code == 403
    assert db.query(ActivityLog).filter_by(event_type="CSRF_REJECTED").count() == 1

    ok = client.post("/api/secure/logout", headers=headers)
    assert ok.status_code == 200, ok.json()
    assert db.query(SecuritySession).filter_by(purpose="session", revoked_at=None).count() == 0


def test_captcha_page_is_embeddable_and_keeps_no_frame_deny(client):
    """The reCAPTCHA widget lives in an iframe, so this one page must not send
    X-Frame-Options. Every other response keeps it."""
    page = client.get("/api/secure/captcha")
    assert page.status_code == 200, page.text
    assert "x-frame-options" not in {k.lower() for k in page.headers}
    assert "frame-ancestors" in page.headers["content-security-policy"]

    other = client.get("/api/health")
    assert other.headers.get("x-frame-options") == "DENY"


def test_captcha_page_wires_callbacks_and_clears_expired_tokens(client, monkeypatch):
    """The widget is opened in a fixed-size dialog, so it must post the token,
    post an empty token on expiry, and keep the server-checked callbacks."""
    monkeypatch.setenv("RECAPTCHA_ENABLED", "1")
    monkeypatch.setenv("RECAPTCHA_SITE_KEY", "test-site-key")
    page = client.get("/api/secure/captcha")
    assert page.status_code == 200
    body = page.text
    assert 'data-size="normal"' in body
    assert 'data-callback="barangayflowCaptcha"' in body
    assert 'data-expired-callback="barangayflowExpired"' in body
    assert "barangayflow-recaptcha-error" in body
    assert "test-site-key" in body


def test_aes_round_trip_and_random_iv():
    first = encrypt_field("12-123456789-1")
    second = encrypt_field("12-123456789-1")
    assert first != second
    assert decrypt_field(first) == "12-123456789-1"
    assert decrypt_field(second) == "12-123456789-1"
