"""Why a resident cannot file another document request right now.

A barangay counter does not hand out two pending clearances to the same person:
it is duplicate paperwork, and it hides the first request's progress behind a
second one. The queue also has a finite number of clerks, so one account must
not be able to fill it.

Three rules, all enforced here rather than in Flutter, so the offline outbox and
any future caller obey them too:

1. **One open request per document type.** Cancelling or a rejection frees the
   slot; a ``Needs Correction`` request keeps it, because the resident should
   resubmit that one instead of filing a twin.
2. **Three open requests at once**, so one resident cannot occupy the queue.
3. **Five submissions in a rolling 24 hours**, counting cancelled and rejected
   rows. Without the window, cancel-and-refile would loop past rule 2 forever.

Rules 1 and 2 answer **409**: a state the resident has to resolve, which the
offline outbox must not retry for hours. Rule 3 answers **429**: purely a rate,
and the queued draft that hits it *should* be retried tomorrow.

Every refusal carries a stable ``code`` so a client can react without parsing
prose, matching the rest of this service.
"""

from datetime import datetime, timedelta, timezone

from sqlalchemy.orm import Session

from config import Config
from models import DocumentRequest
from services import workflow

#: How many requests one resident may have in flight at the same time. The
#: values come from ``Config`` (``REQUEST_*``) so a barangay can tune them, but
#: the defaults are the policy: one pending copy of each document, three open
#: in total, five submissions a day.
DEFAULT_MAX_OPEN_PER_TYPE = 1
DEFAULT_MAX_OPEN_TOTAL = 3
DEFAULT_MAX_PER_DAY = 5

#: The rolling window for the daily cap.
WINDOW = timedelta(hours=24)


def _limits() -> tuple[int, int, int]:
    return (
        getattr(Config, "REQUEST_MAX_OPEN_PER_TYPE", DEFAULT_MAX_OPEN_PER_TYPE),
        getattr(Config, "REQUEST_MAX_OPEN_TOTAL", DEFAULT_MAX_OPEN_TOTAL),
        getattr(Config, "REQUEST_MAX_PER_DAY", DEFAULT_MAX_PER_DAY),
    )


def _bound(db: Session, moment: datetime) -> datetime:
    """Window bound matching the column type per dialect.

    PostgreSQL stores ``timestamptz``, so the bound stays aware; SQLite stores
    naive text, so it is stripped for a lexicographic compare. Same rule as
    ``routes/reports.py``.
    """
    try:
        dialect = db.get_bind().dialect.name
    except Exception:
        dialect = "sqlite"
    if dialect == "postgresql":
        return moment if moment.tzinfo else moment.replace(tzinfo=timezone.utc)
    return moment.replace(tzinfo=None) if moment.tzinfo else moment


def _open_requests(db: Session, resident_id: int, document_type_id=None):
    query = db.query(DocumentRequest).filter(
        DocumentRequest.resident_user_id == resident_id,
        DocumentRequest.status.in_(workflow.ACTIVE_STATUSES),
    )
    if document_type_id is not None:
        query = query.filter(DocumentRequest.document_type_id == document_type_id)
    return query.order_by(DocumentRequest.created_at.desc()).all()


def refusal(db: Session, resident_id: int, doc) -> tuple | None:
    """The refusal tuple for this resident, or ``None`` when they may submit.

    Called by :func:`services.requests.create_request` after the document type
    and the identity gate are resolved, so the message can name the document.
    """
    max_per_type, max_open, max_per_day = _limits()

    same_type = _open_requests(db, resident_id, doc.id)
    if len(same_type) >= max_per_type:
        existing = same_type[0]
        reference = existing.reference_number
        if existing.status == "Needs Correction":
            message = (
                f"Your {doc.name} request ({reference}) is waiting for "
                "corrections. Open it and resubmit instead of filing a new one."
            )
        else:
            message = (
                f"You already have an open {doc.name} request ({reference}). "
                "Wait for the barangay to finish it, or cancel it if you no "
                "longer need it."
            )
        return message, 409, "request_already_open"

    open_now = _open_requests(db, resident_id)
    if len(open_now) >= max_open:
        return (
            f"You already have {len(open_now)} open requests. Wait for one to be "
            "completed before submitting another.",
            409,
            "too_many_open_requests",
        )

    since = _bound(db, datetime.now(timezone.utc) - WINDOW)
    recent = (
        db.query(DocumentRequest)
        .filter(
            DocumentRequest.resident_user_id == resident_id,
            DocumentRequest.created_at >= since,
        )
        .count()
    )
    if recent >= max_per_day:
        return (
            f"You have submitted {recent} requests in the last 24 hours. "
            "Please try again tomorrow, or ask at the barangay hall.",
            429,
            "daily_request_limit",
        )
    return None
