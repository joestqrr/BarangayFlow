"""Health check — used by Phase 0 exit criteria and future CI."""

from flask import Blueprint, jsonify
from sqlalchemy import text

from extensions import db

health_bp = Blueprint("health", __name__, url_prefix="/api")


@health_bp.get("/health")
def health():
    try:
        db.session.execute(text("SELECT 1"))
        db_status = "up"
    except Exception:
        db_status = "down"
    return jsonify({"success": True, "message": "ok", "data": {"service": "barangayflow-api", "phase": 5, "db": db_status}}), 200
