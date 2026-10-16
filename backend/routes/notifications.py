"""In-app notifications: own list, mark read. Push/email stays pluggable (Phase 9+)."""

from flask import Blueprint, g, jsonify, request

from extensions import db
from models import Notification
from services.auth import require_auth

notifications_bp = Blueprint(
    "notifications", __name__, url_prefix="/api/notifications"
)


def _notif_json(n: Notification) -> dict:
    return {
        "id": n.id,
        "title": n.title,
        "body": n.body,
        "is_read": n.is_read,
        "request_id": n.request_id,
        "created_at": n.created_at.isoformat() if n.created_at else None,
    }


@notifications_bp.get("")
@require_auth
def list_mine():
    unread_only = (request.args.get("unread_only") or "").lower() in (
        "1",
        "true",
        "yes",
    )
    try:
        limit = min(max(int(request.args.get("limit", 50)), 1), 100)
    except ValueError:
        return jsonify({"success": False, "message": "Invalid limit."}), 422
    query = Notification.query.filter_by(user_id=g.current_user.id)
    if unread_only:
        query = query.filter_by(is_read=False)
    rows = (
        query.order_by(Notification.created_at.desc()).limit(limit).all()
    )
    unread = (
        Notification.query.filter_by(user_id=g.current_user.id, is_read=False).count()
    )
    return jsonify(
        {
            "success": True,
            "data": {
                "items": [_notif_json(n) for n in rows],
                "unread_count": unread,
            },
        }
    )


@notifications_bp.patch("/<int:notif_id>/read")
@require_auth
def mark_read(notif_id: int):
    note = Notification.query.filter_by(
        id=notif_id, user_id=g.current_user.id
    ).first()
    if note is None:
        return jsonify({"success": False, "message": "Not found."}), 404
    note.is_read = True
    db.session.commit()
    return jsonify({"success": True, "data": _notif_json(note)})


@notifications_bp.post("/read-all")
@require_auth
def mark_all_read():
    Notification.query.filter_by(user_id=g.current_user.id, is_read=False).update(
        {"is_read": True}
    )
    db.session.commit()
    return jsonify({"success": True, "message": "All marked as read."})
