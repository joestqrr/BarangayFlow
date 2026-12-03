"""IT 107 secure registration, login, OTP and password-recovery routes.

These endpoints are the only auth surface the Flutter app uses when
``IT107_ENFORCE`` is on. They implement sections 4–11 of the handout:

* every field validated on the server with the exact messages;
* privacy consent stored with its timestamp;
* a 6-digit hashed OTP for register, login and reset;
* password → OTP, with no session before the OTP;
* seeded lockout tiers and IP blocking;
* security alert emails;
* a single-use reset grant that opens Change Password.
"""

from __future__ import annotations

from datetime import datetime, timezone

from fastapi import APIRouter, Depends, Request
from fastapi.responses import HTMLResponse, JSONResponse
from sqlalchemy import func
from sqlalchemy.orm import Session
from werkzeug.security import check_password_hash, generate_password_hash

from database import get_db
from models import AuthQuestion, PasswordHistory, ResidentProfile, Role, User
from models import permissions_for
from services.activity import (
    client_ip,
    is_ip_blocked,
    log_event,
    send_security_alert,
)
from services.auth import create_token, get_current_user, hash_password, verify_password
from services.captcha import verify_captcha
from services.crypto import decrypt_field, encrypt_field, last_four
from services.it107 import (
    AUTH_QUESTIONS,
    CIVIL_STATUS_OPTIONS,
    GOV_ID_TYPES,
    IDLE_TIMEOUT_SECONDS,
    LOCKOUT_TIERS,
    MAX_LOGIN_ATTEMPTS,
    MAX_NAME_LEN,
    MAX_PASSWORD_LEN,
    MAX_USERNAME_LEN,
    MIN_PASSWORD_LEN,
    MIN_USERNAME_LEN,
    NAME_EXTENSION_OPTIONS,
    OTP_EXPIRY_MINUTES,
    OTP_RESEND_COOLDOWN_SECONDS,
    PUROK_OPTIONS,
    purok_options_for,
    validate_auth_answer,
    validate_password,
    validate_password_pair,
    validate_registration,
)
from services.lockout import active_lock, register_failure, register_success, retry_after
from services.otp import OtpError, issue_otp, verify_otp
from services.rate_limit import check_rate_limit
from services.secure_session import (
    create_reset_grant,
    create_session,
    get_live_session,
    revoke,
    revoke_all_for_user,
)
from services.tenancy import require_barangay
from config import it107_enforce, system_name

router = APIRouter(prefix="/api/secure", tags=["secure-auth"])

#: A stable dummy hash keeps a missing username roughly as slow as a wrong
#: password, so response time does not reveal whether the account exists.
_DUMMY_HASH = generate_password_hash("not-a-real-password-000")

PRIVACY_VERSION = "privacy-2026-11"

PRIVACY_TEXT = (
    "BarangayFlow collects your name, birthdate, address, email address, "
    "username, contact number, civil status, purok, years of residency and "
    "Government ID Number so the barangay can verify your identity and "
    "process your document requests.\n\n"
    "Passwords, security answers and one-time codes are stored only as "
    "hashes. Your Government ID Number is encrypted with AES-256 and is "
    "shown only to you. Records are kept for the barangay's retention "
    "period and then deleted.\n\n"
    "Under the Data Privacy Act of 2012 (RA 10173) you may ask to access, "
    "correct or delete your personal data. Contact the barangay office "
    "where you registered."
)


def _error(message: str, code: int = 422, extra: dict | None = None):
    payload = {"success": False, "message": message}
    if extra:
        payload.update(extra)
    return JSONResponse(payload, status_code=code)


async def _json_body(request: Request) -> dict:
    try:
        data = await request.json()
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


def _mask_email(email: str) -> str:
    if not email or "@" not in email:
        return ""
    local, domain = email.split("@", 1)
    if len(local) <= 2:
        masked = local[:1] + "*"
    else:
        masked = local[:1] + "*" * (len(local) - 2) + local[-1:]
    return f"{masked}@{domain}"


def _aware(value: datetime | None) -> datetime | None:
    if value is None:
        return None
    return value if value.tzinfo else value.replace(tzinfo=timezone.utc)


