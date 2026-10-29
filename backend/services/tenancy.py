"""Tenant resolution and query scoping (Phase A).

Rules (docs/multi-barangay-and-verification-plan.md section 4.4):

- The caller's role and barangay come from the **database user row**, never
  from a JWT claim and never from a client-supplied ``barangay_id``.
- Every tenant-owned query goes through :func:`tenant_query` so a filter cannot
  be forgotten.
- ``super_admin`` is platform-level: it has no barangay and must not use
  ordinary barangay-scoped routes as a shortcut.
- Cross-tenant reads are reported as 404 (not 403) so existence never leaks.

Layer note: this module sits on top of ``services/auth.py`` (which owns the
JWT/principal lookup) and is imported by the route modules.
"""

from fastapi import Depends, Request
from sqlalchemy.orm import Query, Session

from database import get_db
from models import (
    ROLE_SUPER_ADMIN,
    Barangay,
    permissions_for,
    role_name,
)
from services.auth import AuthError, get_current_user


def is_super_admin(user) -> bool:
    return role_name(user) == ROLE_SUPER_ADMIN


def user_barangay_id(user) -> int | None:
    """The barangay id stored on the user row (``None`` only for super_admin)."""
    return getattr(user, "barangay_id", None)


def tenant_of(user) -> int:
    """Barangay id for a barangay-scoped actor, or raise 403.

    ``super_admin`` cannot borrow a barangay route: platform actions belong on
    explicit platform endpoints (Phase A ships none beyond the guard).
    """
    if is_super_admin(user):
        raise AuthError(
            "Platform administrators must use platform endpoints.", 403
        )
    barangay_id = user_barangay_id(user)
    if barangay_id is None:
        raise AuthError("Account is not assigned to a barangay.", 403)
    return barangay_id


def tenant_query(db: Session, model, user) -> Query:
    """``db.query(model)`` already filtered to the actor's barangay."""
    return db.query(model).filter(model.barangay_id == tenant_of(user))


def tenant_visible(user, row) -> bool:
    """True when ``row`` belongs to the actor's barangay."""
    try:
        return getattr(row, "barangay_id", None) == tenant_of(user)
    except AuthError:
        return False


def require_barangay(db: Session, barangay_id) -> tuple:
    """Validate a barangay for registration/provisioning.

    Returns ``(barangay, error)`` where ``error`` is ``(message, http_status)``.
    Missing/invalid ids are 422; a real but closed barangay is 409.
    """
    try:
        wanted = int(barangay_id)
    except (TypeError, ValueError):
        return None, ("Select your barangay.", 422)
    barangay = db.get(Barangay, wanted)
    if barangay is None:
        return None, ("That barangay was not found.", 422)
    if not barangay.is_active:
        return None, ("That barangay is not available yet.", 409)
    if not barangay.accepting_registrations:
        return None, (
            "That barangay is not accepting registrations yet.",
            409,
        )
    return barangay, None


def assert_user_barangay(role: str, barangay_id) -> None:
    """Invariant: every non-super_admin user has a barangay.

    Call this at every account-creation path. It raises ``ValueError`` so a
    caller that forgot to validate fails loudly in tests instead of silently
    storing an unowned account.
    """
    if role == ROLE_SUPER_ADMIN:
        if barangay_id is not None:
            raise ValueError("A super_admin must not belong to a barangay.")
        return
    if not barangay_id:
        raise ValueError(f"A {role} account requires a barangay.")


def require_permission(*required: str):
    """Dependency: authenticated, barangay-scoped, and holding ``required``.

    Permission checks are the backend authority; hiding UI is not security.
    A user with an explicit ``permissions`` list uses exactly that list,
    otherwise the role defaults apply (see ``models.ROLE_PERMISSIONS``).
    """

    def guard(
        request: Request, db: Session = Depends(get_db)
    ) -> tuple:
        user, role = get_current_user(request, db)
        if role == ROLE_SUPER_ADMIN:
            raise AuthError(
                "Platform administrators must use platform endpoints.", 403
            )
        # Every permission-gated route is barangay-scoped, so resolve the
        # tenant here: an account without one cannot act on tenant data.
        tenant_of(user)
        held = permissions_for(user)
        if not set(required).issubset(held):
            raise AuthError("Forbidden.", 403)
        return user, role

    return guard
