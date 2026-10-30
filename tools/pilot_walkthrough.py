"""Phase E — two complete pilot walkthroughs on fictional data.

Plan section 13 Phase E: "test two materially different barangay configurations
with fictional data". This script drives the real FastAPI app end to end against
a throwaway SQLite database seeded exactly as the repo ships it, and prints one
line per observed step so the validation report can quote results instead of
memory.

Barangay 1 — **Poblacion 9**: `verification mode: all`, proof of residency,
renamed statuses, cancellation on. Journey: register with consent → hit the
verification gate → submit evidence → admin reviews and approves → submit a
request with form fields and a required attachment → staff lifecycle to
Completed → resident sees labels, timeline, notifications → cancel a second
request → rejection with mandatory remarks → resubmission.

Barangay 2 — **La Union**: `verification mode: none`, a completely different
catalog and form, cancellation off, remarks required on `Processing`. The same
resident journey with no verification gate, proving the two tenants differ by
data alone.

It then runs the plan section 15 cross-cutting checks (tenant isolation,
permission absence, schema validation, snapshot immutability across a publish,
workflow rules, privacy of evidence paths / ID numbers / tokens) and writes the
transcript next to the report.

Fictional data only. Everything is created under a temporary directory and
discarded; no real identity document, person, or token is involved.

Usage (from the repository root)::

    python tools/pilot_walkthrough.py
    python tools/pilot_walkthrough.py --transcript docs/pilot-walkthrough-transcript.txt
"""

from __future__ import annotations

import argparse
import io
import logging
import sys
import tempfile
from pathlib import Path

BACKEND = Path(__file__).resolve().parents[1] / "backend"
if str(BACKEND) not in sys.path:
    sys.path.insert(0, str(BACKEND))

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 32
PDF = b"%PDF-1.4\n" + b"\x00" * 32

#: Fictional values. The ID number is deliberately not a valid format.
ID_NUMBER = "0000-0000-1234"
ID_DIGITS = "000000001234"
PASSWORD = "PilotWalkthrough1!"


class Run:
    """A transcript that also counts assertions, so the exit code means something."""

    def __init__(self) -> None:
        self.lines: list[str] = []
        self.checks = 0
        self.failed: list[str] = []
        self.tokens: list[str] = []
        self.error_messages: list[str] = []

    def line(self, text: str = "") -> None:
        print(text)
        self.lines.append(text)

    def section(self, title: str) -> None:
        self.line("")
        self.line(title)

    def ok(self, label: str, condition, observed: str = "") -> None:
        self.checks += 1
        mark = "ok  " if condition else "FAIL"
        if not condition:
            self.failed.append(label)
        suffix = f" — {observed}" if observed else ""
        self.line(f"  {mark} {label}{suffix}")

    def save(self, path: Path) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("\n".join(self.lines) + "\n", encoding="utf-8")


def build(tmp: Path):
    """Scratch DB + seeded data + a TestClient wired to one session."""
    from sqlalchemy import create_engine
    from sqlalchemy.orm import sessionmaker
    from fastapi.testclient import TestClient

    from app import create_app
    from config import Config
    from database import Base, get_db
    from seed import seed_all

    engine = create_engine(
        f"sqlite:///{tmp / 'pilot.db'}",
        connect_args={"check_same_thread": False},
        pool_pre_ping=True,
    )
    Base.metadata.create_all(bind=engine)
    Session = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)
    session = Session()
    seeded = seed_all(session)

    # Nothing may land in the repository tree during a walkthrough.
    Config.UPLOAD_DIR = str(tmp / "uploads")
    Config.VERIFICATION_UPLOAD_DIR = str(tmp / "private")
    Config.VERIFICATION_HMAC_SECRET = ""  # the pilot default: last four only

    app = create_app()

    def _override():
        yield session

    app.dependency_overrides[get_db] = _override
    return TestClient(app), session, engine, seeded


def login(client, run: Run, email: str, password: str) -> dict:
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    body = res.json()
    run.line(f"  POST /api/auth/login {email} -> {res.status_code}")
    assert res.status_code == 200, body
    run.tokens.append(body["data"]["token"])
    return {"Authorization": f"Bearer {body['data']['token']}"}


def show(run: Run, method: str, path: str, res, note: str = "") -> dict:
    body = res.json() if res.headers.get("content-type", "").startswith("application/json") else {}
    detail = note
    if not detail and isinstance(body, dict) and body.get("message"):
        detail = str(body["message"])
    if res.status_code >= 400 and isinstance(body, dict):
        run.error_messages.append(f"{body.get('message') or ''} {body.get('code') or ''} {body.get('errors') or ''}")
    run.line(f"    {method} {path} -> {res.status_code}" + (f"  ({detail})" if detail else ""))
    return body


