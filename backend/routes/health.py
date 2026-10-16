"""Health check — used by Phase 0 exit criteria and future CI."""

from fastapi import APIRouter, Depends
from fastapi.responses import JSONResponse
from sqlalchemy import text
from sqlalchemy.orm import Session

from database import get_db

router = APIRouter(prefix="/api", tags=["health"])


@router.get("/health")
def health(db: Session = Depends(get_db)):
    try:
        db.execute(text("SELECT 1"))
        db_status = "up"
    except Exception:
        db_status = "down"
    return JSONResponse(
        {"success": True, "message": "ok",
         "data": {"service": "barangayflow-api", "phase": 6, "db": db_status}},
        status_code=200,
    )