def _full_name(cleaned: dict) -> str:
    parts = [
        cleaned.get("first_name"),
        cleaned.get("middle_name"),
        cleaned.get("family_name"),
        cleaned.get("name_extension"),
    ]
    return " ".join(part for part in parts if part)


def _address(cleaned: dict) -> str:
    parts = [
        cleaned.get("street"),
        cleaned.get("barangay_name"),
        cleaned.get("municipality"),
        cleaned.get("province"),
        cleaned.get("country"),
        cleaned.get("zip_code"),
    ]
    return ", ".join(part for part in parts if part)


def _user_payload(user: User, csrf_token: str | None = None) -> dict:
    profile = user.resident_profile
    payload = {
        "id": user.id,
        "username": user.username,
        "email": user.email,
        "role": user.role.name if user.role else None,
        "email_verified": user.email_verified,
        "is_active": user.is_active,
        "verification_status": getattr(user, "verification_status", None),
        "barangay": (
            {"id": user.barangay.id, "name": user.barangay.name, "slug": user.barangay.slug}
            if user.barangay is not None
            else None
        ),
        "permissions": sorted(permissions_for(user)),
        "profile": None,
    }
    if profile is not None:
        payload["profile"] = {
            "full_name": profile.full_name,
            "first_name": user.first_name,
            "middle_name": user.middle_name,
            "family_name": user.family_name,
            "name_extension": user.name_extension,
            "address": profile.address,
            "street": profile.street,
            "barangay_name": profile.barangay_name,
            "municipality": profile.municipality,
            "province": profile.province,
            "country": profile.country,
            "zip_code": profile.zip_code,
            "birthdate": profile.birthdate.isoformat() if profile.birthdate else None,
            "civil_status": profile.civil_status,
            "purok": profile.purok_zone or profile.purok,
            "years_of_residency": profile.years_of_residency,
            "household_size": profile.household_size,
            "contact_number": profile.contact_number,
            "government_id": decrypt_field(profile.government_id_encrypted),
            "government_id_type": profile.government_id_type,
            "government_id_last4": profile.government_id_last4,
        }
    if csrf_token:
        payload["csrf_token"] = csrf_token
    return payload


def _otp_response(user: User, otp, purpose: str, message: str) -> JSONResponse:
    return JSONResponse(
        {
            "success": True,
            "message": message,
            "data": {
                "otp_required": True,
                "purpose": purpose,
                "challenge": otp.challenge,
                "email": _mask_email(user.email),
                "expires_in_minutes": OTP_EXPIRY_MINUTES,
                "resend_after_seconds": OTP_RESEND_COOLDOWN_SECONDS,
            },
        },
        status_code=200,
    )


def _token_response(db: Session, user: User, request: Request, message: str) -> JSONResponse:
    session_row, csrf = create_session(db, user, request)
    db.commit()
    token = create_token(user, session_row.id)
    return JSONResponse(
        {
            "success": True,
            "message": message,
            "data": {
                "token": token,
                "csrf_token": csrf,
                "idle_timeout_seconds": IDLE_TIMEOUT_SECONDS,
                "user": _user_payload(user, csrf),
            },
        }
    )


# ---------------------------------------------------------------------------
# Public configuration / privacy
# ---------------------------------------------------------------------------


@router.get("/config")
def secure_config():
    from config import recaptcha_settings

    return {
        "success": True,
        "data": {
            "system_name": system_name(),
            "privacy_version": PRIVACY_VERSION,
            "min_username": MIN_USERNAME_LEN,
            "max_username": MAX_USERNAME_LEN,
            "min_password": MIN_PASSWORD_LEN,
            "max_password": MAX_PASSWORD_LEN,
            "max_name": MAX_NAME_LEN,
            "idle_timeout_seconds": IDLE_TIMEOUT_SECONDS,
            "max_login_attempts": MAX_LOGIN_ATTEMPTS,
            "lockout_tiers": [
                {"failures": failures, "seconds": seconds}
                for failures, seconds in LOCKOUT_TIERS
            ],
            "otp_expiry_minutes": OTP_EXPIRY_MINUTES,
            "recaptcha_site_key": recaptcha_settings()["site_key"],
            "recaptcha_enabled": recaptcha_settings()["enabled"],
            "auth_questions": list(AUTH_QUESTIONS),
            "civil_status_options": list(CIVIL_STATUS_OPTIONS),
            "purok_options": list(PUROK_OPTIONS),
            "name_extension_options": list(NAME_EXTENSION_OPTIONS),
            # The client formats from `groups` and validates from `pattern`,
            # so a shape change ships with the server, not with a rebuild.
            "government_id_types": [
                {
                    **spec,
                    "groups": list(spec["groups"]) if spec["groups"] else None,
                }
                for spec in GOV_ID_TYPES
            ],
        },
    }


