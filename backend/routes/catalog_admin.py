"""Admin catalog: draft, publish, and version history (plan sections 5.3, 6.4).

Every route is barangay-scoped through the Phase A tenancy helpers: another
barangay's document type is a 404, never a 403. Permissions:

- ``catalog.edit``   — read/create/replace the draft.
- ``catalog.publish`` — validate and publish.

The API is the authority; the Flutter editor only hides what the server would
refuse anyway.
"""

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from database import get_db
from models import DocumentType
from routes.document_types import _admin_json
from services import catalog
from services.tenancy import require_permission, tenant_of

router = APIRouter(prefix="/api/admin/document-types", tags=["catalog-admin"])

NOT_FOUND = {"success": False, "message": "Not found."}


def _visible(db: Session, doc_id: int, actor) -> DocumentType | None:
    tenant = tenant_of(actor)
    doc = db.get(DocumentType, doc_id)
    if doc is None or doc.barangay_id != tenant:
        return None
    return doc


async def _json_body(request: Request) -> dict:
    try:
        data = await request.json()
    except Exception:
        return {}
    return data if isinstance(data, dict) else {}


@router.get("")
def list_admin_types(
    current: tuple = Depends(require_permission("catalog.edit")),
    db: Session = Depends(get_db),
):
    """Every type of the caller's barangay, including drafts-only ones."""
    actor, _role = current
    rows = (
        db.query(DocumentType)
        .filter_by(barangay_id=tenant_of(actor))
        .order_by(DocumentType.name)
        .all()
    )
    return {"success": True, "data": [_admin_json(db, d) for d in rows]}


@router.get("/{doc_id}/draft")
def get_draft(
    doc_id: int,
    current: tuple = Depends(require_permission("catalog.edit")),
    db: Session = Depends(get_db),
):
    actor, _role = current
    doc = _visible(db, doc_id, actor)
    if doc is None:
        return JSONResponse(NOT_FOUND, status_code=404)
    draft = catalog.draft_of(db, doc)
    return {
        "success": True,
        "data": {
            "document_type_id": doc.id,
            "name": doc.name,
            "is_active": bool(doc.is_active),
            "published_version_id": doc.published_version_id,
            "published": (
                catalog.version_json(published, with_schema=True)
                if (published := catalog.published_of(db, doc)) is not None
                else None
            ),
            "draft": (
                catalog.version_json(draft, with_schema=True)
                if draft is not None
                else None
            ),
        },
    }


@router.put("/{doc_id}/draft")
async def put_draft(
    doc_id: int,
    request: Request,
    current: tuple = Depends(require_permission("catalog.edit")),
    db: Session = Depends(get_db),
):
    """Create or replace the unpublished draft.

    Replacing an unpublished draft is allowed. A published version is never
    touched: editing after publication always means a new draft.
    """
    actor, _role = current
    doc = _visible(db, doc_id, actor)
    if doc is None:
        return JSONResponse(NOT_FOUND, status_code=404)
    data = await _json_body(request)

    draft, errors, message = catalog.save_draft(db, doc, data, actor)
    if errors:
        db.rollback()
        return JSONResponse(
            {
                "success": False,
                "message": message or "The schema is invalid.",
                "errors": errors,
            },
            status_code=422,
        )
    db.commit()
    db.refresh(doc)
    return {
        "success": True,
        "message": "Draft saved.",
        "data": {
            "draft": catalog.version_json(draft, with_schema=True),
            "document_type": _admin_json(db, doc),
        },
    }


@router.post("/{doc_id}/publish")
def publish(
    doc_id: int,
    current: tuple = Depends(require_permission("catalog.publish")),
    db: Session = Depends(get_db),
):
    """Validate the draft, retire the old version, publish — one transaction."""
    actor, _role = current
    doc = _visible(db, doc_id, actor)
    if doc is None:
        return JSONResponse(NOT_FOUND, status_code=404)

    version, errors, message = catalog.publish_draft(db, doc, actor)
    if errors:
        db.rollback()
        return JSONResponse(
            {
                "success": False,
                "message": message or "The schema is invalid.",
                "errors": errors,
            },
            status_code=422,
        )
    if version is None:
        db.rollback()
        return JSONResponse(
            {"success": False, "message": message or "Nothing to publish."},
            status_code=422,
        )
    db.commit()
    db.refresh(doc)
    return {
        "success": True,
        "message": (
            f"Published version {version.version_number}. "
            "Changes apply to new requests only."
        ),
        "data": _admin_json(db, doc),
    }


@router.get("/{doc_id}/versions")
def list_versions(
    doc_id: int,
    current: tuple = Depends(require_permission("catalog.edit")),
    db: Session = Depends(get_db),
):
    """Version history: number, status, name, and who published it."""
    actor, _role = current
    doc = _visible(db, doc_id, actor)
    if doc is None:
        return JSONResponse(NOT_FOUND, status_code=404)
    drafts = catalog.draft_of(db, doc)
    published = catalog.published_of(db, doc)
    rows = [
        catalog.version_json(v)
        for v in doc.versions
    ]
    for row, version in zip(rows, doc.versions):
        row["is_published"] = published is not None and version.id == published.id
        row["is_draft"] = drafts is not None and version.id == drafts.id
    return {
        "success": True,
        "data": {
            "document_type_id": doc.id,
            "name": doc.name,
            "published_version_id": doc.published_version_id,
            "versions": rows,
        },
    }
