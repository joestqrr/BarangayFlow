"""Report tests — aggregates only, never resident PII."""

from datetime import datetime, timezone

from models import DocumentType, Role, User
from services.auth import hash_password


def _seed_roles(db):
    roles = {}
    for name in ("resident", "staff", "admin"):
        role = db.query(Role).filter_by(name=name).first()
        if role is None:
            role = Role(name=name, description="test")
            db.add(role)
            db.flush()
        roles[name] = role
    return roles


def _user(db, email, password, role_name):
    roles = _seed_roles(db)
    user = User(
        email=email, password_hash=hash_password(password), role_id=roles[role_name].id
    )
    db.add(user)
    db.commit()
    return user


def _login(client, email, password):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.json()
    return {"Authorization": f"Bearer {res.json()['data']['token']}"}


def _setup(client, db):
    _user(db, "alice@example.com", "Password123", "resident")
    _user(db, "staff@example.com", "Staff123!", "staff")
    _user(db, "admin@example.com", "Admin123!", "admin")
    d1 = DocumentType(name="Barangay Clearance")
    d2 = DocumentType(name="Certificate of Residency")
    db.add_all([d1, d2])
    db.commit()
    return (
        client,
        _login(client, "alice@example.com", "Password123"),
        _login(client, "staff@example.com", "Staff123!"),
        _login(client, "admin@example.com", "Admin123!"),
        d1.id,
        d2.id,
    )


def _submit(client, alice, doc_id, purpose="P"):
    res = client.post(
        "/api/requests",
        headers=alice,
        json={"document_type_id": doc_id, "purpose": purpose},
    )
    assert res.status_code == 201, res.json()
    return res.json()["data"]["id"]


def _move(client, staff, rid, status, **extra):
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={"status": status, **extra},
    )
    assert res.status_code == 200, (status, res.json())


def test_summary_counts_and_average(client, db):
    client, alice, staff, admin, d1, d2 = _setup(client, db)
    r1 = _submit(client, alice, d1, "One")
    r2 = _submit(client, alice, d2, "Two")
    r3 = _submit(client, alice, d1, "Three")
    _move(client, staff, r1, "Under Review")
    _move(client, staff, r1, "Processing", remarks="ok")
    _move(
        client, staff, r1, "Ready for Pickup",
        remarks="done", pickup_instructions="Window 3.",
    )
    _move(client, staff, r1, "Completed")
    _move(client, staff, r2, "Under Review")
    _move(client, staff, r2, "Rejected", remarks="Invalid ID.")
    # r3 stays Submitted.

    res = client.get("/api/reports/summary", headers=staff)
    assert res.status_code == 200, res.json()
    data = res.json()["data"]
    assert data["received_total"] == 3
    assert data["by_status"]["Completed"] == 1
    assert data["by_status"]["Rejected"] == 1
    assert data["by_status"]["Submitted"] == 1
    assert data["by_type"]["Barangay Clearance"] == 2
    assert data["by_type"]["Certificate of Residency"] == 1
    assert data["completed"] == 1
    assert data["rejected"] == 1
    assert data["outstanding_now"] == 1  # only r3 still open
    assert data["completed_sample"] == 1
    assert data["avg_processing_hours"] is not None
    assert data["avg_processing_hours"] >= 0
    assert sum(d["received"] for d in data["per_day"]) == 3
    # Aggregates only — no resident PII anywhere in the payload.
    assert "alice" not in res.text.lower()

    # Admin sees the same shape.
    assert client.get("/api/reports/summary", headers=admin).status_code == 200


def test_summary_rbac_and_validation(client, db):
    client, alice, staff, _, d1, _ = _setup(client, db)
    assert client.get("/api/reports/summary").status_code == 401
    assert client.get("/api/reports/summary", headers=alice).status_code == 403

    _submit(client, alice, d1, "Window check")
    today = datetime.now(timezone.utc).date().isoformat()
    ok = client.get(
        "/api/reports/summary",
        headers=staff,
        params={"from": today, "to": today},
    )
    assert ok.status_code == 200, ok.json()
    assert ok.json()["data"]["received_total"] == 1

    bad = [
        {"from": today},  # to missing
        {"from": "not-a-date", "to": today},
        {"from": today, "to": "2020-01-01"},  # to <= from
        {"days": "0"},
        {"days": "abc"},
        {"days": "400"},
    ]
    for qs in bad:
        res = client.get("/api/reports/summary", headers=staff, params=qs)
        assert res.status_code == 422, qs

    empty = client.get(
        "/api/reports/summary",
        headers=staff,
        params={"from": "2000-01-01", "to": "2000-01-02"},
    ).json()["data"]
    assert empty["received_total"] == 0
    assert empty["avg_processing_hours"] is None
    assert empty["completed_sample"] == 0