@router.get("/privacy")
def privacy_notice():
    return {
        "success": True,
        "data": {
            "version": PRIVACY_VERSION,
            "title": "Privacy Notice",
            "body": PRIVACY_TEXT,
        },
    }


@router.get("/captcha", response_class=HTMLResponse)
def captcha_page():
    """The reCAPTCHA v2 checkbox, hosted for the Flutter web client.

    Keeping the widget on the API origin means the site key is rendered by
    Google's own script and the token is posted to the parent frame. The
    secret key never leaves the server.
    """
    import html as html_lib

    from config import recaptcha_settings

    settings = recaptcha_settings()
    if not settings["enabled"] or not settings["site_key"]:
        return HTMLResponse(
            "<!doctype html><html><body style='font:14px sans-serif;"
            "padding:12px;color:#475569'>CAPTCHA is disabled in this "
            "environment.</body></html>"
        )
    site_key = html_lib.escape(settings["site_key"], quote=True)
    return HTMLResponse(
        f"""<!doctype html>
<html>
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <script src="https://www.google.com/recaptcha/api.js" async defer></script>
    <style>
      html, body {{
        margin: 0; padding: 0; background: transparent;
        overflow: hidden;
      }}
      body {{
        display: flex; justify-content: center; align-items: flex-start;
        min-height: 78px;
      }}
      #wrap {{ padding: 1px 0 3px; }}
    </style>
  </head>
  <body>
    <div id="wrap">
      <div class="g-recaptcha" data-sitekey="{site_key}"
           data-size="normal"
           data-callback="barangayflowCaptcha"
           data-expired-callback="barangayflowExpired"
           data-error-callback="barangayflowError"></div>
    </div>
    <script>
      // The host app opens this page in a fixed-size dialog tall enough for an
      // image challenge, so the page never reports or negotiates its height.
      function send(type, token) {{
        if (window.parent !== window) {{
          window.parent.postMessage({{ type: type, token: token }}, '*');
        }}
      }}

      function barangayflowCaptcha(token) {{
        send('barangayflow-recaptcha', token);
        if (window.parent === window) {{
          // Mobile WebView fallback: the host intercepts this URL.
          window.location.href =
            '/api/secure/captcha/callback?token=' + encodeURIComponent(token);
        }}
      }}

      // Expired tokens are cleared so a stale answer can never be submitted.
      function barangayflowExpired() {{
        send('barangayflow-recaptcha', '');
      }}

      function barangayflowError() {{
        send('barangayflow-recaptcha-error', '');
      }}
    </script>
  </body>
</html>"""
    )


@router.get("/username-available")
def username_available(username: str = "", db: Session = Depends(get_db)):
    from services.it107 import validate_username

    value, error = validate_username(username)
    if error:
        return {"success": True, "data": {"available": False, "message": error}}
    taken = db.query(User.id).filter(func.lower(User.username) == value.lower()).first()
    return {
        "success": True,
        "data": {
            "available": taken is None,
            "message": "This username is already taken." if taken else "Username is available.",
        },
    }


# ---------------------------------------------------------------------------
# Registration
# ---------------------------------------------------------------------------


