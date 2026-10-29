"""Document type catalog — readable by any signed-in user.

Phase A: every read and write is scoped to the caller's barangay. Two
barangays may both offer "Barangay Clearance"; names are unique per tenant.
Creating/editing requires the ``catalog.edit`` permission.
"""

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from database import get_db
from models import DocumentRequirement, DocumentType
from services.auth import get_current_user
from services.tenancy import require_permission, tenant_of, tenant_query

router = APIRouter(prefix="/api/document-types", tags=["document-types"])


def _visible(db: Session, doc_id: int, user) -> DocumentType | None:
    """One document type, but only from the caller's barangay."""
    tenant = tenant_of(user)
    doc = db.get(DocumentType, doc_id)
    if doc is None or doc.barangay_id != tenant:
        return None
    return doc


def _type_json(db: Session, doc: DocumentType, with_requirements: bool = False) -> dict:
    data = {
        "id": doc.id,
        "name": doc.name,
        "description": doc.description,
        "fee_note": doc.fee_note,
        "processing_time_note": doc.processing_time_note,
        "pickup_note": doc.pickup_note,
    }
    if with_requirements:
        reqs = (
            db.query(DocumentRequirement)
            .filter_by(document_type_id=doc.id)
            .order_by(DocumentRequirement.sort_order)
            .all()
        )
        data["requirements"] = [
            {"label": r.label, "detail": r.detail, "is_required": r.is_required}
            for r in reqs
        ]
    return data


@router.get("")
def list_types(
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, _role = current
    docs = (
        tenant_query(db, DocumentType, user)
        .filter_by(is_active=True)
        .order_by(DocumentType.name)
        .all()
    )
    return {"success": True, "data": [_type_json(db, d) for d in docs]}


@router.get("/{doc_id}")
def get_type(
    doc_id: int,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, _role = current
    doc = _visible(db, doc_id, user)
    if doc is None or not doc.is_active:
        return JSONResponse({"success": False, "message": "Not found."}, status_code=404)
    return {"success": True, "data": _type_json(db, doc, True)}


def _parse_requirements(raw) -> tuple[list | None, str | None]:
    """Validate an optional requirements payload. Returns (items, error)."""
    if raw is None:
        return None, None
    if not isinstance(raw, list):
        return None, "Requirements must be a list."
    items = []
    for entry in raw:
        if not isinstance(entry, dict):
            return None, "Each requirement needs a label."
        label = (entry.get("label") or "").strip()
        if not label:
            return None, "Each requirement needs a label."
        items.append(
            {
                "label": label,
                "detail": (entry.get("detail") or "").strip() or None,
                "is_required": bool(entry.get("is_required", True)),
            }
        )
    return items, None


def _replace_requirements(db: Session, doc: DocumentType, items: list) -> None:
    db.query(DocumentRequirement).filter_by(document_type_id=doc.id).delete()
    for i, entry in enumerate(items):
        db.add(
            DocumentRequirement(
                document_type_id=doc.id,
                label=entry["label"],
                detail=entry["detail"],
                is_required=entry["is_required"],
                sort_order=i,
            )
        )


async def _json_body(request: Request) -> dict:
    try:
        data = await request.json()
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


@router.post("")
async def create_type(
    request: Request,
    current: tuple = Depends(require_permission("catalog.edit")),
    db: Session = Depends(get_db),
):
    """Add a document type to the caller's barangay."""
    user, _role = current
    tenant = tenant_of(user)
    data = await _json_body(request)
    name = (data.get("name") or "").strip()
    if not name:
        return JSONResponse({"success": False, "message": "Name is required."}, status_code=422)
    if db.query(DocumentType).filter_by(barangay_id=tenant, name=name).first():
        return JSONResponse(
            {"success": False, "message": "Document type already exists."},
            status_code=409,
        )
    reqs, err = _parse_requirements(data.get("requirements"))
    if err:
        return JSONResponse({"success": False, "message": err}, status_code=422)

    doc = DocumentType(
        barangay_id=tenant,
        name=name,
        description=(data.get("description") or "").strip() or None,
        fee_note=(data.get("fee_note") or "").strip() or "To be confirmed",
        processing_time_note=(data.get("processing_time_note") or "").strip()
        or "To be confirmed",
        pickup_note=(data.get("pickup_note") or "").strip() or None,
        is_active=bool(data.get("is_active", True)),
    )
    db.add(doc)
    db.flush()
    if reqs is not None:
        _replace_requirements(db, doc, reqs)
    db.commit()
    db.refresh(doc)
    return JSONResponse(
        {
            "success": True,
            "message": "Document type created.",
            "data": _type_json(db, doc, True),
        },
        status_code=201,
    )


@router.patch("/{doc_id}")
async def update_type(
    doc_id: int,
    request: Request,
    current: tuple = Depends(require_permission("catalog.edit")),
    db: Session = Depends(get_db),
):
    """Edit notes, toggle active, or replace requirements (own barangay)."""
    user, _role = current
    doc = _visible(db, doc_id, user)
    if doc is None:
        return JSONResponse({"success": False, "message": "Not found."}, status_code=404)
    data = await _json_body(request)

    if "name" in data:
        name = (data.get("name") or "").strip()
        if not name:
            return JSONResponse({"success": False, "message": "Name is required."}, status_code=422)
        clash = db.query(DocumentType).filter_by(
            barangay_id=doc.barangay_id, name=name
        ).first()
        if clash is not None and clash.id != doc.id:
            return JSONResponse(
                {"success": False, "message": "Document type already exists."},
                status_code=409,
            )
        doc.name = name
    for field in ("description", "pickup_note"):
        if field in data:
            setattr(doc, field, (data.get(field) or "").strip() or None)
    for field in ("fee_note", "processing_time_note"):
        if field in data:
            value = (data.get(field) or "").strip()
            setattr(doc, field, value or "To be confirmed")
    if "is_active" in data:
        doc.is_active = bool(data.get("is_active"))
    if "requirements" in data:
        reqs, err = _parse_requirements(data.get("requirements"))
        if err:
            return JSONResponse({"success": False, "message": err}, status_code=422)
        _replace_requirements(db, doc, reqs or [])
    db.commit()
    db.refresh(doc)
    return {
        "success": True,
        "message": "Document type updated.",
        "data": _type_json(db, doc, True),
    }
