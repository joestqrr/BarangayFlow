"""Public barangay directory — no authentication.

The signup screen needs the list of barangays before an account exists, so
this endpoint is public. It exposes directory fields only: never
``verification_policy``, ``workflow_config``, staff, or private configuration.
"""

from fastapi import APIRouter, Depends
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from database import get_db
from models import Barangay
from routes.document_types import published_catalog
from services.it107 import purok_count_for

router = APIRouter(prefix="/api/barangays", tags=["barangays"])

PUBLIC_FIELDS = (
    "id",
    "name",
    "slug",
    "city_municipality",
    "province",
    "psgc_code",
    "accepting_registrations",
    "purok_count",
)


def public_json(barangay: Barangay) -> dict:
    data = {
        field: getattr(barangay, field)
        for field in PUBLIC_FIELDS
        if field != "purok_count"
    }
    data["accepting_registrations"] = bool(barangay.accepting_registrations)
    # The signup form builds its Purok list from this: La Union has 12, Bay-ang
    # has 8, and so on. It is public directory information, not policy.
    data["purok_count"] = purok_count_for(barangay.psgc_code)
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


# Public catalog fields: what a signed-out visitor may read. Never the draft,
# never the schema internals, never per-barangay configuration.
PUBLIC_CATALOG_FIELDS = (
    "id",
    "name",
    "description",
    "fee_note",
    "processing_time_note",
    "pickup_note",
    "version_number",
)


@router.get("/{barangay_id}/document-types")
def list_document_types(barangay_id: int, db: Session = Depends(get_db)):
    """Published catalog for one barangay (no auth, no drafts)."""
    barangay = db.get(Barangay, barangay_id)
    if barangay is None or not barangay.is_active:
        return JSONResponse(
            {"success": False, "message": "Not found."}, status_code=404
        )
    catalog = [
        {field: entry.get(field) for field in PUBLIC_CATALOG_FIELDS}
        for entry in published_catalog(db, barangay.id)
    ]
    return {
        "success": True,
        "data": {
            "barangay": public_json(barangay),
            "document_types": catalog,
        },
    }
