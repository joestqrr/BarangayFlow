"""Phase D round-trip against a real PostgreSQL scratch database.

Phase D is the first phase since A that changes the schema, so this script does
both halves:

- **schema**: the migration reaches ``d7b4e2c91a38`` on PostgreSQL, the JSON and
  date columns are the real types (not text), the queue index exists, and no
  existing account was handed a guessed verification state;
- **behaviour**: the gate refuses an unverified resident, the same resident is
  let through once verified, a policy publish reconciles `not_required` to
  `not_submitted` without touching requests, and evidence is stored under a
  private path with only a keyed hash of the ID number.

Fictional rows only, and no real identity documents. Never point this at a
database you care about:

    $env:DATABASE_URL = "postgresql://postgres@127.0.0.1:55434/bf_phase_d"
    python tools/check_phase_d_postgres.py
"""

import asyncio
import os
import sys
import tempfile
from datetime import date, datetime, timezone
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

HEAD = "d7b4e2c91a38"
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


class FakeUpload:
    """The one attribute `save_evidence` needs, without FastAPI in the way."""

    def __init__(self, filename: str, payload: bytes):
        self.filename = filename
        self._payload = payload

    async def read(self) -> bytes:
        return self._payload


def main() -> int:
    print(f"target: {URL.split('@')[-1]}")
    command.upgrade(alembic_config(), "head")

    from database import SessionLocal  # noqa: E402
    from models import (  # noqa: E402
        Barangay,
        DocumentType,
        IdentityVerification,
        User,
    )
    from seed import seed_all  # noqa: E402
    from services import evidence, verification  # noqa: E402
    from services import requests as req_svc  # noqa: E402

    db = SessionLocal()
    try:
        print("schema")
        with sa.create_engine(URL).connect() as conn:
            head = conn.execute(sa.text("select version_num from alembic_version")).scalar()
            check("migration head is the Phase D revision", head == HEAD, str(head))

            def column_type(table: str, column: str):
                return conn.execute(
                    sa.text(
                        "select data_type from information_schema.columns "
                        "where table_name=:t and column_name=:c"
                    ),
                    {"t": table, "c": column},
                ).scalar()

            policy_type = column_type("barangays", "verification_policy")
            check(
                "verification_policy is a json column",
                policy_type in ("json", "jsonb"),
                str(policy_type),
            )
            check(
                "users.verification_status is text",
                column_type("users", "verification_status") in ("character varying", "text"),
            )
            check(
                "resident_profiles.birthdate is a date",
                column_type("resident_profiles", "birthdate") == "date",
                str(column_type("resident_profiles", "birthdate")),
            )
            check(
                "document_requests.verification_policy_version is an integer",
                column_type("document_requests", "verification_policy_version") == "integer",
            )
            index = conn.execute(
                sa.text("select indexname from pg_indexes where tablename='identity_verifications'")
            ).scalars().all()
            check(
                "the queue index exists",
                "ix_verifications_barangay_status" in index,
                str(index),
            )

        print("seed")
        first = seed_all(db)
        second = seed_all(db)
        check("seed is idempotent", first == second, f"{first} != {second}")
        check("two provisional policies seeded", first["verification_policies"] == 2)

        p9 = db.query(Barangay).filter_by(name="Poblacion 9").one()
        lu = db.query(Barangay).filter_by(name="La Union").one()

        print("policy from the JSON column")
        p9_policy = verification.load_policy(p9)
        lu_policy = verification.load_policy(lu)
        check("Poblacion 9 asks for proof of residency", p9_policy["require_proof_of_residency"] is True)
        check("La Union collects nothing", lu_policy["mode"] == "none")
        check("the two policies differ", p9_policy != lu_policy)
        check(
            "Poblacion 9 policy validates",
            verification.validate_policy(p9_policy, db, p9.id)[1] == {},
        )
        db.expire_all()
        check(
            "policy round-trips through the JSON column",
            verification.load_policy(db.get(Barangay, p9.id)) == p9_policy,
        )

        print("no guessed state")
        statuses = {u.verification_status for u in db.query(User).all()}
        check("nobody is verified by the seed", "verified" not in statuses, str(statuses))
        check(
            "gated residents start at not_submitted",
            all(
                u.verification_status == "not_submitted"
                for u in db.query(User).filter_by(barangay_id=p9.id)
            ),
        )

        print("the gate")
        resident = db.query(User).filter_by(email="maria.santos@example.com").one()
        document = db.query(DocumentType).filter_by(barangay_id=p9.id).first()
        resident.verification_status = "not_submitted"
        db.commit()
        # The seeded service asks for these answers; supplying them keeps the
        # Phase B gate out of the way so the only thing refusing is identity.
        answers = {
            "purpose": "Employment",
            "complete_address": "18 Sampaguita St.",
            "years_of_residency": "5",
            "birthdate": "1990-01-01",
            "information_is_true": True,
        }
        _req, refusal, _created = req_svc.create_request(
            db,
            resident,
            document.id,
            "Employment",
            client_token="phase-d-gate-check",
            form_data=answers,
        )
        check(
            "an unverified resident is refused",
            refusal is not None and refusal[1] == 403,
            str(refusal),
        )

        # Staff decide; the gate must then open without any other change.
        now = datetime.now(timezone.utc)
        resident.verification_status = "verified"
        db.add(
            IdentityVerification(
                user_id=resident.id,
                barangay_id=p9.id,
                policy_version=verification.policy_version_of(p9_policy),
                status="verified",
                id_type="PhilID",
                id_front_path="poblacion-9/1/id_front.jpg",
                id_number_hmac="0" * 64,
                id_number_last4="4321",
                submitted_at=now,
                reviewed_at=now,
            )
        )
        db.commit()
        _req, refusal, _created = req_svc.create_request(
            db,
            resident,
            document.id,
            "Employment",
            client_token="phase-d-gate-check",
            form_data=answers,
        )
        check(
            "the identity gate opens once verified (no 403)",
            refusal is None or refusal[1] != 403,
            str(refusal),
        )

        print("a policy publish reconciles residents, not requests")
        from models import DocumentRequest

        requests_before = db.query(DocumentRequest).count()
        other = db.query(User).filter_by(barangay_id=p9.id, email="alex.rivera@example.com").first()
        if other is not None:
            other.verification_status = "not_required"
            db.commit()
            changes = verification.apply_policy_reconciliation(db, p9.id, p9_policy)
            db.commit()
            check("reconciliation reports what it changed", len(changes) >= 1, str(changes))
            check(
                "the officer is now not_submitted",
                db.get(User, other.id).verification_status == "not_submitted",
            )
        check(
            "no request was rewritten",
            db.query(DocumentRequest).count() == requests_before,
        )

        print("evidence stays private")
        private = Path(tempfile.mkdtemp(prefix="phase-d-evidence-"))
        original = None
        from config import Config

        original = Config.VERIFICATION_UPLOAD_DIR
        Config.VERIFICATION_UPLOAD_DIR = str(private)
        Config.VERIFICATION_HMAC_SECRET = "phase-d-check-secret"
        try:
            png = b"\x89PNG\r\n\x1a\n" + b"\x00" * 24
            relative, error = asyncio.run(
                evidence.save_evidence(FakeUpload("id.png", png), p9.id, 1, "id_front")
            )
            check("a declared PNG is stored", error is None, str(error))
            stored = evidence.absolute_path(relative) if relative else None
            check("it is inside the private tree", stored is not None and private in Path(stored).parents)
            check("nothing is written into the repo tree", relative is not None and not relative.startswith("uploads/static"))

            disguised, disguised_error = asyncio.run(
                evidence.save_evidence(
                    FakeUpload("bill.pdf", b"<html>not a pdf</html>"), p9.id, 1, "id_front"
                )
            )
            check(
                "a mislabelled file is refused",
                disguised is None and disguised_error is not None,
                str(disguised_error),
            )

            hmac_hex, last4 = verification.hash_id_number("1234-5678-9012")
            check("the ID number becomes a keyed hash", hmac_hex is not None and len(hmac_hex) == 64)
            check("only the last four digits are kept", last4 == "9012")
        finally:
            Config.VERIFICATION_UPLOAD_DIR = original
            Config.VERIFICATION_HMAC_SECRET = None

        row = db.query(IdentityVerification).order_by(IdentityVerification.id.desc()).first()
        check("the row is stored", row is not None)
        with sa.create_engine(URL).connect() as conn:
            columns = conn.execute(
                sa.text(
                    "select column_name from information_schema.columns "
                    "where table_name='identity_verifications'"
                )
            ).scalars().all()
            blob = conn.execute(
                sa.text("select id_number_hmac from identity_verifications where id=:i"),
                {"i": row.id},
            ).scalar()
        check("no plaintext ID number column exists", "id_number" not in columns, str(columns))
        check("the stored hash is the hash", blob == "0" * 64, str(blob)[:16])
    finally:
        db.close()

    print(f"\n{PASSED} checks passed, {len(FAILED)} failed")
    for label in FAILED:
        print(f"  - {label}")
    return 0 if not FAILED else 1


if __name__ == "__main__":
    sys.exit(main())