def register(client, run: Run, **payload) -> dict:
    res = client.post("/api/auth/register", json=payload)
    body = show(run, "POST", "/api/auth/register", res)
    assert res.status_code == 201, body
    run.tokens.append(body["data"]["token"])
    return {"Authorization": f"Bearer {body['data']['token']}"}


def download(client, run: Run, path: str, auth: dict):
    res = client.get(path, headers=auth)
    run.line(f"    GET {path} -> {res.status_code} ({len(res.content)} bytes)")
    return res


# --------------------------------------------------------------------------
# Poblacion 9 — mode: all
# --------------------------------------------------------------------------
def walk_poblacion9(client, db, run: Run) -> dict:
    from models import (
        AuditLog,
        Barangay,
        DocumentRequest,
        DocumentType,
        IdentityVerification,
        Notification,
        User,
    )

    run.section("[1] Poblacion 9 — verification mode: all, renamed statuses, cancellation on")

    p9 = db.query(Barangay).filter_by(name="Poblacion 9").one()
    res = client.get("/api/barangays")
    public = res.json()["data"]["barangays"] if "barangays" in res.json()["data"] else res.json()["data"]
    row = next(b for b in public if b["name"] == "Poblacion 9")
    run.line(f"    GET /api/barangays -> {res.status_code} ({len(public)} barangays)")
    run.ok("barangay picker lists Poblacion 9 as open for registration", row["accepting_registrations"] is True)
    run.ok(
        "the public directory leaks no verification policy or workflow config",
        "verification_policy" not in row and "workflow_config" not in row,
        ", ".join(sorted(row.keys())),
    )

    # 1. Register with the barangay picker and the consent checkbox.
    consent = "privacy-2026-01"
    run.line("  step: resident registers (barangay picker + consent)")
    p9_auth = register(
        client,
        run,
        email="p9.pilot.resident@example.com",
        password=PASSWORD,
        full_name="Nena Fictional",
        address="24 Fictional St., Poblacion 9",
        contact_number="0917 000 0000",
        purok="Purok 2",
        birthdate="1990-01-01",
        barangay_id=p9.id,
        consent_version=consent,
    )
    res = client.get("/api/auth/me", headers=p9_auth)
    me = show(run, "GET", "/api/auth/me", res)
    run.ok("registration records the consent version", db.query(User).filter_by(
        email="p9.pilot.resident@example.com").one().consent_version == consent, consent)
    run.ok(
        "a resident under mode all starts at not_submitted",
        me["data"]["verification_status"] == "not_submitted",
        me["data"]["verification_status"],
    )

    # 2. The gate.
    doc = db.query(DocumentType).filter_by(barangay_id=p9.id, name="Barangay Clearance").one()
    run.line("  step: unverified resident tries to submit")
    res = client.post(
        "/api/requests",
        headers=p9_auth,
        json={"document_type_id": doc.id, "purpose": "Employment"},
    )
    gated = show(run, "POST", "/api/requests", res)
    run.ok(
        "the verification gate refuses the request",
        res.status_code == 403 and gated.get("code") == "verification_required",
        gated.get("message", ""),
    )

    res = client.get("/api/verification/me", headers=p9_auth)
    status = show(run, "GET", "/api/verification/me", res)["data"]
    run.ok("the resident is told what to upload", status["next_action"] == "submit"
           and [s["key"] for s in status["slots"]] == ["id_front", "proof_of_residency"],
           ", ".join(s["key"] for s in status["slots"]))
    run.ok(
        "the status payload exposes no stored paths",
        not any("path" in str(k) for k in status) and "filled" in status,
    )

    # 3. Submit identity evidence (fictional bytes only).
    run.line("  step: resident submits identity evidence")
    res = client.post(
        "/api/verification/submissions",
        headers=p9_auth,
        data={"id_type": "PhilID", "id_number": ID_NUMBER},
        files={
            "id_front": ("id-front.png", PNG, "image/png"),
            "proof_of_residency": ("residency.pdf", PDF, "application/pdf"),
        },
    )
    submitted = show(run, "POST", "/api/verification/submissions", res)
    run.ok("evidence submission moves the resident to pending_review",
           submitted["data"]["status"] == "pending_review", submitted["data"]["status"])
    record = db.query(IdentityVerification).order_by(IdentityVerification.id.desc()).first()
    run.ok(
        "only the keyed hash and the last four digits are stored",
        record.id_number_hmac is None and record.id_number_last4 == "1234",
        f"hmac={record.id_number_hmac} last4={record.id_number_last4}",
    )
    stored = [record.id_front_path, record.proof_of_residency_path]
    run.ok(
        "evidence is stored under the private tree",
        all(p and p.startswith(f"{p9.id}/") for p in stored),
        str(stored),
    )
    run.ok("the stored file is not named after the uploaded filename",
           all("id-front" not in p for p in stored))

    # 4. Staff without verifications.review cannot see the queue.
    run.line("  step: staff and admin review")
    staff_auth = login(client, run, "alex.rivera@example.com", "Staff123!")
    res = client.get("/api/staff/verifications", headers=staff_auth)
    show(run, "GET", "/api/staff/verifications", res)
    run.ok("staff without verifications.review get 403", res.status_code == 403)
    admin_auth = login(client, run, "p9.admin@example.com", "Admin123!")

    res = client.get("/api/staff/verifications", headers=admin_auth)
    queue = show(run, "GET", "/api/staff/verifications", res)["data"]["verifications"]
    run.ok("the admin queue contains the submission", len(queue) == 1, f"{len(queue)} row(s)")
    verification_id = queue[0]["id"]
    res = client.get(f"/api/staff/verifications/{verification_id}", headers=admin_auth)
    detail = show(run, "GET", f"/api/staff/verifications/{verification_id}", res)["data"]
    run.ok("the detail shows which slots are filled",
           detail["filled"] == {"id_front": True, "id_back": False, "selfie": False,
                                "proof_of_residency": True}, str(detail["filled"]))

    evidence = download(
        client, run, f"/api/staff/verifications/{verification_id}/evidence/id_front", admin_auth
    )
    run.ok("evidence downloads through the audited endpoint",
           evidence.status_code == 200 and evidence.content.startswith(b"\x89PNG"),
           f"{evidence.headers.get('content-type')}")
    viewed = db.query(AuditLog).filter_by(action="verification.evidence_viewed").count()
    run.ok("the download wrote one audit row", viewed == 1, f"{viewed} row(s)")

    res = client.patch(
        f"/api/staff/verifications/{verification_id}",
        headers=admin_auth,
        json={"decision": "approve"},
    )
    decided = show(run, "PATCH", f"/api/staff/verifications/{verification_id}", res)
    run.ok("a human decision verifies the resident", decided["data"]["status"] == "verified",
           decided["data"]["status"])

    # 5. Submit a request with form fields and a required attachment.
    run.line("  step: verified resident submits a document request")
    form = {
        "purpose": "Employment",
        "complete_address": "24 Fictional St., Purok 2",
        "years_of_residency": 5,
        "birthdate": "1990-01-01",
        "information_is_true": True,
    }
    bad = client.post(
        "/api/requests",
        headers=p9_auth,
        json={"document_type_id": doc.id, "form_data": {"purpose": "Employment"}},
    )
    body = show(run, "POST", "/api/requests", bad)
    run.ok(
        "an incomplete form is refused with field errors",
        bad.status_code == 422 and "complete_address" in body.get("errors", {}),
        ", ".join(sorted(body.get("errors", {}))),
    )

    res = client.post(
        "/api/requests",
        headers=p9_auth,
        json={"document_type_id": doc.id, "form_data": form},
    )
    created = show(run, "POST", "/api/requests", res)["data"]
    request_id = created["id"]
    run.ok("the request is created and the reference number uses the POB9 prefix",
           res.status_code == 201 and created["reference_number"].startswith("POB9-"),
           created["reference_number"])
    run.ok("the required attachment is outstanding",
           created["requirements_complete"] is False)

    # The requirements gate must stop review until the slot is filled.
    res = client.patch(
        f"/api/requests/{request_id}/status",
        headers=staff_auth,
        json={"status": "Under Review"},
    )
    body = show(run, "PATCH", f"/api/requests/{request_id}/status", res)
    run.ok("review cannot start with a required slot empty",
           res.status_code == 422 and body.get("code") == "requirements_incomplete",
           body.get("code", ""))

    res = client.post(
        f"/api/requests/{request_id}/attachments",
        headers=p9_auth,
        data={"requirement_key": "valid_id"},
        files={"file": ("valid-id.png", PNG, "image/png")},
    )
    attached = show(run, "POST", f"/api/requests/{request_id}/attachments", res)
    run.ok("the attachment fills the snapshot slot",
           res.status_code == 201 and attached.get("data", {}).get("requirements_complete") is True,
           str(attached.get("data", {}).get("requirements_complete")))

    # 6. Lifecycle to Completed.
    run.line("  step: staff moves the request to Completed")
    for status, payload in (
        ("Under Review", {"status": "Under Review"}),
        ("Processing", {"status": "Processing"}),
        ("Ready for Pickup", {"status": "Ready for Pickup",
                              "pickup_instructions": "Window 2, 8am-5pm"}),
        ("Completed", {"status": "Completed"}),
    ):
        res = client.patch(
            f"/api/requests/{request_id}/status", headers=staff_auth, json=payload
        )
        body = show(run, "PATCH", f"/api/requests/{request_id}/status", res)
        reported = body.get("data", {}).get("status_label")
        run.ok(f"move to {status} succeeds", res.status_code == 200, f"label '{reported}'")
        if status == "Under Review":
            run.ok("Poblacion 9 shows its configured label", reported == "For Review", str(reported))
        if status == "Ready for Pickup":
            run.ok("the configured pickup label is used", reported == "Ready for Claim", str(reported))

    # 7. Resident sees labels, timeline, notifications.
    run.line("  step: resident reads status, timeline, and notifications")
    detail = show(run, "GET", f"/api/requests/{request_id}", client.get(
        f"/api/requests/{request_id}", headers=p9_auth))["data"]
    run.ok("the resident sees the completed status", detail["status"] == "Completed")
    run.ok("the terms snapshot is attached to the request",
           detail["terms"]["name"] == "Barangay Clearance")
    history = show(run, "GET", f"/api/requests/{request_id}/history", client.get(
        f"/api/requests/{request_id}/history", headers=p9_auth))["data"]
    run.ok("the timeline has one row per transition", len(history) == 5, f"{len(history)} rows")

    res = client.get("/api/notifications", headers=p9_auth)
    notes = show(run, "GET", "/api/notifications", res)["data"]["items"]
    run.ok("the resident received notifications", len(notes) >= 4, f"{len(notes)} notification(s)")
    run.ok("a notification uses the configured label",
           any("ready for claim" in n["title"].lower() for n in notes),
           ", ".join(sorted({n["title"] for n in notes})))

    # 8. Resident cancels a second request.
    run.line("  step: resident cancels a second request (cancellation is on)")
    second = show(run, "POST", "/api/requests", client.post(
        "/api/requests", headers=p9_auth,
        json={"document_type_id": doc.id, "form_data": form}))["data"]
    res = client.post(f"/api/requests/{second['id']}/cancel", headers=p9_auth, json={})
    cancelled = show(run, "POST", f"/api/requests/{second['id']}/cancel", res)["data"]
    run.ok("cancellation succeeds and returns the canonical status",
           cancelled["status"] == "Cancelled", cancelled["status"])

    # 9. Rejection with mandatory remarks, then resubmission.
    run.line("  step: mandatory remarks on correction and rejection, then resubmission")
    third = show(run, "POST", "/api/requests", client.post(
        "/api/requests", headers=p9_auth,
        json={"document_type_id": doc.id, "form_data": form}))["data"]
    client.post(
        f"/api/requests/{third['id']}/attachments",
        headers=p9_auth,
        data={"requirement_key": "valid_id"},
        files={"file": ("valid-id-2.png", PNG, "image/png")},
    )
    start = client.patch(f"/api/requests/{third['id']}/status", headers=staff_auth,
                         json={"status": "Under Review"})
    run.ok("the correction request starts review", start.status_code == 200)
    res = client.patch(f"/api/requests/{third['id']}/status", headers=staff_auth,
                       json={"status": "Needs Correction"})
    body = show(run, "PATCH", f"/api/requests/{third['id']}/status", res)
    run.ok("Needs Correction without remarks is refused",
           res.status_code == 422 and body.get("code") == "remarks_required",
           body.get("code", ""))
    res = client.patch(f"/api/requests/{third['id']}/status", headers=staff_auth,
                       json={"status": "Needs Correction",
                             "remarks": "Attach a clearer photo of the ID."})
    show(run, "PATCH", f"/api/requests/{third['id']}/status", res)
    res = client.post(f"/api/requests/{third['id']}/resubmit", headers=p9_auth, json={})
    body = show(run, "POST", f"/api/requests/{third['id']}/resubmit", res)
    run.ok("the resident can resubmit into review",
           res.status_code == 200 and body["data"]["status"] == "Under Review",
           body.get("data", {}).get("status", ""))

    res = client.patch(f"/api/requests/{third['id']}/status", headers=staff_auth,
                       json={"status": "Rejected"})
    body = show(run, "PATCH", f"/api/requests/{third['id']}/status", res)
    run.ok("Rejected without remarks is refused",
           res.status_code == 422 and body.get("code") == "remarks_required")
    res = client.patch(f"/api/requests/{third['id']}/status", headers=staff_auth,
                       json={"status": "Rejected",
                             "remarks": "The required document could not be verified."})
    body = show(run, "PATCH", f"/api/requests/{third['id']}/status", res)
    run.ok("rejection with remarks succeeds",
           res.status_code == 200 and body["data"]["status"] == "Rejected")

    # 10. Snapshot immutability across a publish.
    run.line("  step: publish a new catalog version; the old request must not change")
    before = client.get(f"/api/requests/{request_id}", headers=p9_auth).json()["data"]
    draft = client.get(f"/api/admin/document-types/{doc.id}/draft", headers=admin_auth)
    draft = show(run, "GET", f"/api/admin/document-types/{doc.id}/draft", draft)["data"]
    schema = dict(draft["published"]["schema"])
    schema["fields"] = list(schema["fields"]) + [
        {"key": "purok", "type": "text", "label": "Purok or sitio",
         "required": True, "max_length": 80}
    ]
    new_content = {
        "name": "Barangay Clearance",
        "description": "Revised clearance form for Poblacion 9.",
        "schema": schema,
    }
    res = client.put(f"/api/admin/document-types/{doc.id}/draft",
                     headers=admin_auth, json=new_content)
    show(run, "PUT", f"/api/admin/document-types/{doc.id}/draft", res)
    res = client.post(f"/api/admin/document-types/{doc.id}/publish", headers=admin_auth)
    published = show(run, "POST", f"/api/admin/document-types/{doc.id}/publish", res)
    run.ok("publishing a version succeeds", res.status_code == 200,
           published.get("message", ""))

    after = client.get(f"/api/requests/{request_id}", headers=p9_auth).json()["data"]
    run.ok("the completed request keeps its original form answers",
           after["form_data"] == before["form_data"])
    run.ok("the completed request keeps its original terms snapshot",
           after["terms"] == before["terms"])
    run.ok("the completed request keeps the name the resident saw",
           after["document_type"] == "Barangay Clearance")
    run.ok("the old snapshot does not gain the newly published field",
           not any(f["key"] == "purok" for f in after["terms"]["schema"]["fields"]))

    res = client.post("/api/requests", headers=p9_auth,
                      json={"document_type_id": doc.id, "form_data": form})
    body = show(run, "POST", "/api/requests", res)
    run.ok("a new submission must answer the newly published field",
           res.status_code == 422 and "purok" in body.get("errors", {}),
           ", ".join(sorted(body.get("errors", {}))))

    return {
        "auth": p9_auth,
        "staff": staff_auth,
        "admin": admin_auth,
        "doc_id": doc.id,
        "request_id": request_id,
        "verification_id": verification_id,
        "barangay_id": p9.id,
        "evidence_paths": [p for p in stored if p],
        "notifications": [f"{n['title']} {n['body']}" for n in
                          (client.get("/api/notifications", headers=p9_auth).json()["data"]["items"])],
    }


