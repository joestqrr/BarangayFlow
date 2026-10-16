"""Health check — used by Phase 0 exit criteria and future CI."""

from flask import Blueprint, jsonify

health_bp = Blueprint("health", __name__, url_prefix="/api")


@health_bp.get("/health")
def health():
    return jsonify({"success": True, "message": "ok", "data": {"service": "barangayflow-api", "phase": 0}}), 200
