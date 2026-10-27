"""Workflow tests — submission, transitions, files, isolation."""

import re

from models import DocumentType, Notification, Role, User
from services.auth import hash_password

REF_RE = re.compile(r"^BF-\d{4}-\d{6}$")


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
    return res.json()["data"]["token"]


def _auth(client, email, password):
    return {"Authorization": f"Bearer {_login(client, email, password)}"}


def _setup(client, db):
    """Two residents, one staff, one doc type. Returns (client, headers...)."""
    _user(db, "alice@example.com", "Password123", "resident")
    _user(db, "bob@example.com", "Password123", "resident")
    _user(db, "staff@example.com", "Staff123!", "staff")
    doc = DocumentType(name="Barangay Clearance")
    db.add(doc)
    db.commit()
    return (
        client,
        _auth(client, "alice@example.com", "Password123"),
        _auth(client, "bob@example.com", "Password123"),
        _auth(client, "staff@example.com", "Staff123!"),
        doc.id,
    )


def _submit(client, headers, doc_id, purpose="Employment requirement"):
    return client.post(
        "/api/requests",
        headers=headers,
        json={
            "document_type_id": doc_id,
            "purpose": purpose,
            "request_type": "Employment",
        },
    )


def test_submit_returns_reference_and_history(client, db):
    client, alice, _, _, doc_id = _setup(client, db)
    res = _submit(client, alice, doc_id)
    assert res.status_code == 201, res.json()
    data = res.json()["data"]
    assert REF_RE.match(data["reference_number"]), data
    assert data["status"] == "Submitted"

    hist = client.get(
        f"/api/requests/{data['id']}/history", headers=alice
    )
    assert hist.status_code == 200
    entries = hist.json()["data"]
    assert len(entries) == 1
    assert entries[0]["prev_status"] is None
    assert entries[0]["new_status"] == "Submitted"


def test_submit_with_client_token_is_idempotent(client, db):
    """A queued offline request replayed after reconnect must not duplicate."""
    client, alice, bob, _, doc_id = _setup(client, db)
    body = {
        "document_type_id": doc_id,
        "purpose": "Queued while offline",
        "client_token": "draft-4f8c2a91b7",
    }
    first = client.post("/api/requests", headers=alice, json=body)
    assert first.status_code == 201, first.json()
    replay = client.post("/api/requests", headers=alice, json=body)
    assert replay.status_code == 200, replay.json()
    assert replay.json()["data"]["id"] == first.json()["data"]["id"]
    assert (
        replay.json()["data"]["reference_number"]
        == first.json()["data"]["reference_number"]
    )

    listing = client.get("/api/requests", headers=alice).json()["data"]
    assert listing["total"] == 1

    # Tokens are scoped per resident: the same key from another account is
    # a genuinely new request, not a cross-account replay.
    other = client.post("/api/requests", headers=bob, json=body)
    assert other.status_code == 201
    assert other.json()["data"]["id"] != first.json()["data"]["id"]


def test_submit_validation(client, db):
    client, alice, _, _, doc_id = _setup(client, db)
    assert _submit(client, alice, 9999).status_code == 404
    res = client.post(
        "/api/requests",
        headers=alice,
        json={"document_type_id": doc_id, "purpose": "  "},
    )
    assert res.status_code == 422
    assert client.post("/api/requests", headers=alice, json={}).status_code in (404, 422)
    # Staff cannot submit as resident.
    staff_headers = _auth(client, "staff@example.com", "Staff123!")
    assert _submit(client, staff_headers, doc_id).status_code == 403


def test_resident_isolation(client, db):
    client, alice, bob, staff, doc_id = _setup(client, db)
    rid = _submit(client, alice, doc_id).json()["data"]["id"]

    assert client.get(f"/api/requests/{rid}", headers=bob).status_code == 404
    assert client.get(f"/api/requests/{rid}/history", headers=bob).status_code == 404
    assert client.get(f"/api/requests/{rid}", headers=staff).status_code == 200

    mine = client.get("/api/requests", headers=bob).json()["data"]
    assert mine["total"] == 0
    all_q = client.get("/api/requests", headers=staff).json()["data"]
    assert all_q["total"] == 1