# --------------------------------------------------------------------------
# La Union — mode: none, different catalog, cancellation off
# --------------------------------------------------------------------------
def walk_la_union(client, db, run: Run) -> dict:
    from models import Barangay, DocumentType, Role, User
    from services.auth import hash_password

    run.section("[2] La Union — verification mode: none, different requirements, cancellation off")

    lu = db.query(Barangay).filter_by(name="La Union").one()

    # A dedicated fictional admin so the cross-tenant checks can be run from
    # both sides. Seeded La Union has staff and a resident, not an admin.
    if db.query(User).filter_by(email="launion.pilot.admin@example.com").first() is None:
        role = db.query(Role).filter_by(name="admin").one()
        db.add(User(
            email="launion.pilot.admin@example.com",
            password_hash=hash_password("Admin123!"),
            role_id=role.id,
            barangay_id=lu.id,
        ))
        db.commit()

    run.line("  step: resident registers; no identity check applies")
    lu_auth = register(
        client,
        run,
        email="lu.pilot.resident@example.com",
        password=PASSWORD,
        full_name="Berto Fictional",
        address="9 Rizal St., La Union",
        contact_number="0918 000 0000",
        barangay_id=lu.id,
        consent_version="privacy-2026-01",
    )
    me = client.get("/api/auth/me", headers=lu_auth).json()["data"]
    run.ok("a La Union resident starts at not_required",
           me["verification_status"] == "not_required", me["verification_status"])

    status = client.get("/api/verification/me", headers=lu_auth).json()["data"]
    run.ok("the status page asks for no evidence",
           status["required"] is False and status["slots"] == [],
           f"slots={status['slots']}")

    # 1. The two catalogs are materially different with zero code changes.
    lu_catalog = client.get("/api/document-types", headers=lu_auth).json()["data"]
    lu_catalog = lu_catalog["document_types"] if isinstance(lu_catalog, dict) else lu_catalog
    p9_doc = db.query(DocumentType).filter_by(barangay_id=db.query(Barangay).filter_by(
        name="Poblacion 9").one().id, name="Barangay Clearance").one()
    lu_doc = db.query(DocumentType).filter_by(barangay_id=lu.id, name="Barangay Clearance").one()
    lu_detail = client.get(f"/api/document-types/{lu_doc.id}", headers=lu_auth).json()["data"]
    p9_detail_row = next(d for d in lu_catalog if d["id"] == lu_doc.id)
    run.line(f"    GET /api/document-types -> 200 ({len(lu_catalog)} published services)")
    run.ok("La Union publishes the same three service names as Poblacion 9",
           len(lu_catalog) == 3 and {d["name"] for d in lu_catalog} == {
               "Barangay Clearance", "Certificate of Residency", "Certificate of Indigency"})
    lu_fields = [f["key"] for f in lu_detail["schema"]["fields"]]
    lu_slots = [a["key"] for a in lu_detail["schema"]["attachments"]]
    run.ok("the La Union form is different",
           lu_fields != ["purpose", "complete_address", "years_of_residency", "birthdate",
                         "information_is_true"],
           ", ".join(lu_fields))
    run.ok("the La Union attachment slots are different",
           lu_slots == ["barangay_id_photo", "cedula_copy"], ", ".join(lu_slots))
    run.ok("the published catalog exposes rendered terms, not the draft",
           p9_detail_row["fee_note"] == "PHP 75.00 (demo; confirm with the barangay)",
           p9_detail_row["fee_note"])

    # 2. No verification gate: submit immediately.
    run.line("  step: resident submits without any identity check")
    form = {
        "purpose": "Local employment",
        "contact_number": "0918 000 0000",
        "years_in_barangay": 3,
        "release_mode": "Pick up at barangay hall",
    }
    res = client.post("/api/requests", headers=lu_auth,
                      json={"document_type_id": lu_doc.id, "form_data": form})
    created = show(run, "POST", "/api/requests", res)["data"]
    request_id = created["id"]
    run.ok("the request is accepted with no verification step", res.status_code == 201)
    run.ok("the reference number uses the LAU prefix",
           created["reference_number"].startswith("LAU-"), created["reference_number"])
    run.ok("the required attachments are outstanding",
           created["requirements_complete"] is False)

    # 3. Schema validation is per-tenant and server-side.
    run.line("  step: the server rejects invalid La Union form values")
    for label, patch, field in (
        ("a value outside the select options", {"release_mode": "Courier"}, "release_mode"),
        ("a missing required field", {"contact_number": ""}, "contact_number"),
        ("an unknown field", {"not_a_field": "x"}, "not_a_field"),
    ):
        bad = dict(form)
        bad.update(patch)
        res = client.post("/api/requests", headers=lu_auth,
                          json={"document_type_id": lu_doc.id, "form_data": bad})
        body = show(run, "POST", "/api/requests", res)
        run.ok(f"{label} is refused",
               res.status_code == 422 and field in body.get("errors", {}),
               ", ".join(sorted(body.get("errors", {}))))

    # 4. Attachment rules come from the request's snapshot.
    run.line("  step: each slot enforces its own accepted file types")
    res = client.post(
        f"/api/requests/{request_id}/attachments",
        headers=lu_auth,
        data={"requirement_key": "barangay_id_photo"},
        files={"file": ("barangay-id.pdf", PDF, "application/pdf")},
    )
    body = show(run, "POST", f"/api/requests/{request_id}/attachments", res)
    run.ok("a PDF is refused where only JPG/PNG are accepted",
           res.status_code == 422 and "requirement_key" in body.get("errors", {}))
    res = client.post(
        f"/api/requests/{request_id}/attachments",
        headers=lu_auth,
        data={"requirement_key": "barangay_id_photo"},
        files={"file": ("barangay-id.png", PNG, "image/png")},
    )
    show(run, "POST", f"/api/requests/{request_id}/attachments", res)
    res = client.post(
        f"/api/requests/{request_id}/attachments",
        headers=lu_auth,
        data={"requirement_key": "cedula_copy"},
        files={"file": ("cedula.pdf", PDF, "application/pdf")},
    )
    body = show(run, "POST", f"/api/requests/{request_id}/attachments", res)
    run.ok("both required slots are now filled",
           body["data"]["requirements_complete"] is True)

    # 5. Workflow: canonical labels, remarks required on Processing.
    run.line("  step: staff moves the request; La Union requires remarks on Processing")
    lu_staff = login(client, run, "launion.staff@example.com", "Staff123!")
    res = client.patch(f"/api/requests/{request_id}/status", headers=lu_staff,
                       json={"status": "Under Review"})
    body = show(run, "PATCH", f"/api/requests/{request_id}/status", res)
    run.ok("La Union keeps the canonical label",
           body["data"]["status_label"] == "Under Review", body["data"]["status_label"])

    res = client.patch(f"/api/requests/{request_id}/status", headers=lu_staff,
                       json={"status": "Processing"})
    body = show(run, "PATCH", f"/api/requests/{request_id}/status", res)
    run.ok("Processing without remarks is refused",
           res.status_code == 422 and body.get("code") == "remarks_required",
           body.get("code", ""))
    res = client.patch(f"/api/requests/{request_id}/status", headers=lu_staff,
                       json={"status": "Processing", "remarks": "Preparing the certificate."})
    show(run, "PATCH", f"/api/requests/{request_id}/status", res)
    run.ok("Processing with remarks succeeds", res.status_code == 200)

    res = client.patch(f"/api/requests/{request_id}/status", headers=lu_staff,
                       json={"status": "Ready for Pickup",
                             "pickup_instructions": "Barangay hall window 2"})
    show(run, "PATCH", f"/api/requests/{request_id}/status", res)
    res = client.patch(f"/api/requests/{request_id}/status", headers=lu_staff,
                       json={"status": "Completed"})
    body = show(run, "PATCH", f"/api/requests/{request_id}/status", res)
    run.ok("the request reaches Completed", body["data"]["status"] == "Completed")

    # 6. Cancellation is off in this barangay.
    run.line("  step: cancellation is disabled by La Union's configuration")
    second = client.post("/api/requests", headers=lu_auth,
                         json={"document_type_id": lu_doc.id, "form_data": form}).json()["data"]
    res = client.post(f"/api/requests/{second['id']}/cancel", headers=lu_auth, json={})
    body = show(run, "POST", f"/api/requests/{second['id']}/cancel", res)
    run.ok("the resident cannot cancel",
           res.status_code == 422 and body.get("code") == "invalid_transition",
           body.get("code", ""))

    # 7. Rejection path with mandatory remarks.
    third = client.post("/api/requests", headers=lu_auth,
                        json={"document_type_id": lu_doc.id, "form_data": form}).json()["data"]
    for key, name, payload, mime in (
        ("barangay_id_photo", "barangay-id-2.png", PNG, "image/png"),
        ("cedula_copy", "cedula-2.pdf", PDF, "application/pdf"),
    ):
        client.post(
            f"/api/requests/{third['id']}/attachments",
            headers=lu_auth,
            data={"requirement_key": key},
            files={"file": (name, payload, mime)},
        )
    start = client.patch(f"/api/requests/{third['id']}/status", headers=lu_staff,
                         json={"status": "Under Review"})
    run.ok("the rejection candidate starts review", start.status_code == 200, start.json().get("message", ""))
    res = client.patch(f"/api/requests/{third['id']}/status", headers=lu_staff,
                       json={"status": "Rejected"})
    body = show(run, "PATCH", f"/api/requests/{third['id']}/status", res)
    run.ok("rejection without remarks is refused", res.status_code == 422,
           body.get("code", ""))
    res = client.patch(f"/api/requests/{third['id']}/status", headers=lu_staff,
                       json={"status": "Rejected", "remarks": "Cedula copy was unreadable."})
    body = show(run, "PATCH", f"/api/requests/{third['id']}/status", res)
    run.ok("rejection with remarks succeeds", body["data"]["status"] == "Rejected")

    # 8. La Union never collects identity evidence.
    res = client.post(
        "/api/verification/submissions",
        headers=lu_auth,
        data={"id_type": "PhilID"},
        files={"id_front": ("id.png", PNG, "image/png")},
    )
    body = show(run, "POST", "/api/verification/submissions", res)
    run.ok("the barangay refuses an evidence upload it has no policy for",
           res.status_code == 422 and "policy" in body.get("errors", {}),
           body.get("message", ""))

    lu_admin = login(client, run, "launion.pilot.admin@example.com", "Admin123!")
    return {
        "auth": lu_auth,
        "staff": lu_staff,
        "admin": lu_admin,
        "doc_id": lu_doc.id,
        "request_id": request_id,
        "barangay_id": lu.id,
        "p9_doc_id": p9_doc.id,
        "notifications": [f"{n['title']} {n['body']}" for n in
                          (client.get("/api/notifications", headers=lu_auth).json()["data"]["items"])],
    }


