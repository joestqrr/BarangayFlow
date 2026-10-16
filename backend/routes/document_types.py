"""Document type catalog — readable by any signed-in user.

Creating/editing is admin-only (per docs/requirements.md section 2);
staff see the read-only catalog unless an admin authorizes changes.
"""

from flask import Blueprint, jsonify, request

from extensions import db
from models import DocumentRequirement, DocumentType
from services.auth import require_auth, require_roles

doc_types_bp = Blueprint("doc_types", __name__, url_prefix="/api/document-types")


def _type_json(doc: DocumentType, with_requirements: bool = False) -> dict:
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
            DocumentRequirement.query.filter_by(document_type_id=doc.id)
            .order_by(DocumentRequirement.sort_order)
            .all()
        )
        data["requirements"] = [
            {"label": r.label, "detail": r.detail, "is_required": r.is_required}
            for r in reqs
        ]
    return data


@doc_types_bp.get("")
@require_auth
def list_types():
    docs = (
        DocumentType.query.filter_by(is_active=True)
        .order_by(DocumentType.name)
        .all()
    )
    return jsonify({"success": True, "data": [_type_json(d) for d in docs]})


@doc_types_bp.get("/<int:doc_id>")
@require_auth
def get_type(doc_id: int):
    doc = db.session.get(DocumentType, doc_id)
    if doc is None or not doc.is_active:
        return jsonify({"success": False, "message": "Not found."}), 404
    return jsonify({"success": True, "data": _type_json(doc, True)})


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


def _replace_requirements(doc: DocumentType, items: list) -> None:
    DocumentRequirement.query.filter_by(document_type_id=doc.id).delete()
    for i, entry in enumerate(items):
        db.session.add(
            DocumentRequirement(
                document_type_id=doc.id,
                label=entry["label"],
                detail=entry["detail"],
                is_required=entry["is_required"],
                sort_order=i,
            )
        )


@doc_types_bp.post("")
@require_roles("admin")
def create_type():
    """Admin-only: add a document type with optional requirements."""
    data = request.get_json(silent=True) or {}
    name = (data.get("name") or "").strip()
    if not name:
        return jsonify({"success": False, "message": "Name is required."}), 422
    if DocumentType.query.filter_by(name=name).first():
        return (
            jsonify(
                {"success": False, "message": "Document type already exists."}
            ),
            409,
        )
    reqs, err = _parse_requirements(data.get("requirements"))
    if err:
        return jsonify({"success": False, "message": err}), 422

    doc = DocumentType(
        name=name,
        description=(data.get("description") or "").strip() or None,
        fee_note=(data.get("fee_note") or "").strip() or "To be confirmed",
        processing_time_note=(data.get("processing_time_note") or "").strip()
        or "To be confirmed",
        pickup_note=(data.get("pickup_note") or "").strip() or None,
        is_active=bool(data.get("is_active", True)),
    )
    db.session.add(doc)
    db.session.flush()
    if reqs is not None:
        _replace_requirements(doc, reqs)
    db.session.commit()
    return (
        jsonify(
            {
                "success": True,
                "message": "Document type created.",
                "data": _type_json(doc, True),
            }
        ),
        201,
    )


@doc_types_bp.patch("/<int:doc_id>")
@require_roles("admin")
def update_type(doc_id: int):
    """Admin-only: edit notes, toggle active, or replace requirements."""
    doc = db.session.get(DocumentType, doc_id)
    if doc is None:
        return jsonify({"success": False, "message": "Not found."}), 404
    data = request.get_json(silent=True) or {}

    if "name" in data:
        name = (data.get("name") or "").strip()
        if not name:
            return jsonify({"success": False, "message": "Name is required."}), 422
        clash = DocumentType.query.filter_by(name=name).first()
        if clash is not None and clash.id != doc.id:
            return (
                jsonify(
                    {"success": False, "message": "Document type already exists."}
                ),
                409,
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
            return jsonify({"success": False, "message": err}), 422
        _replace_requirements(doc, reqs or [])
    db.session.commit()
    return jsonify(
        {
            "success": True,
            "message": "Document type updated.",
            "data": _type_json(doc, True),
        }
    )
