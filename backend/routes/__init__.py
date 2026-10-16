"""Route blueprints. Import each domain blueprint here."""

from routes.admin import admin_bp
from routes.auth import auth_bp
from routes.health import health_bp

__all__ = ["admin_bp", "auth_bp", "health_bp"]
