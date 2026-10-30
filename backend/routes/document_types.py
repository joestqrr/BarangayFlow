"""Document type catalog — readable by any signed-in user.

Phase A: every read and write is scoped to the caller's barangay. Two
barangays may both offer "Barangay Clearance"; names are unique per tenant.

Phase B: residents only ever see **published** versions. Resident-facing
content (name, description, notes, form schema, attachment slots) comes from
the published version, never from the type row. Creating or editing content
requires ``catalog.edit`` and always writes a draft; publishing lives in
``routes/catalog_admin.py`` behind ``catalog.publish``.
"""

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from database import get_db
from models import DocumentType
from services import catalog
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


def published_json(doc: DocumentType, version, with_schema: bool = False) -> dict:
    """Resident-facing shape, built from the published version only.

    ``requirements`` keeps the v0.1 ``{label, detail, is_required}`` shape so
    older clients keep rendering a checklist; the slot ``key`` is what the
    attachment endpoint expects.
    """
    schema = version.schema_dict() if version is not None else {}
    slots = [
        slot
        for slot in (schema.get("attachments") or [])
        if isinstance(slot, dict)
    ]
    data = {
        "id": doc.id,
        "name": (version.name if version is not None else doc.name),
        "description": version.description if version is not None else None,
        "fee_note": version.fee_note if version is not None else None,
        "processing_time_note": (
            version.processing_time_note if version is not None else None
        ),
        "eligibility_note": version.eligibility_note if version is not None else None,
        "pickup_note": version.pickup_note if version is not None else None,
        "instructions": version.instructions if version is not None else None,
        "version_number": version.version_number if version is not None else None,
        "published_version_id": doc.published_version_id,
        "is_active": bool(doc.is_active),
        "requirements": [
            {
                "key": slot.get("key"),
                "label": slot.get("label"),
                "detail": None,
                "is_required": bool(slot.get("required")),
                "accept": list(slot.get("accept") or []),
                "max_mb": slot.get("max_mb"),
            }
            for slot in slots
        ],
    }
    if with_schema:
        data["schema"] = schema
    return data


def published_catalog(db: Session, barangay_id: int) -> list:
    """Every active type of a barangay that has a published version."""
    rows = (
        db.query(DocumentType)
        .filter_by(barangay_id=barangay_id, is_active=True)
        .order_by(DocumentType.name)
        .all()
    )
    out = []
    for doc in rows:
        version = catalog.published_of(db, doc)
        if version is None:
            # A draft-only type is not orderable yet, so it is not listed.
            continue
        out.append(published_json(doc, version))
    return out


@router.get("")
def list_types(
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, _role = current
    return {"success": True, "data": published_catalog(db, tenant_of(user))}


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
    version = catalog.published_of(db, doc)
    if version is None:
        return JSONResponse({"success": False, "message": "Not found."}, status_code=404)
    return {"success": True, "data": published_json(doc, version, with_schema=True)}


async def _json_body(request: Request) -> dict:
    try:
        data = await request.json()
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


def _content_error(errors: dict, message: str) -> JSONResponse:
    return JSONResponse(
        {"success": False, "message": message, "errors": errors},
        status_code=422,
    )


@router.post("")
async def create_type(
    request: Request,
    current: tuple = Depends(require_permission("catalog.edit")),
    db: Session = Depends(get_db),
):
    """Add a document type (plus its first draft) to the caller's barangay."""
    user, _role = current
    tenant = tenant_of(user)
    data = await _json_body(request)
    name = (data.get("name") or "").strip()
    if not name:
        return _content_error({"name": "Name is required."}, "Name is required.")
    if db.query(DocumentType).filter_by(barangay_id=tenant, name=name).first():
        return JSONResponse(
            {"success": False, "message": "Document type already exists."},
            status_code=409,
        )

    doc = DocumentType(
        barangay_id=tenant,
        name=name,
        is_active=bool(data.get("is_active", True)),
    )
    db.add(doc)
    db.flush()
    # Every type starts as a draft: residents see nothing until it publishes.
    payload = dict(data)
    payload.setdefault("name", name)
    draft, errors, message = catalog.save_draft(db, doc, payload, user)
    if errors:
        db.rollback()
        return _content_error(errors, message or "The schema is invalid.")
    db.commit()
    db.refresh(doc)
    return JSONResponse(
        {
            "success": True,
            "message": "Document type created as a draft.",
            "data": _admin_json(db, doc),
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
    """Edit the caller's type: the stable label, active flag, and draft content.

    Content changes always land in a draft — a published version is immutable.
    """
    user, _role = current
    doc = _visible(db, doc_id, user)
    if doc is None:
        return JSONResponse({"success": False, "message": "Not found."}, status_code=404)
    data = await _json_body(request)

    if "name" in data:
        name = (data.get("name") or "").strip()
        if not name:
            return _content_error({"name": "Name is required."}, "Name is required.")
        clash = db.query(DocumentType).filter_by(
            barangay_id=doc.barangay_id, name=name
        ).first()
        if clash is not None and clash.id != doc.id:
            return JSONResponse(
                {"success": False, "message": "Document type already exists."},
                status_code=409,
            )
        doc.name = name
    if "is_active" in data:
        doc.is_active = bool(data.get("is_active"))

    content_keys = set(catalog.CONTENT_FIELDS) | {"name"}
    if content_keys & set(data):
        draft, errors, message = catalog.save_draft(db, doc, data, user)
        if errors:
            db.rollback()
            return _content_error(errors, message or "The schema is invalid.")
        db.commit()
        db.refresh(doc)
        return {
            "success": True,
            "message": "Draft saved. Publish it to show it to residents.",
            "data": _admin_json(db, doc),
        }

    db.commit()
    db.refresh(doc)
    return {
        "success": True,
        "message": "Document type updated.",
        "data": _admin_json(db, doc),
    }


def _admin_json(db: Session, doc: DocumentType) -> dict:
    """Admin view: the stable label plus draft/published summaries."""
    draft = catalog.draft_of(db, doc)
    published = catalog.published_of(db, doc)
    data = {
        "id": doc.id,
        "name": doc.name,
        "is_active": bool(doc.is_active),
        "published_version_id": doc.published_version_id,
        "published": (
            catalog.version_json(published, with_schema=True)
            if published is not None
            else None
        ),
        "draft": (
            catalog.version_json(draft, with_schema=True) if draft is not None else None
        ),
        "updated_at": doc.updated_at.isoformat() if doc.updated_at else None,
    }
    # Flat resident-facing keys, so older staff screens keep rendering a row.
    data["description"] = published.description if published is not None else None
    data["fee_note"] = published.fee_note if published is not None else None
    data["processing_time_note"] = (
        published.processing_time_note if published is not None else None
    )
    data["pickup_note"] = published.pickup_note if published is not None else None
    return data


__all__ = ["router", "published_json", "published_catalog", "_admin_json"]
