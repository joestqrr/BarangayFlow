"""Document type catalog — readable by any signed-in user."""

from flask import Blueprint, jsonify

from extensions import db
from models import DocumentRequirement, DocumentType
from services.auth import require_auth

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
