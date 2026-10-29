"""In-app notifications: own list, mark read. Push/email stays pluggable (Phase 9+).

Only the caller's own notifications are ever returned. The denormalized
``barangay_id`` gives a second, independent tenant filter so a bad join or a
re-parented notification cannot leak a cross-barangay row.
"""

from fastapi import APIRouter, Depends, Request
from fastapi.responses import JSONResponse
from sqlalchemy.orm import Query, Session

from database import get_db
from models import Notification
from services.auth import get_current_user
from services.tenancy import is_super_admin

router = APIRouter(prefix="/api/notifications", tags=["notifications"])


def _own(db: Session, user) -> Query:
    """The caller's notifications, still filtered by tenant."""
    query = db.query(Notification).filter(Notification.user_id == user.id)
    if is_super_admin(user):
        # Platform accounts have no barangay; only tenant-less rows are theirs.
        return query.filter(Notification.barangay_id.is_(None))
    if user.barangay_id is None:
        return query.filter(Notification.barangay_id.is_(None))
    return query.filter(Notification.barangay_id == user.barangay_id)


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
    query = _own(db, user)
    if unread_only:
        query = query.filter(Notification.is_read.is_(False))
    rows = query.order_by(Notification.created_at.desc()).limit(limit).all()
    unread = _own(db, user).filter(Notification.is_read.is_(False)).count()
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
    note = _own(db, user).filter(Notification.id == notif_id).first()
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
    _own(db, user).filter(Notification.is_read.is_(False)).update(
        {"is_read": True}, synchronize_session=False
    )
    db.commit()
    return {"success": True, "message": "All marked as read."}