@router.post("/register")
async def register(request: Request, db: Session = Depends(get_db)):
    check_rate_limit(request, "auth:register")
    if not it107_enforce():
        return _error("The secure registration flow is disabled.", 404)
    data = await _json_body(request)

    # Section 7 / rubric F6: the CAPTCHA covers all three forms. A JavaScript
    # check is worth nothing, so the token is verified here with the secret.
    ok, captcha_error = verify_captcha(data.get("captcha_token"), client_ip(request))
    if not ok:
        log_event(
            db,
            "CAPTCHA_FAILED",
            request=request,
            username_typed=str(data.get("username") or "")[:255],
            details="register",
            commit=True,
        )
        return _error(captcha_error, 400)

    cleaned, errors = validate_registration(data)
    if errors:
        return _error(
            "Please fix the highlighted fields.", 422, {"errors": errors}
        )

    # Honeypot: a bot filled a field no person sees. Refuse silently.
    if cleaned.get("honeypot"):
        log_event(
            db,
            "HONEYPOT_TRIGGERED",
            request=request,
            username_typed=str(data.get("username") or "")[:255],
            details="hidden registration field was filled",
            commit=True,
        )
        return JSONResponse(
            {
                "success": True,
                "message": "Registered. Check your email for the verification code.",
                "data": {"otp_required": True},
            },
            status_code=201,
        )

    if db.query(User.id).filter(func.lower(User.username) == cleaned["username"].lower()).first():
        return _error("This username is already taken.", 409)
    if db.query(User.id).filter_by(email=cleaned["email"]).first():
        return _error("This email is already registered.", 409)

    barangay, err = require_barangay(db, data.get("barangay_id"))
    if err:
        return _error(err[0], err[1])

    # The purok list follows the chosen barangay: La Union accepts Purok 1–12,
    # Bay-ang 1–8. Check the bound now that the tenant is known.
    if cleaned.get("purok") not in purok_options_for(barangay.psgc_code):
        return _error(
            "Please fix the highlighted fields.",
            422,
            {
                "errors": [
                    {
                        "field": "purok",
                        "message": "Please select a valid purok or zone.",
                    }
                ]
            },
        )

    role = db.query(Role).filter_by(name="resident").first()
    if role is None:
        return _error("Resident role is not configured.", 500)

    password_hash = hash_password(cleaned["password"])
    user = User(
        email=cleaned["email"],
        username=cleaned["username"],
        first_name=cleaned.get("first_name"),
        middle_name=cleaned.get("middle_name"),
        family_name=cleaned.get("family_name"),
        name_extension=cleaned.get("name_extension"),
        password_hash=password_hash,
        role_id=role.id,
        barangay_id=barangay.id,
        email_verified=False,
        consent_version=str(data.get("consent_version") or PRIVACY_VERSION)[:20],
        consent_at=datetime.now(timezone.utc),
        verification_status="not_required",
    )
    db.add(user)
    db.flush()

    government_id = cleaned.get("government_id")
    profile = ResidentProfile(
        user_id=user.id,
        full_name=_full_name(cleaned),
        address=_address(cleaned),
        birthdate=cleaned.get("birthdate"),
        purok=cleaned.get("purok"),
        contact_number=cleaned.get("contact_number"),
        street=cleaned.get("street"),
        barangay_name=cleaned.get("barangay_name"),
        municipality=cleaned.get("municipality"),
        province=cleaned.get("province"),
        country=cleaned.get("country"),
        zip_code=cleaned.get("zip_code"),
        civil_status=cleaned.get("civil_status"),
        purok_zone=cleaned.get("purok"),
        years_of_residency=cleaned.get("years_of_residency"),
        household_size=cleaned.get("household_size"),
        government_id_encrypted=encrypt_field(government_id),
        government_id_last4=last_four(government_id),
        government_id_type=cleaned.get("government_id_type"),
    )
    db.add(profile)

    for question in AUTH_QUESTIONS:
        key = str(question["key"])
        db.add(
            AuthQuestion(
                user_id=user.id,
                question_key=question["key"],
                question_text=question["text"],
                answer_hash=generate_password_hash(cleaned["answers"][key]),
            )
        )

    db.add(PasswordHistory(user_id=user.id, password_hash=password_hash))
    log_event(
        db,
        "REGISTERED",
        request=request,
        user=user,
        username_typed=user.username,
        details="resident registration",
    )
    db.commit()
    db.refresh(user)

    try:
        otp, _code = issue_otp(db, user, "register", request)
    except OtpError:
        return JSONResponse(
            {
                "success": True,
                "message": "Account created, but the code could not be sent. "
                "Request a new code.",
                "data": {"otp_required": True, "delivery_failed": True},
            },
            status_code=201,
        )
    return _otp_response(
        user,
        otp,
        "register",
        "Registered. Check your email for the verification code.",
    )