# --------------------------------------------------------------------------
# plan section 15 matrix: isolation, permissions, privacy
# --------------------------------------------------------------------------
def cross_checks(client, db, run: Run, p9: dict, lu: dict, log_text: str, scratch: Path) -> None:
    run.section("[3] Plan §15 matrix — tenant isolation, permissions, audit, privacy")

    run.line("  tenant isolation")
    res = client.get(f"/api/requests/{p9['request_id']}", headers=lu["staff"])
    run.ok("La Union staff reading a Poblacion 9 request get 404", res.status_code == 404)
    res = client.get(f"/api/requests/{lu['request_id']}", headers=p9["staff"])
    run.ok("Poblacion 9 staff reading a La Union request get 404", res.status_code == 404)
    res = client.get(f"/api/staff/verifications/{p9['verification_id']}", headers=lu["admin"])
    run.ok("La Union admin reading Poblacion 9 evidence get 404", res.status_code == 404)
    res = client.get("/api/staff/verifications", headers=lu["admin"])
    rows = res.json()["data"]["verifications"]
    run.ok("La Union's verification queue stays empty", res.status_code == 200 and rows == [],
           f"{len(rows)} row(s)")
    res = client.get(f"/api/requests/{p9['request_id']}/attachments", headers=lu["staff"])
    run.ok("La Union staff cannot list Poblacion 9 attachments", res.status_code == 404)
    res = client.post(
        "/api/requests",
        headers=p9["auth"],
        json={"document_type_id": lu["doc_id"], "purpose": "Employment"},
    )
    run.ok("a resident cannot order another barangay's document type", res.status_code == 404)

    run.line("  permissions")
    super_auth = login(client, run, "admin@example.com", "Admin123!")
    res = client.get("/api/admin/barangay", headers=super_auth)
    run.ok("a platform account cannot borrow a barangay route", res.status_code == 403)
    res = client.get("/api/staff/verifications", headers=super_auth)
    run.ok("a platform account cannot read a verification queue", res.status_code == 403)
    staff_auth = p9["staff"]
    res = client.get(f"/api/staff/verifications/{p9['verification_id']}/evidence/id_front",
                     headers=staff_auth)
    run.ok("staff without verifications.review cannot download evidence",
           res.status_code == 403)

    run.line("  audit trail")
    res = client.get("/api/admin/audit-logs?per_page=100", headers=p9["admin"])
    items = res.json()["data"]["items"]
    decided = [i for i in items if i["action"] == "verification.decided"]
    run.ok("the verification decision is audited with its actor",
           len(decided) == 1 and decided[0]["actor_email"] == "p9.admin@example.com",
           decided[0]["actor_email"] if decided else "no row")
    completed = [i for i in items if i["action"] == "request.completed"]
    run.ok("the completion is audited with its actor",
           len(completed) == 1 and completed[0]["actor_email"] == "alex.rivera@example.com",
           completed[0]["actor_email"] if completed else "no row")
    lu_items = client.get("/api/admin/audit-logs?per_page=100",
                          headers=lu["admin"]).json()["data"]["items"]
    run.ok("each barangay's audit log contains only its own rows",
           all(i["details"] is None or "Poblacion" not in str(i["details"]) for i in lu_items),
           f"{len(lu_items)} La Union row(s)")

    run.line("  privacy: no evidence paths, ID numbers, or tokens in logs/notifications/errors")
    blob = "\n".join(
        p9["notifications"] + lu["notifications"]
        + [f"{i.get('action')} {i.get('details') or ''}" for i in items]
        + [f"{i.get('action')} {i.get('details') or ''}" for i in lu_items]
        + run.error_messages
        + [log_text]
    )
    forbidden = {
        "the full ID number": ID_DIGITS,
        "a formatted ID number": ID_NUMBER,
        "an evidence storage path": "uploads/private",
        "an absolute scratch path": str(scratch),
        "a JWT": "eyJ",
        "a password field": "password",
    }
    for label, needle in forbidden.items():
        run.ok(f"no {label} appears", needle not in blob)
    leaked_token = next((t for t in run.tokens if t in blob), None)
    run.ok("no issued access token appears", leaked_token is None)

    # The last-four digits are minimized data: reviewers may see them, a
    # resident-facing payload must not.
    resident_payloads = "\n".join(
        [str(client.get("/api/verification/me", headers=p9["auth"]).json()),
         str(client.get("/api/verification/me", headers=lu["auth"]).json())]
    )
    run.ok("the resident's own status carries no ID digits",
           "1234" not in resident_payloads and "id_number" not in resident_payloads)


