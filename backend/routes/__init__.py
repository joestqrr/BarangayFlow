"""Route blueprints. Import each domain blueprint here."""

from routes.admin import admin_bp
from routes.auth import auth_bp
from routes.document_types import doc_types_bp
from routes.health import health_bp
from routes.notifications import notifications_bp
from routes.reports import reports_bp
from routes.requests import requests_bp
from routes.staff import staff_bp

__all__ = [
    "admin_bp",
    "auth_bp",
    "doc_types_bp",
    "health_bp",
    "notifications_bp",
    "reports_bp",
    "requests_bp",
    "staff_bp",
]
