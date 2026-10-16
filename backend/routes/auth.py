"""Public auth routes: resident self-registration, login, own profile."""

from flask import Blueprint, jsonify, request

from extensions import db
from models import ResidentProfile, Role, User
from services.auth import (
    create_token,
    hash_password,
    require_auth,
    validate_email,
    validate_password,
    verify_password,
)
from services.rate_limit import rate_limit
from flask import g

auth_bp = Blueprint("auth", __name__, url_prefix="/api/auth")


def _user_json(user: User) -> dict:
    profile = user.resident_profile
    return {
        "id": user.id,
        "email": user.email,
        "role": user.role.name,
        "is_active": user.is_active,
        "profile": (
            {
                "full_name": profile.full_name,
                "address": profile.address,
                "contact_number": profile.contact_number,
            }
            if profile
            else None
        ),
    }


def _error(message: str, code: int = 422):
    return jsonify({"success": False, "message": message}), code


@auth_bp.post("/register")
@rate_limit("auth:register")
def register():
    """Resident self-registration. Staff accounts are provisioned, never self-registered."""
    data = request.get_json(silent=True) or {}
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""
    full_name = (data.get("full_name") or "").strip()
    address = (data.get("address") or "").strip()
    contact_number = (data.get("contact_number") or "").strip() or None

    if (err := validate_email(email)) or (err := validate_password(password)):
        return _error(err)
    if not full_name:
        return _error("Full name is required.")
    if not address:
        return _error("Address is required.")
    if User.query.filter_by(email=email).first():
        return _error("Email is already registered.", 409)

    role = Role.query.filter_by(name="resident").first()
    if role is None:
        return _error("Resident role is not configured.", 500)

    user = User(email=email, password_hash=hash_password(password), role_id=role.id)
    db.session.add(user)
    db.session.flush()
    db.session.add(
        ResidentProfile(
            user_id=user.id,
            full_name=full_name,
            address=address,
            contact_number=contact_number,
        )
    )
    db.session.commit()
    return (
        jsonify(
            {
                "success": True,
                "message": "Registered.",
                "data": {"token": create_token(user), "user": _user_json(user)},
            }
        ),
        201,
    )


@auth_bp.post("/login")
@rate_limit("auth:login")
def login():
    """Resident + staff + admin login with email and password."""
    data = request.get_json(silent=True) or {}
    email = (data.get("email") or "").strip().lower()
    password = data.get("password") or ""
    user = User.query.filter_by(email=email).first()
    if user is None or not verify_password(user.password_hash, password):
        return _error("Invalid email or password.", 401)
    if not user.is_active:
        return _error("Account is deactivated.", 403)
    return jsonify(
        {
            "success": True,
            "message": "Signed in.",
            "data": {"token": create_token(user), "user": _user_json(user)},
        }
    )


@auth_bp.get("/me")
@require_auth
def me():
    return jsonify({"success": True, "data": _user_json(g.current_user)})


@auth_bp.put("/me")
@require_auth
def update_me():
    """Update own profile (name, address, contact). Email/role change is not allowed here."""
    data = request.get_json(silent=True) or {}
    user = g.current_user
    profile = user.resident_profile
    if profile is None:
        profile = ResidentProfile(user_id=user.id, full_name="", address="")
        db.session.add(profile)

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

    db.session.commit()
    return jsonify(
        {"success": True, "message": "Profile updated.", "data": _user_json(user)}
    )
