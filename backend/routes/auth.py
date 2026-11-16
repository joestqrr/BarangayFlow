"""Public auth routes: resident self-registration, login, own profile."""

from datetime import date, datetime, timezone

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from database import get_db
from models import ResidentProfile, Role, User, permissions_for
from services.auth import (
    create_token,
    get_current_user,
    hash_password,
    validate_email,
    validate_password,
    verify_password,
)
from services.rate_limit import check_rate_limit
from services.tenancy import assert_user_barangay, require_barangay

router = APIRouter(prefix="/api/auth", tags=["auth"])


def _clean_birthdate(raw):
    """`YYYY-MM-DD` or None. A birthdate is a matching hint, never an ID.

    Range-checked rather than trusted: a typo like 2099 would make every later
    precheck meaningless, and the plan treats birthdate as a slow, safe signal.
    """
    if raw is None or str(raw).strip() == "":
        return None, None
    try:
        parsed = datetime.strptime(str(raw).strip(), "%Y-%m-%d").date()
    except ValueError:
        return None, "Birthdate must look like YYYY-MM-DD."
    today = date.today()
    if parsed > today:
        return None, "Birthdate cannot be in the future."
    if parsed.year < 1900:
        return None, "Birthdate is implausibly old."
    return parsed, None


def _clean_purok(raw):
    """Free-text purok/sitio. Optional at registration (plan §5.6)."""
    if raw is None:
        return None, None
    value = str(raw).strip()
    if not value:
        return None, None
    if len(value) > 80:
        return None, "Purok must be 80 characters or fewer."
    return value, None


def _user_json(user: User) -> dict:
    profile = user.resident_profile
    barangay = user.barangay
    return {
        "id": user.id,
        "email": user.email,
        "username": user.username,
        "email_verified": user.email_verified,
        "role": user.role.name,
        "is_active": user.is_active,
        # The Flutter app shows the barangay and hides staff-only actions;
        # the server still authorizes every request on its own.
        "barangay": (
            {"id": barangay.id, "name": barangay.name, "slug": barangay.slug}
            if barangay is not None
            else None
        ),
        "permissions": sorted(permissions_for(user)),
        # Phase D: the app greys out "New request" without an extra call, and
        # the server still re-checks the gate on every write.
        "verification_status": getattr(user, "verification_status", None),
        "profile": (
            {
                "full_name": profile.full_name,
                "address": profile.address,
                "contact_number": profile.contact_number,
                "purok": getattr(profile, "purok", None),
                "birthdate": (
                    profile.birthdate.isoformat()
                    if getattr(profile, "birthdate", None)
                    else None
                ),
            }
            if profile
            else None
        ),
    }


def _error(message: str, code: int = 422):
    return JSONResponse({"success": False, "message": message}, status_code=code)


async def _json_body(request: Request) -> dict:
    try:
        data = await request.json()
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


@router.post("/register")
async def register(request: Request, db: Session = Depends(get_db)):
    """Resident self-registration. Staff accounts are provisioned, never self-registered."""
    from config import it107_enforce

    if it107_enforce():
        return _error(
            "Secure registration is available at /api/secure/register.", 404
        )
    check_rate_limit(request, "auth:register")
    data = await _json_body(request)
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""
    full_name = (data.get("full_name") or "").strip()
    address = (data.get("address") or "").strip()
    contact_number = (data.get("contact_number") or "").strip() or None
    purok, purok_err = _clean_purok(data.get("purok"))
    birthdate, birthdate_err = _clean_birthdate(data.get("birthdate"))

    if (err := validate_email(email)) or (err := validate_password(password)):
        return _error(err)
    if not full_name:
        return _error("Full name is required.")
    if not address:
        return _error("Address is required.")
    if purok_err:
        return _error(purok_err)
    if birthdate_err:
        return _error(birthdate_err)
    # Phase A: a resident always belongs to a barangay, and only a barangay
    # that is open for registration accepts new accounts.
    barangay, err = require_barangay(db, data.get("barangay_id"))
    if err:
        return _error(err[0], err[1])
    if db.query(User).filter_by(email=email).first():
        return _error("Email is already registered.", 409)

    role = db.query(Role).filter_by(name="resident").first()
    if role is None:
        return _error("Resident role is not configured.", 500)

    assert_user_barangay("resident", barangay.id)
    user = User(
        email=email,
        password_hash=hash_password(password),
        role_id=role.id,
        barangay_id=barangay.id,
    )
    db.add(user)
    db.flush()
    db.add(
        ResidentProfile(
            user_id=user.id,
            full_name=full_name,
            address=address,
            contact_number=contact_number,
            purok=purok,
            birthdate=birthdate,
        )
    )
    # Phase D: seed the verification state from the barangay's policy, not from
    # a constant — a barangay that asks for checks starts this account at
    # `not_submitted` so the app can offer the upload straight away.
    consent_version = (data.get("consent_version") or "").strip() or None
    if consent_version:
        user.consent_version = consent_version[:40]
        user.consent_at = datetime.now(timezone.utc)
    from services import verification

    policy = verification.load_policy(barangay)
    user.verification_status = verification.reconciled_status(
        verification.VERIFICATION_NOT_REQUIRED, policy
    )
    db.commit()
    db.refresh(user)
    return JSONResponse(
        {
            "success": True,
            "message": "Registered.",
            "data": {"token": create_token(user), "user": _user_json(user)},
        },
        status_code=201,
    )


@router.post("/login")
async def login(request: Request, db: Session = Depends(get_db)):
    """Resident + staff + admin login with email and password."""
    from config import it107_enforce

    if it107_enforce():
        return _error("Secure log-in is available at /api/secure/login.", 404)
    check_rate_limit(request, "auth:login")
    data = await _json_body(request)
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""
    user = db.query(User).filter_by(email=email).first()
    if user is None or not verify_password(user.password_hash, password):
        return _error("Invalid email or password.", 401)
    if not user.is_active:
        return _error("Account is deactivated.", 403)
    return JSONResponse(
        {
            "success": True,
            "message": "Signed in.",
            "data": {"token": create_token(user), "user": _user_json(user)},
        }
    )


@router.get("/me")
def me(
    current: tuple = Depends(get_current_user),
):
    user, _role = current
    return {"success": True, "data": _user_json(user)}


@router.put("/me")
async def update_me(
    request: Request,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """Update own profile (name, address, contact). Email/role change is not allowed here."""
    user, _role = current
    data = await _json_body(request)
    profile = user.resident_profile
    if profile is None:
        profile = ResidentProfile(user_id=user.id, full_name="", address="")
        db.add(profile)

    if "full_name" in data:
        full_name = (data.get("full_name") or "").strip()
        if not full_name:
            return _error("Full name must not be empty.")
        profile.full_name = full_name
    if "address" in data:
        address = (data.get("address") or "").strip()
        if not address:
            return _error("Address must not be empty.")
        profile.address = address
    if "contact_number" in data:
        contact = (data.get("contact_number") or "").strip()
        profile.contact_number = contact or None
    # Phase D: both are optional profile fields (plan §5.6). A verified account
    # is never downgraded by editing them; the next check is a staff decision.
    if "purok" in data:
        purok, err = _clean_purok(data.get("purok"))
        if err:
            return _error(err)
        profile.purok = purok
    if "birthdate" in data:
        birthdate, err = _clean_birthdate(data.get("birthdate"))
        if err:
            return _error(err)
        profile.birthdate = birthdate

    db.commit()
    db.refresh(user)
    return {
        "success": True,
        "message": "Profile updated.",
        "data": _user_json(user),
    }
