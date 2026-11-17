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
from services.it107 import D1, D2, LOCKOUT_TIERS
from services.secure_session import create_session
from tests.factories import default_barangay, seed_roles


@pytest.fixture(autouse=True)
def _it107(monkeypatch):
    monkeypatch.setenv("IT107_ENFORCE", "1")
    monkeypatch.setenv("RECAPTCHA_ENABLED", "0")
    monkeypatch.setattr(Config, "RATELIMIT_AUTH_PER_MINUTE", 1000, raising=False)


def _payload(barangay_id: int, **overrides) -> dict:
    data = {
        "id_number": "2023-0147",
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
    assert LOCKOUT_TIERS == ((3, 18), (6, 36), (9, 72))


def test_registration_validation_uses_exact_messages(client, db):
    _roles, barangay = _seed(db)
    cases = [
        ({"first_name": "juan"}, "First letter of your name must be capital."),
        ({"family_name": "JUAN"}, "Do not use all capital letters."),
        ({"middle_name": "Ju4n"}, "Numbers are not allowed in Middle Name."),
        ({"family_name": "Juan!"}, "Special characters are not allowed in Family Name."),
        ({"first_name": "Juan  Carlo"}, "Double space is not allowed."),
        ({"first_name": "Juaaan"}, "Three consecutive identical letters are not allowed."),
        ({"id_number": "1234-567"}, "ID Number must follow the format xxxx-xxxx."),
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
    assert decrypt_field(profile.government_id_encrypted) == "12-123456789-1"
    assert "12-123456789-1" not in profile.government_id_encrypted

    answers = db.query(AuthQuestion).filter_by(user_id=user.id).all()
    assert len(answers) == 3
    assert all(row.answer_hash != "mrs santos" for row in answers)
    assert db.query(PasswordHistory).filter_by(user_id=user.id).count() == 1
    assert db.query(ActivityLog).filter_by(event_type="REGISTERED").count() == 1


def test_registration_issues_the_next_resident_number(client, db, monkeypatch):
    """Residents do not carry an 8-digit barangay number, so the app issues one.

    The handout's ``xxxx-xxxx`` format and the unique column stay exactly as
    they were; only the source of the value changes, from "the resident invents
    it" to "the barangay writes the next logbook line".
    """
    _capture_otp(monkeypatch)
    _roles, barangay = _seed(db)
    year = datetime.now(timezone.utc).year

    def register(**overrides):
        return client.post(
            "/api/secure/register", json=_payload(barangay.id, **overrides)
        )

    first = register(
        id_number="",
        assign_id_number=True,
        email="first@example.com",
        username="firstresident",
    )
    assert first.status_code == 200, first.json()
    assert first.json()["data"]["id_number"] == f"{year}-0001"

    second = register(
        id_number="",
        assign_id_number=True,
        email="second@example.com",
        username="secondresident",
    )
    assert second.status_code == 200, second.json()
    assert second.json()["data"]["id_number"] == f"{year}-0002"

    # A resident who registered at the hall already has a number: keep it.
    kept = register(
        id_number="2022-0042",
        email="kept@example.com",
        username="keptresident",
    )
    assert kept.status_code == 200, kept.json()
    assert db.query(User).filter_by(id_number="2022-0042").count() == 1


def test_registration_still_requires_a_number_when_none_is_requested(
    client, db
):
    _roles, barangay = _seed(db)
    res = client.post(
        "/api/secure/register",
        json=_payload(barangay.id, id_number="", assign_id_number=False),
    )
    assert res.status_code == 422
    fields = {e["field"]: e["message"] for e in res.json()["errors"]}
    assert fields["id_number"] == "ID Number is required."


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


def test_lockout_tiers_are_server_side(client, db):
    _verified_user(db)
    for _ in range(3):
        client.post(
            "/api/secure/login",
            json={"username": "juandelacruz", "password": "WrongPass1!"},
        )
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
