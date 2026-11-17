"""Anti-spam rules for resident document requests.

One open request per document type, three open at once, five submissions in a
rolling day. The backend is the authority: the Flutter form mirrors the
messages, but these rules hold for the offline outbox and any other caller.

Fictional data only.
"""

from datetime import datetime, timedelta, timezone

import pytest

from config import Config
from models import DocumentRequest
from services import request_limits as limits
from tests.factories import (
    default_barangay,
    make_document_type,
    make_resident,
)
from tests.test_catalog import PASSWORD, _login


@pytest.fixture(autouse=True)
def _real_limits(monkeypatch):
    """conftest lifts the caps for the bulk-fixture suite; put them back here."""
    monkeypatch.setattr(Config, "REQUEST_MAX_OPEN_PER_TYPE", 1)
    monkeypatch.setattr(Config, "REQUEST_MAX_OPEN_TOTAL", 3)
    monkeypatch.setattr(Config, "REQUEST_MAX_PER_DAY", 5)


def _setup(client, db, docs=1):
    """One barangay, one resident, and ``docs`` published document types."""
    barangay = default_barangay(db)
    make_resident(db, "ana@example.com", PASSWORD, "Ana Reyes", barangay=barangay)
    types = [
        make_document_type(db, f"Document {index}", barangay=barangay)
        for index in range(1, docs + 1)
    ]
    return types, _login(client, "ana@example.com")


def _submit(client, headers, doc_id, **extra):
    return client.post(
        "/api/requests",
        headers=headers,
        json={"document_type_id": doc_id, "purpose": "Employment", **extra},
    )


def _cancel(client, headers, request_id):
    return client.post(f"/api/requests/{request_id}/cancel", headers=headers, json={})


def test_a_second_open_request_for_the_same_type_is_refused(client, db):
    (doc,), ana = _setup(client, db)

    first = _submit(client, ana, doc.id)
    assert first.status_code == 201, first.json()
    reference = first.json()["data"]["reference_number"]

    second = _submit(client, ana, doc.id)
    assert second.status_code == 409, second.json()
    body = second.json()
    assert body["code"] == "request_already_open"
    # The message names the request the resident already has, so the app can
    # tell them where to look instead of just refusing.
    assert reference in body["message"]

    assert db.query(DocumentRequest).count() == 1


def test_cancelling_frees_the_slot_for_the_same_document(client, db):
    (doc,), ana = _setup(client, db)

    first = _submit(client, ana, doc.id)
    assert _cancel(client, ana, first.json()["data"]["id"]).status_code == 200

    again = _submit(client, ana, doc.id)
    assert again.status_code == 201, again.json()
    assert again.json()["data"]["reference_number"] != (
        first.json()["data"]["reference_number"]
    )


def test_three_open_requests_is_the_ceiling(client, db):
    docs, ana = _setup(client, db, docs=4)

    for doc in docs[: limits.DEFAULT_MAX_OPEN_TOTAL]:
        assert _submit(client, ana, doc.id).status_code == 201

    blocked = _submit(client, ana, docs[limits.DEFAULT_MAX_OPEN_TOTAL].id)
    assert blocked.status_code == 409, blocked.json()
    assert blocked.json()["code"] == "too_many_open_requests"


def test_five_submissions_in_a_day_is_the_ceiling(client, db):
    (doc,), ana = _setup(client, db)

    # Cancel after each one so the three-open cap is never the reason for the
    # refusal: this test is about the rolling window.
    for _ in range(limits.DEFAULT_MAX_PER_DAY):
        created = _submit(client, ana, doc.id)
        assert created.status_code == 201, created.json()
        assert _cancel(client, ana, created.json()["data"]["id"]).status_code == 200

    blocked = _submit(client, ana, doc.id)
    assert blocked.status_code == 429, blocked.json()
    assert blocked.json()["code"] == "daily_request_limit"


def test_a_request_older_than_the_window_does_not_count(client, db):
    (doc,), ana = _setup(client, db)

    for _ in range(limits.DEFAULT_MAX_PER_DAY):
        created = _submit(client, ana, doc.id)
        assert created.status_code == 201, created.json()
        assert _cancel(client, ana, created.json()["data"]["id"]).status_code == 200

    # Age every row past the window.
    old = datetime.now(timezone.utc) - limits.WINDOW - timedelta(minutes=1)
    for row in db.query(DocumentRequest).all():
        row.created_at = old
    db.commit()

    allowed = _submit(client, ana, doc.id)
    assert allowed.status_code == 201, allowed.json()


def test_a_needs_correction_request_asks_for_a_resubmission(client, db):
    (doc,), ana = _setup(client, db)

    created = _submit(client, ana, doc.id)
    row = db.query(DocumentRequest).filter_by(id=created.json()["data"]["id"]).one()
    row.status = "Needs Correction"
    db.commit()

    blocked = _submit(client, ana, doc.id)
    assert blocked.status_code == 409, blocked.json()
    assert blocked.json()["code"] == "request_already_open"
    assert "resubmit" in blocked.json()["message"].lower()


def test_another_resident_is_not_affected(client, db):
    (doc,), ana = _setup(client, db)
    make_resident(
        db,
        "ben@example.com",
        PASSWORD,
        "Ben Cruz",
        barangay=default_barangay(db),
    )

    assert _submit(client, ana, doc.id).status_code == 201
    ben = _login(client, "ben@example.com")
    assert _submit(client, ben, doc.id).status_code == 201


def test_a_replayed_client_token_returns_the_original_request(client, db):
    (doc,), ana = _setup(client, db)

    first = _submit(client, ana, doc.id, client_token="draft-abc")
    assert first.status_code == 201, first.json()

    replay = _submit(client, ana, doc.id, client_token="draft-abc")
    # The idempotency check runs before the spam rules: a retried sync is the
    # same request, not a second one.
    assert replay.status_code == 200, replay.json()
    assert replay.json()["data"]["id"] == first.json()["data"]["id"]
    assert db.query(DocumentRequest).count() == 1
