"""Delete identity evidence once its retention window has passed.

This is the only thing that removes evidence, and it is deliberately boring:

- **Dry run by default.** Nothing is deleted without ``--apply``.
- **Rows are never deleted.** The decision, its reason, the reviewer, the dates
  and the keyed ID hash stay; only the file paths are cleared. A resident whose
  evidence aged out still has a readable history.
- **Retention comes from the policy**, not from this file. A barangay that says
  "90 days" gets 90 days; one that says 7 gets 7.
- **One audit row per barangay per run**, ``verification.evidence_purged``, so
  "when did these files go?" is answerable later. The actor is NULL (a scheduled
  job, not a person).

The clock starts at the decision when there is one, otherwise at submission:
evidence that was never reviewed is still evidence, and keeping it forever
because nobody looked would be the worst outcome.

Usage::

    python tools/purge_verification_evidence.py                 # dry run, all barangays
    python tools/purge_verification_evidence.py --barangay 3     # one tenant
    python tools/purge_verification_evidence.py --apply          # actually delete
"""

from __future__ import annotations

import argparse
import os
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

BACKEND = Path(__file__).resolve().parents[1] / "backend"
if str(BACKEND) not in sys.path:
    sys.path.insert(0, str(BACKEND))

# Nothing from `backend/` is imported at module load on purpose: `models`
# builds the SQLAlchemy engine when it is imported, and a relative SQLite URL or
# evidence folder would then resolve against whatever directory the operator ran
# the command from. `main()` changes directory first; the helpers import lazily
# so importing this module from a test never moves the process.
def _rows_for(db, barangay, *, now: datetime | None = None):
    """Evidence past its retention window for one barangay.

    Returns ``[(row, deadline, relatives)]``. A row with no stored file at all
    is skipped: there is nothing to purge, and reporting it as work would make
    every run look busy.
    """
    from models import IdentityVerification
    from services import verification, evidence  # noqa: F401  (evidence used by caller)

    now = now or datetime.now(timezone.utc)
    policy = verification.load_policy(barangay)
    days = policy.get("retention_days") or verification.DEFAULT_POLICY.get("retention_days") or 90
    cutoff = now - timedelta(days=int(days))

    due = []
    for row in (
        db.query(IdentityVerification)
        .filter(IdentityVerification.barangay_id == barangay.id)
        .all()
    ):
        # A resident who is mid-resubmission must keep their latest files until
        # the decision; the clock restarts on every submission.
        stamp = row.reviewed_at or row.submitted_at or row.created_at
        if stamp is None:
            continue
        if stamp.tzinfo is None:  # SQLite stores naive timestamps
            stamp = stamp.replace(tzinfo=timezone.utc)
        if stamp > cutoff:
            continue
        relatives = []
        for slot in verification.EVIDENCE_SLOTS:
            relative = getattr(row, slot["column"], None)
            if relative:
                relatives.append((slot["column"], relative))
        if relatives:
            due.append((row, cutoff, relatives))
    return due, int(days)


def purge_for_barangay(db, barangay, *, apply: bool, now=None):
    """Purge one barangay. Returns a summary dict; writes an audit row when
    ``apply`` is true and at least one file was removed."""
    from models import AuditLog
    from services import evidence, verification

    due, days = _rows_for(db, barangay, now=now)
    removed = 0
    missing = 0
    cleared_rows = 0
    for row, _cutoff, relatives in due:
        paths = [relative for _column, relative in relatives]
        if apply:
            gone = evidence.purge(paths)
            removed += gone
            missing += len(paths) - gone
            for column, _relative in relatives:
                setattr(row, column, None)
            cleared_rows += 1
    if apply and cleared_rows:
        db.add(
            AuditLog(
                barangay_id=barangay.id,
                actor_user_id=None,
                action="verification.evidence_purged",
                details=(
                    f"retention {days} days: cleared {cleared_rows} submission(s), "
                    f"{removed} file(s) deleted"
                    + (f", {missing} already missing" if missing else "")
                ),
            )
        )
    return {
        "barangay": barangay.name,
        "retention_days": days,
        "rows": cleared_rows if apply else len(due),
        "files": len([p for _r, _c, rel in due for _col, p in rel]) if not apply else removed,
        "missing": missing,
    }


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--apply",
        action="store_true",
        help="actually delete files (default is a dry run)",
    )
    parser.add_argument("--barangay", type=int, help="limit to one barangay id")
    args = parser.parse_args(argv)

    # Both the SQLite default URL and the evidence tree are relative to the
    # backend folder, so the tool must not care which directory it is run from.
    os.chdir(BACKEND)

    from database import SessionLocal
    from models import Barangay

    db = SessionLocal()
    try:
        query = db.query(Barangay)
        if args.barangay is not None:
            query = query.filter(Barangay.id == args.barangay)
        barangays = [b for b in query.all() if b.verification_policy is not None]
        if not barangays:
            print("No barangay has a published identity policy. Nothing to purge.")
            return 0

        total_rows = 0
        total_files = 0
        for barangay in barangays:
            summary = purge_for_barangay(db, barangay, apply=args.apply)
            total_rows += summary["rows"]
            total_files += summary["files"]
            if summary["rows"]:
                print(
                    f"{summary['barangay']}: {summary['rows']} submission(s), "
                    f"{summary['files']} file(s)"
                    + (f", {summary['missing']} missing" if summary["missing"] else "")
                    + f" (retention {summary['retention_days']} days)"
                )
        if args.apply:
            db.commit()
            print(f"deleted {total_files} file(s) across {total_rows} submission(s)")
        else:
            db.rollback()
            print(
                f"dry run: {total_files} file(s) across {total_rows} submission(s) "
                f"would be deleted — re-run with --apply"
            )
        return 0
    finally:
        db.close()


if __name__ == "__main__":
    sys.exit(main())