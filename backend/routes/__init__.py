"""Route routers. Import each domain router here."""

from routes.admin import router as admin_router
from routes.auth import router as auth_router
from routes.barangays import router as barangays_router
from routes.document_types import router as doc_types_router
from routes.health import router as health_router
from routes.notifications import router as notifications_router
from routes.reports import router as reports_router
from routes.requests import router as requests_router
from routes.staff import router as staff_router
from routes.verification import router as verification_router
from routes.verification import staff_router as staff_verifications_router

__all__ = [
    "admin_router",
    "auth_router",
    "barangays_router",
    "doc_types_router",
    "health_router",
    "notifications_router",
    "reports_router",
    "requests_router",
    "staff_router",
    "staff_verifications_router",
    "verification_router",
]