def test_staff_review_transitions_and_guards(client, db):
    client, alice, _, staff, doc_id = _setup(client, db)
    rid = _submit(client, alice, doc_id).json()["data"]["id"]

    # Resident attempting review gets 403.
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=alice,
        json={"status": "Processing"},
    )
    assert res.status_code == 403

    # Invalid jump Submitted -> Processing rejected.
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={"status": "Processing"},
    )
    assert res.status_code == 422

    # Submitted -> Under Review.
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={"status": "Under Review"},
    )
    assert res.status_code == 200, res.json()

    # Needs Correction without instructions rejected.
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={"status": "Needs Correction"},
    )
    assert res.status_code == 422
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={"status": "Needs Correction", "remarks": "ID photo is blurry."},
    )
    assert res.status_code == 200

    # Terminal states are terminal: rejection then no further moves.
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={"status": "Rejected", "remarks": "Not a resident."},
    )
    # Rejected from Needs Correction is invalid per map.
    assert res.status_code == 422

    # Resubmit returns to Under Review.
    res = client.post(
        f"/api/requests/{rid}/resubmit",
        headers=alice,
        json={"remarks": "Re-attached clear ID."},
    )
    assert res.status_code == 200, res.json()
    assert res.json()["data"]["status"] == "Under Review"

    # Under Review -> Processing -> Ready (pickup instructions required).
    assert (
        client.patch(
            f"/api/requests/{rid}/status",
            headers=staff,
            json={"status": "Processing"},
        ).status_code
        == 200
    )
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={"status": "Ready for Pickup"},
    )
    assert res.status_code == 422
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={
            "status": "Ready for Pickup",
            "pickup_instructions": "Window 3, bring original ID.",
        },
    )
    assert res.status_code == 200
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={"status": "Completed"},
    )
    assert res.status_code == 200

    # Completed is terminal.
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={"status": "Cancelled"},
    )
    assert res.status_code == 422

    # Resident sees the full timeline + staff remarks.
    hist = client.get(f"/api/requests/{rid}/history", headers=alice).json()[
        "data"
    ]
    assert [h["new_status"] for h in hist] == [
        "Submitted",
        "Under Review",
        "Needs Correction",
        "Under Review",
        "Processing",
        "Ready for Pickup",
        "Completed",
    ]
    detail = client.get(f"/api/requests/{rid}", headers=alice).json()["data"]
    assert detail["pickup_instructions"] == "Window 3, bring original ID."

    # A notification was created for the resident.
    notes = db.query(Notification).filter_by(request_id=rid).all()
    assert len(notes) >= 5


def test_cancel_rules(client, db):
    client, alice, bob, staff, doc_id = _setup(client, db)
    rid = _submit(client, alice, doc_id).json()["data"]["id"]
    # Other resident cannot cancel.
    assert (
        client.post(f"/api/requests/{rid}/cancel", headers=bob).status_code == 404
    )
    # Owner cancels from Submitted.
    res = client.post(f"/api/requests/{rid}/cancel", headers=alice)
    assert res.status_code == 200
    assert res.json()["data"]["status"] == "Cancelled"
    # Double cancel rejected.
    assert client.post(f"/api/requests/{rid}/cancel", headers=alice).status_code == 422


def test_pagination_search_filter(client, db):
    client, alice, _, staff, doc_id = _setup(client, db)
    doc2 = DocumentType(name="Certificate of Residency")
    db.add(doc2)
    db.commit()
    for i in range(12):
        _submit(
            client, alice, doc_id if i % 2 == 0 else doc2.id, purpose=f"Purpose {i}"
        )
    page1 = client.get("/api/requests", headers=staff, params={"per_page": 5}).json()["data"]
    assert page1["total"] == 12 and page1["pages"] == 3 and len(page1["items"]) == 5
    page3 = client.get("/api/requests", headers=staff, params={"per_page": 5, "page": 3}).json()["data"]
    assert len(page3["items"]) == 2
    filt = client.get(
        "/api/requests", headers=staff, params={"document_type_id": doc2.id}
    ).json()["data"]
    assert filt["total"] == 6
    search = client.get("/api/requests", headers=staff, params={"search": "Purpose 1"}).json()["data"]
    assert search["total"] >= 2  # Purpose 1, 10, 11
    bad = client.get("/api/requests", headers=staff, params={"page": "abc"})
    assert bad.status_code == 422


def test_attachments(client, db, tmp_path):
    import services.requests as req_svc

    old = req_svc.upload_dir
    req_svc.upload_dir = lambda: str(tmp_path)
    try:
        client, alice, bob, staff, doc_id = _setup(client, db)
        rid = _submit(client, alice, doc_id).json()["data"]["id"]

        res = client.post(
            f"/api/requests/{rid}/attachments",
            headers=alice,
            files={"file": ("id.png", b"\x89PNG\r\n\x1a\n" + b"0" * 100, "image/png")},
        )
        assert res.status_code == 201, res.json()
        aid = res.json()["data"]["id"]

        # Bad type rejected.
        res = client.post(
            f"/api/requests/{rid}/attachments",
            headers=alice,
            files={"file": ("evil.exe", b"MZ" + b"0" * 100, "application/x-msdownload")},
        )
        assert res.status_code == 422

        # Oversized rejected.
        res = client.post(
            f"/api/requests/{rid}/attachments",
            headers=alice,
            files={"file": ("big.png", b"0" * (6 * 1024 * 1024), "image/png")},
        )
        assert res.status_code == 413

        # Owner and staff can download; other resident cannot.
        assert (
            client.get(
                f"/api/requests/{rid}/attachments/{aid}/download", headers=alice
            ).status_code
            == 200
        )
        assert (
            client.get(
                f"/api/requests/{rid}/attachments/{aid}/download", headers=staff
            ).status_code
            == 200
        )
        assert (
            client.get(
                f"/api/requests/{rid}/attachments/{aid}/download", headers=bob
            ).status_code
            == 404
        )
    finally:
        req_svc.upload_dir = old


def test_document_types_catalog(client, db):
    from seed import seed_all

    seed_all(db)
    token = _login(client, "maria.santos@example.com", "Resident123!")
    res = client.get(
        "/api/document-types", headers={"Authorization": f"Bearer {token}"}
    )
    assert res.status_code == 200
    names = [d["name"] for d in res.json()["data"]]
    assert "Barangay Clearance" in names
    assert client.get("/api/document-types").status_code == 401
    first = res.json()["data"][0]
    detail = client.get(
        f"/api/document-types/{first['id']}",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert detail.status_code == 200
    assert "requirements" in detail.json()["data"]
