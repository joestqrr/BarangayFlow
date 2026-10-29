"""Public barangay directory — no authentication.

The signup screen needs the list of barangays before an account exists, so
this endpoint is public. It exposes directory fields only: never
``verification_policy``, ``workflow_config``, staff, or private configuration.
"""

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from database import get_db
from models import Barangay

router = APIRouter(prefix="/api/barangays", tags=["barangays"])

PUBLIC_FIELDS = (
    "id",
    "name",
    "slug",
    "city_municipality",
    "province",
    "psgc_code",
    "accepting_registrations",
)


def public_json(barangay: Barangay) -> dict:
    data = {field: getattr(barangay, field) for field in PUBLIC_FIELDS}
    data["accepting_registrations"] = bool(barangay.accepting_registrations)
    return data


@router.get("")
def list_barangays(db: Session = Depends(get_db)):
    """All active barangays; ``accepting_registrations`` says who can sign up."""
    rows = (
        db.query(Barangay)
        .filter(Barangay.is_active.is_(True))
        .order_by(Barangay.name.asc())
        .all()
    )
    return {"success": True, "data": [public_json(b) for b in rows]}
