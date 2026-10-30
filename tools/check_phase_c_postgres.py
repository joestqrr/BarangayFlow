"""Phase C round-trip against a real PostgreSQL scratch database.

Phase C adds **no migration** — ``barangays.workflow_config`` already existed
as JSON from Phase A. So instead of a schema round-trip this script proves the
*configuration* round-trips on PostgreSQL: the JSON blob survives the column,
the seed's two pilot configs validate and do not strand, a published config
rewrites no request, and the transition authority reads the config from the
database rather than from a process-local default.

Fictional rows only. Never point this at a database you care about:

    $env:DATABASE_URL = "postgresql://postgres@127.0.0.1:55434/bf_phase_c"
    python tools/check_phase_c_postgres.py
"""

import sys
from datetime import datetime, timezone
from pathlib import Path

import sqlalchemy as sa
from alembic import command
from alembic.config import Config

BACKEND = Path(__file__).resolve().parents[1] / "backend"
if str(BACKEND) not in sys.path:
    sys.path.insert(0, str(BACKEND))

from config import database_uri  # noqa: E402

URL = database_uri()
assert URL.startswith("postgresql://"), URL.split("@")[-1]

PASSED = 0
FAILED = []


def check(label: str, condition, detail: str = "") -> None:
    global PASSED
    if condition:
        PASSED += 1
        print(f"  ok   {label}")
    else:
        FAILED.append(label)
        print(f"  FAIL {label} {detail}")


def alembic_config() -> Config:
    cfg = Config(str(BACKEND / "alembic.ini"))
    cfg.set_main_option("script_location", str(BACKEND / "migrations"))
    return cfg


