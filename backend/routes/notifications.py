"""In-app notifications: own list, mark read. Push/email stays pluggable (Phase 9+)."""

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Session

from database import get_db
from models import Notification
from services.auth import get_current_user

router = APIRouter(prefix="/api/notifications", tags=["notifications"])


def _notif_json(n: Notification) -> dict:
    return {
        "id": n.id,
        "title": n.title,
        "body": n.body,
        "is_read": n.is_read,
        "request_id": n.request_id,
        "created_at": n.created_at.isoformat() if n.created_at else None,
    }


@router.get("")
def list_mine(
    request: Request,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, _role = current
    q = request.query_params
    unread_only = (q.get("unread_only") or "").lower() in ("1", "true", "yes")
    try:
        limit = min(max(int(q.get("limit", 50)), 1), 100)
    except ValueError:
        return JSONResponse({"success": False, "message": "Invalid limit."}, status_code=422)
    query = db.query(Notification).filter_by(user_id=user.id)
    if unread_only:
        query = query.filter_by(is_read=False)
    rows = query.order_by(Notification.created_at.desc()).limit(limit).all()
    unread = db.query(Notification).filter_by(user_id=user.id, is_read=False).count()
    return {
        "success": True,
        "data": {
            "items": [_notif_json(n) for n in rows],
            "unread_count": unread,
        },
    }


@router.patch("/{notif_id}/read")
def mark_read(
    notif_id: int,
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, _role = current
    note = db.query(Notification).filter_by(id=notif_id, user_id=user.id).first()
    if note is None:
        return JSONResponse({"success": False, "message": "Not found."}, status_code=404)
    note.is_read = True
    db.commit()
    return {"success": True, "data": _notif_json(note)}


@router.post("/read-all")
def mark_all_read(
    current: tuple = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    user, _role = current
    db.query(Notification).filter_by(user_id=user.id, is_read=False).update(
        {"is_read": True}
    )
    db.commit()
    return {"success": True, "message": "All marked as read."}