@router.post("/verify-otp")
async def verify_registration_otp(request: Request, db: Session = Depends(get_db)):
    data = await _json_body(request)
    try:
        user, _row = verify_otp(
            db, str(data.get("challenge") or ""), "register",
            str(data.get("code") or ""), request,
        )
    except OtpError as exc:
        return _error(exc.message, exc.status_code)

    user.email_verified = True
    db.commit()
    log_event(
        db,
        "ACCOUNT_VERIFIED",
        request=request,
        user=user,
        username_typed=user.username,
        commit=True,
    )
    return _token_response(db, user, request, "Account verified. You are signed in.")


@router.post("/resend-otp")
async def resend_otp(request: Request, db: Session = Depends(get_db)):
    from models import OtpCode

    check_rate_limit(request, "auth:resend")
    data = await _json_body(request)
    challenge = str(data.get("challenge") or "")
    row = db.query(OtpCode).filter_by(challenge=challenge).first()
    if row is None:
        return _error("That request is no longer valid. Start again.", 400)
    user = db.get(User, row.user_id)
    if user is None:
        return _error("That request is no longer valid. Start again.", 400)
    if row.purpose == "register" and user.email_verified:
        return _error("This account is already verified.", 400)
    try:
        otp, _code = issue_otp(db, user, row.purpose, request)
    except OtpError as exc:
        return _error(exc.message, exc.status_code)
    return _otp_response(user, otp, row.purpose, "A new code was sent.")


# ---------------------------------------------------------------------------
# Log-in
# ---------------------------------------------------------------------------


def _find_login_user(db: Session, username: str) -> User | None:
    user = db.query(User).filter_by(username=username).first()
    if user is None:
        user = db.query(User).filter_by(email=username.lower()).first()
    return user


@router.post("/login")
async def login(request: Request, db: Session = Depends(get_db)):
    check_rate_limit(request, "auth:login")
    if not it107_enforce():
        return _error("The secure log-in flow is disabled.", 404)
    data = await _json_body(request)
    username = str(data.get("username") or data.get("email") or "").strip()
    password = str(data.get("password") or "")

    ok, captcha_error = verify_captcha(data.get("captcha_token"), client_ip(request))
    if not ok:
        log_event(
            db,
            "CAPTCHA_FAILED",
            request=request,
            username_typed=username[:255],
            details="login",
            commit=True,
        )
        return _error(captcha_error, 400)

    blocked_until = is_ip_blocked(db, client_ip(request))
    if blocked_until is not None:
        return _error(
            "Too many failed attempts from this network. Try again later.", 429,
            {"retry_after": retry_after(blocked_until)},
        )

    user = _find_login_user(db, username)
    if user is not None:
        locked = active_lock(user)
        if locked is not None:
            return _error(
                f"Too many failed attempts. Try again in {retry_after(locked)} seconds.",
                423,
                {
                    "retry_after": retry_after(locked),
                    "failed_attempts": user.failed_login_count,
                    "max_attempts": MAX_LOGIN_ATTEMPTS,
                    "lockout_tier": user.lockout_tier,
                },
            )

    password_ok = verify_password(
        user.password_hash if user is not None else _DUMMY_HASH, password
    )
    if user is None or not password_ok or not user.is_active:
        reason = "no_user" if user is None else ("inactive" if not user.is_active else "bad_password")
        outcome = register_failure(
            db,
            user=user,
            username_typed=username,
            request=request,
            reason=reason,
        )
        log_event(
            db,
            "LOGIN_FAILED",
            request=request,
            user=user,
            username_typed=username,
            details=f"reason={reason}",
            commit=True,
        )
        # The counters let the log-in screen show progress toward the lockout
        # ("Attempt 3 of 5") instead of a bare red line.
        extra = {
            "failed_attempts": outcome.get("failed_attempts"),
            "max_attempts": outcome.get("max_attempts"),
        }
        if outcome.get("tier"):
            extra["lockout_tier"] = outcome["tier"]
            extra["retry_after"] = retry_after(outcome["locked_until"])
        return _error("Invalid username or password.", 401, extra)

    if not user.email_verified:
        try:
            otp, _code = issue_otp(db, user, "register", request)
        except OtpError as exc:
            return _error(exc.message, exc.status_code)
        return _otp_response(
            user, otp, "register", "Verify your email to finish signing in."
        )

    try:
        otp, _code = issue_otp(db, user, "login", request)
    except OtpError as exc:
        return _error(exc.message, exc.status_code)
    return _otp_response(user, otp, "login", "Enter the code sent to your email.")