# --------------------------------------------------------------------------
# entry point
# --------------------------------------------------------------------------
def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Phase E pilot walkthroughs")
    parser.add_argument(
        "--transcript",
        default=str(Path(__file__).resolve().parents[1] / "docs" / "pilot-walkthrough-transcript.txt"),
        help="where to write the observed transcript",
    )
    args = parser.parse_args(argv)

    stream = io.StringIO()
    handler = logging.StreamHandler(stream)
    handler.setLevel(logging.DEBUG)
    root = logging.getLogger()
    previous_level = root.level
    root.addHandler(handler)
    root.setLevel(logging.DEBUG)

    run = Run()
    db = None
    try:
        with tempfile.TemporaryDirectory(prefix="bf-pilot-walkthrough-", ignore_cleanup_errors=True) as tmp:
            client, db, engine, seeded = build(Path(tmp))
            run.line("BarangayFlow Phase E — pilot walkthroughs (fictional data only)")
            run.line(f"seed: {seeded}")
            p9 = walk_poblacion9(client, db, run)
            lu = walk_la_union(client, db, run)
            cross_checks(client, db, run, p9, lu, stream.getvalue(), Path(tmp))
    finally:
        root.removeHandler(handler)
        root.setLevel(previous_level)
        if db is not None:
            db.close()
        if "engine" in locals():
            engine.dispose()

    run.section("Summary")
    run.line(f"  checks: {run.checks}, failed: {len(run.failed)}")
    for label in run.failed:
        run.line(f"  - {label}")
    run.save(Path(args.transcript))
    print(f"\ntranscript: {args.transcript}")
    return 0 if not run.failed else 1


if __name__ == "__main__":
    sys.exit(main())
