"""Server-side reports (Phase 9).

Staff + admin, aggregates only — no resident PII leaves this endpoint
(counts and averages, never names, emails, or addresses).
"""

from datetime import datetime, timedelta, timezone

from flask import Blueprint, jsonify, request
from sqlalchemy import func

from extensions import db
from models import STATUSES, DocumentRequest, RequestStatusHistory
from services.auth import require_roles

reports_bp = Blueprint("reports", __name__, url_prefix="/api/reports")

TERMINAL = {"Completed", "Rejected", "Cancelled"}
MAX_SPAN_DAYS = 366


def _naive(dt: datetime) -> datetime:
    return dt.replace(tzinfo=None) if dt.tzinfo else dt


def _as_bound(dt: datetime) -> datetime:
    """Window bound matching the column type per dialect.

    PostgreSQL stores timestamptz: naive literals are read in the session
    timezone and silently shift the window, so bounds stay aware there.
    SQLite stores naive text: bounds stay naive for lexicographic compare.
    """
    if db.engine.dialect.name == "postgresql":
        return dt if dt.tzinfo else dt.replace(tzinfo=timezone.utc)
    return _naive(dt)


def _window():
    """Resolve (?days | ?from&to) to (start, end) naive-UTC datetimes."""
    now = datetime.now(timezone.utc)
    raw_from = (request.args.get("from") or "").strip()
    raw_to = (request.args.get("to") or "").strip()
    if raw_from or raw_to:
        if not (raw_from and raw_to):
            return None, ("Both from and to are required (YYYY-MM-DD).", 422)
        try:
            start = datetime.strptime(raw_from, "%Y-%m-%d").replace(
                tzinfo=timezone.utc
            )
            end = datetime.strptime(raw_to, "%Y-%m-%d").replace(
                tzinfo=timezone.utc
            ) + timedelta(days=1)
        except ValueError:
            return None, ("Invalid date (use YYYY-MM-DD).", 422)
        if end <= start:
            return None, ("to must be after from.", 422)
        if (end - start).days > MAX_SPAN_DAYS:
            return None, (f"Window is limited to {MAX_SPAN_DAYS} days.", 422)
        return (_as_bound(start), _as_bound(end)), None
    try:
        days = int(request.args.get("days", 30))
    except ValueError:
        return None, ("Invalid days.", 422)
    if days < 1 or days > MAX_SPAN_DAYS:
        return None, (f"days must be 1-{MAX_SPAN_DAYS}.", 422)
    end = now
    return (_as_bound(end - timedelta(days=days)), _as_bound(end)), None


@reports_bp.get("/summary")
@require_roles("staff", "admin")
def summary():
    window, err = _window()
    if err:
        return jsonify({"success": False, "message": err[0]}), err[1]
    start, end = window

    in_window = (DocumentRequest.created_at >= start) & (
        DocumentRequest.created_at < end
    )
    received = DocumentRequest.query.filter(in_window).count()

    by_status = {
        s: 0 for s in STATUSES
    }
    for status, count in (
        db.session.query(DocumentRequest.status, func.count())
        .filter(in_window)
        .group_by(DocumentRequest.status)
        .all()
    ):
        by_status[status] = count

    by_type = {}
    # Type names need a join (kept explicit for readability).
    from models import DocumentType

    for name, count in (
        db.session.query(DocumentType.name, func.count())
        .join(DocumentRequest, DocumentRequest.document_type_id == DocumentType.id)
        .filter(
            (DocumentRequest.created_at >= start)
            & (DocumentRequest.created_at < end)
        )
        .group_by(DocumentType.name)
        .all()
    ):
        by_type[name] = count

    # Transitions inside the window: completed / rejected counts.
    hist_in = (RequestStatusHistory.created_at >= start) & (
        RequestStatusHistory.created_at < end
    )
    completed = RequestStatusHistory.query.filter(
        hist_in, RequestStatusHistory.new_status == "Completed"
    ).count()
    rejected = RequestStatusHistory.query.filter(
        hist_in, RequestStatusHistory.new_status == "Rejected"
    ).count()

    # Current open backlog (all-time snapshot, labelled as such).
    outstanding = DocumentRequest.query.filter(
        ~DocumentRequest.status.in_(TERMINAL)
    ).count()

    # Avg processing time: Submitted(created_at) -> Completed(history) for
    # requests completed inside the window. None when no completions yet.
    avg_hours = None
    completed_sample = 0
    completions = RequestStatusHistory.query.filter(
        hist_in, RequestStatusHistory.new_status == "Completed"
    ).all()
    durations = []
    for h in completions:
        req = h.request
        if req is None or req.created_at is None or h.created_at is None:
            continue
        delta = _naive(h.created_at) - _naive(req.created_at)
        durations.append(delta.total_seconds() / 3600)
    if durations:
        completed_sample = len(durations)
        avg_hours = round(sum(durations) / len(durations), 1)

    # Per-day received counts (zero-filled across the window, inclusive).
    last_day = (end - timedelta(seconds=1)).date()
    per_day = {}
    day = start.date()
    while day <= last_day:
        per_day[day.isoformat()] = 0
        day += timedelta(days=1)
    for day_value, count in (
        db.session.query(
            func.date(DocumentRequest.created_at), func.count()
        )
        .filter(in_window)
        .group_by(func.date(DocumentRequest.created_at))
        .all()
    ):
        # SQLite returns the date as quoted text, PostgreSQL as a date —
        # normalize so both dialects hit the zero-filled keys above.
        key = str(day_value).strip().strip("'\"")
        if key in per_day:
            per_day[key] = count

    return jsonify(
        {
            "success": True,
            "data": {
                "from": start.date().isoformat(),
                "to": last_day.isoformat(),
                "received_total": received,
                "by_status": by_status,
                "by_type": by_type,
                "completed": completed,
                "rejected": rejected,
                "outstanding_now": outstanding,
                "avg_processing_hours": avg_hours,
                "completed_sample": completed_sample,
                "per_day": [
                    {"date": d, "received": c} for d, c in per_day.items()
                ],
            },
        }
    )