@router.post("/login/verify-otp")
async def verify_login_otp(request: Request, db: Session = Depends(get_db)):
    data = await _json_body(request)
    try:
        user, _row = verify_otp(
            db, str(data.get("challenge") or ""), "login",
            str(data.get("code") or ""), request,
        )
    except OtpError as exc:
        return _error(exc.message, exc.status_code)

    register_success(db, user, request)
    log_event(
        db,
        "LOGIN_SUCCESS",
        request=request,
        user=user,
        username_typed=user.username or user.email,
        details="password + OTP",
        commit=True,
    )
    return _token_response(db, user, request, "Signed in.")


# ---------------------------------------------------------------------------
# Forgot / Change Password
# ---------------------------------------------------------------------------


@router.post("/forgot/start")
async def forgot_start(request: Request, db: Session = Depends(get_db)):
    check_rate_limit(request, "auth:forgot")
    data = await _json_body(request)
    ok, captcha_error = verify_captcha(data.get("captcha_token"), client_ip(request))
    if not ok:
        log_event(
            db,
            "CAPTCHA_FAILED",
            request=request,
            username_typed=str(data.get("username") or "")[:255],
            details="forgot",
            commit=True,
        )
        return _error(captcha_error, 400)

    username = str(data.get("username") or "").strip()

    # Demo behaviour: refuse an unknown username here instead of advancing to a
    # questions step that would only fail on the answer. This is a deliberate
    # trade-off — the step now doubles as a username oracle, so the CAPTCHA
    # above and the per-IP rate limit are what bound enumeration attempts.
    if _find_login_user(db, username) is None:
        log_event(
            db,
            "LOGIN_FAILED",
            request=request,
            username_typed=username[:255],
            details="forgot start: unknown username",
            commit=True,
        )
        return _error("No account was found with that username.", 404)

    return {
        "success": True,
        "data": {
            "questions": list(AUTH_QUESTIONS),
            "message": "Choose the following question and answer it.",
        },
    }


@router.post("/forgot/answer")
async def forgot_answer(request: Request, db: Session = Depends(get_db)):
    data = await _json_body(request)
    username = str(data.get("username") or "").strip()
    question_key = data.get("question_key")
    answer = data.get("answer")
    re_enter = data.get("re_enter_answer")

    if (answer or "") != (re_enter or ""):
        return _error("Answers do not match.", 422)

    normalised, answer_error = validate_auth_answer(answer)
    if answer_error:
        return _error(answer_error, 422)

    user = _find_login_user(db, username)
    if user is not None:
        locked = active_lock(user)
        if locked is not None:
            return _error(
                f"Too many failed attempts. Try again in {retry_after(locked)} seconds.",
                423,
                {"retry_after": retry_after(locked)},
            )

    question = None
    if user is not None:
        try:
            key = int(question_key)
        except (TypeError, ValueError):
            key = -1
        question = (
            db.query(AuthQuestion)
            .filter_by(user_id=user.id, question_key=key)
            .first()
        )

    if user is None or question is None or not check_password_hash(
        question.answer_hash, normalised
    ):
        register_failure(
            db,
            user=user,
            username_typed=username,
            request=request,
            reason="bad_answer",
        )
        log_event(
            db,
            "LOGIN_FAILED",
            request=request,
            user=user,
            username_typed=username,
            details="forgot password answer",
            commit=True,
        )
        return _error("Incorrect answer.", 401)

    log_event(
        db,
        "RESET_REQUESTED",
        request=request,
        user=user,
        username_typed=user.username or user.email,
        commit=True,
    )
    try:
        otp, _code = issue_otp(db, user, "reset", request)
    except OtpError as exc:
        return _error(exc.message, exc.status_code)
    return _otp_response(user, otp, "reset", "Enter the code sent to your email.")