def main() -> int:
    print(f"target: {URL.split('@')[-1]}")
    command.upgrade(alembic_config(), "head")

    from database import SessionLocal  # noqa: E402
    from models import (  # noqa: E402
        Barangay,
        DocumentRequest,
        DocumentType,
        DocumentTypeVersion,
        Notification,
        RequestStatusHistory,
        User,
    )
    from seed import seed_all  # noqa: E402
    from services import requests as req_svc  # noqa: E402
    from services import workflow  # noqa: E402

    db = SessionLocal()
    try:
        print("seed")
        first = seed_all(db)
        second = seed_all(db)
        check("seed is idempotent", first == second, f"{first} != {second}")
        check("two pilot workflows seeded", first["workflow_configs"] == 2)

        p9 = db.query(Barangay).filter_by(name="Poblacion 9").one()
        lu = db.query(Barangay).filter_by(name="La Union").one()

        print("config from the JSON column")
        p9_config = workflow.load_config(p9)
        lu_config = workflow.load_config(lu)
        check(
            "Poblacion 9 relabels Under Review",
            p9_config["status_labels"]["Under Review"] == "For Review",
        )
        check(
            "La Union disables cancellation",
            lu_config["cancellation_enabled"] is False,
        )
        check("the two pilot configs differ", p9_config != lu_config)
        check("Poblacion 9 config validates", workflow.validate_config(p9_config, db, p9.id)[1] == {})
        check("La Union config validates", workflow.validate_config(lu_config, db, lu.id)[1] == {})
        check("Poblacion 9 has no stranding", workflow.stranding_errors(db, p9.id, p9_config) == [])

        # Drop the identity map so the values really come back from PostgreSQL.
        db.expire_all()
        check(
            "config round-trips through the JSON column",
            workflow.load_config(db.get(Barangay, p9.id)) == p9_config,
        )

        print("a config change rewrites no request")
        doc = db.query(DocumentType).filter_by(barangay_id=p9.id).first()
        version = db.get(DocumentTypeVersion, doc.published_version_id)
        resident = db.query(User).filter_by(email="maria.santos@example.com").one()
        admin = db.query(User).filter_by(email="p9.admin@example.com").one()
        now = datetime.now(timezone.utc)
        request = DocumentRequest(
            reference_number="POB9-2026-900001",
            barangay_id=p9.id,
            resident_user_id=resident.id,
            document_type_id=doc.id,
            document_type_version_id=version.id,
            document_type_name_snapshot=version.name,
            # No required slots, so the Phase B gate does not interfere.
            terms_snapshot={"name": version.name, "attachments": [], "schema": {}},
            form_data={"complete_address": "18 Sampaguita St."},
            requirements_complete=True,
            purpose="Employment",
            status="Submitted",
            created_at=now,
            updated_at=now,
        )
        db.add(request)
        db.flush()
        db.add(
            RequestStatusHistory(
                request_id=request.id,
                actor_user_id=resident.id,
                prev_status=None,
                new_status="Submitted",
            )
        )
        db.commit()
        request_id = request.id

        # Phase D's identity gate sits beside the Phase B requirements gate in
        # `transition`. This script tests the Phase C transition authority, so
        # the fixture resident is marked verified instead of weakening the
        # gate it does not test.
        resident.verification_status = "verified"
        db.commit()

        def snapshot():
            db.expire_all()
            row = db.get(DocumentRequest, request_id)
            return (
                row.status,
                dict(row.terms_snapshot),
                dict(row.form_data),
                db.query(RequestStatusHistory).filter_by(request_id=request_id).count(),
                db.query(Notification).filter_by(request_id=request_id).count(),
            )

        before = snapshot()
        proposed = workflow.merge_config(
            p9_config,
            {
                "status_labels": {"Under Review": "For Review"},
                "required_remarks": {"Processing": True},
            },
        )
        config, errors = workflow.validate_config(proposed, db, p9.id)
        check("proposed config validates", errors == {}, str(errors))
        p9.workflow_config = config
        db.commit()
        check("publishing a config rewrote nothing", snapshot() == before)

        print("the transition authority reads that config")
        row = db.get(DocumentRequest, request_id)
        ok, err = req_svc.transition(db, row, admin, "admin", "Under Review")
        check("Submitted -> Under Review accepted", ok and err is None, str(err))

        row = db.get(DocumentRequest, request_id)
        ok, err = req_svc.transition(db, row, admin, "admin", "Processing")
        check(
            "Processing now demands a remark",
            (not ok) and err is not None and err[2] == "remarks_required",
            str(err),
        )

        row = db.get(DocumentRequest, request_id)
        ok, err = req_svc.transition(db, row, admin, "admin", "Processing", remarks="Approved.")
        check("Processing with a remark accepted", ok and err is None, str(err))
        check(
            "history is append-only and complete",
            db.query(RequestStatusHistory).filter_by(request_id=request_id).count() == 3,
        )
        notes = db.query(Notification).filter_by(request_id=request_id).all()
        check("resident notification written", bool(notes))
        check(
            "notification uses the configured label",
            any("for review" in n.title.lower() for n in notes),
            str([n.title for n in notes]),
        )

        print("the stranding gate sees live rows")
        stranded = workflow.stranding_errors(
            db,
            p9.id,
            {
                **workflow.load_config(p9),
                "disabled_transitions": [
                    ["Under Review", "Processing"],
                    ["Under Review", "Needs Correction"],
                    ["Under Review", "Rejected"],
                ],
            },
        )
        check("a status holding a request cannot lose its exit", bool(stranded))
        check(
            "the refusal names that status",
            bool(stranded) and stranded[0]["status"] == "Under Review",
            str(stranded),
        )

        print("cancellation is refused where the barangay disabled it")
        lu_request = DocumentRequest(
            reference_number="LAU-2026-900001",
            barangay_id=lu.id,
            resident_user_id=db.query(User).filter_by(email="launion.resident@example.com").one().id,
            document_type_id=db.query(DocumentType).filter_by(barangay_id=lu.id).first().id,
            document_type_version_id=db.query(DocumentTypeVersion)
            .filter_by(document_type_id=db.query(DocumentType).filter_by(barangay_id=lu.id).first().id)
            .first()
            .id,
            terms_snapshot={"name": "Barangay Clearance", "attachments": [], "schema": {}},
            form_data={},
            requirements_complete=True,
            purpose="Employment",
            status="Submitted",
            created_at=now,
            updated_at=now,
        )
        db.add(lu_request)
        db.commit()
        lu_resident = db.query(User).filter_by(email="launion.resident@example.com").one()
        ok, err = req_svc.cancel_request(db, lu_request, lu_resident, "resident")
        check(
            "La Union refuses a resident cancellation",
            (not ok) and err is not None and err[1] == 422 and err[2] == "invalid_transition",
            str(err),
        )

        # Verify the column type really is JSON on PostgreSQL, not a text blob.
        with sa.create_engine(URL).connect() as conn:
            col_type = conn.execute(
                sa.text(
                    "select data_type from information_schema.columns "
                    "where table_name='barangays' and column_name='workflow_config'"
                )
            ).scalar()
        check("workflow_config is a json column", col_type in ("json", "jsonb"), str(col_type))
    finally:
        db.close()

    print(f"\n{PASSED} checks passed, {len(FAILED)} failed")
    for label in FAILED:
        print(f"  - {label}")
    return 0 if not FAILED else 1


if __name__ == "__main__":
    sys.exit(main())