@router.post("/forgot/verify-otp")
async def forgot_verify_otp(request: Request, db: Session = Depends(get_db)):
    data = await _json_body(request)
    try:
        user, _row = verify_otp(
            db, str(data.get("challenge") or ""), "reset",
            str(data.get("code") or ""), request,
        )
    except OtpError as exc:
        return _error(exc.message, exc.status_code)

    grant = create_reset_grant(db, user, request)
    db.commit()
    return {
        "success": True,
        "message": "Code accepted. Choose a new password.",
        "data": {
            "reset_token": grant.id,
            "expires_in_minutes": 10,
            "username": user.username,
        },
    }


def _recent_password_hashes(db: Session, user: User) -> list[str]:
    history = (
        db.query(PasswordHistory)
        .filter_by(user_id=user.id)
        .order_by(PasswordHistory.id.desc())
        .limit(3)
        .all()
    )
    hashes = [user.password_hash]
    hashes.extend(row.password_hash for row in history)
    return hashes


@router.post("/change-password")
async def change_password(request: Request, db: Session = Depends(get_db)):
    data = await _json_body(request)
    reset_token = str(data.get("reset_token") or "")
    grant = get_live_session(db, reset_token, "reset")
    if grant is None:
        return _error(
            "This password reset is no longer valid. Start again.", 403
        )

    user = db.get(User, grant.user_id)
    if user is None:
        return _error("This password reset is no longer valid. Start again.", 403)

    password, password_error = validate_password(data.get("password"))
    if password_error:
        return _error(password_error, 422)
    mismatch = validate_password_pair(password, data.get("re_enter_password"))
    if mismatch:
        return _error(mismatch, 422)

    for old_hash in _recent_password_hashes(db, user):
        if check_password_hash(old_hash, password):
            return _error("You cannot reuse a recent password.", 400)

    user.password_hash = hash_password(password)
    db.add(PasswordHistory(user_id=user.id, password_hash=user.password_hash))
    # Keep only the last three historical hashes.
    stale = (
        db.query(PasswordHistory)
        .filter_by(user_id=user.id)
        .order_by(PasswordHistory.id.desc())
        .offset(3)
        .all()
    )
    for row in stale:
        db.delete(row)

    revoke(db, grant)
    revoke_all_for_user(db, user.id, "session")
    log_event(
        db,
        "PASSWORD_CHANGED",
        request=request,
        user=user,
        username_typed=user.username or user.email,
    )
    send_security_alert(
        db,
        user,
        event="Your password was changed",
        failed_attempts=0,
        request=request,
    )
    db.commit()
    return {"success": True, "message": "Successfully Change Password."}


# ---------------------------------------------------------------------------
# Session
# ---------------------------------------------------------------------------


def _jti_from_request(request: Request) -> str | None:
    from services.auth import _bearer_token, decode_token

    token = _bearer_token(request)
    if not token:
        return None
    try:
        return str(decode_token(token).get("jti") or "") or None
    except Exception:
        return None


@router.get("/session")
def session_state(
    request: Request,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, _role = current
    row = get_live_session(db, _jti_from_request(request) or "", "session")
    if row is None:
        return _error("Session expired. Please sign in again.", 401)
    return {
        "success": True,
        "data": {
            "csrf_token": row.csrf_token,
            "idle_timeout_seconds": IDLE_TIMEOUT_SECONDS,
            "user": _user_payload(user, row.csrf_token),
        },
    }


@router.post("/logout")
def logout(
    request: Request,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, _role = current
    jti = _jti_from_request(request)
    if jti:
        from models import SecuritySession

        session_row = db.get(SecuritySession, jti)
        if session_row is not None:
            revoke(db, session_row)
    return {"success": True, "message": "Signed out."}
