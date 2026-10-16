"""Phase 5 workflow tests — submission, transitions, files, isolation."""

import io
import re

from extensions import db
from models import DocumentType, Notification, Role, User
from services.auth import hash_password

REF_RE = re.compile(r"^BF-\d{4}-\d{6}$")


def _seed_roles():
    roles = {}
    for name in ("resident", "staff", "admin"):
        role = Role.query.filter_by(name=name).first()
        if role is None:
            role = Role(name=name, description="test")
            db.session.add(role)
            db.session.flush()
        roles[name] = role
    return roles


def _user(email, password, role_name):
    roles = _seed_roles()
    user = User(
        email=email, password_hash=hash_password(password), role_id=roles[role_name].id
    )
    db.session.add(user)
    db.session.commit()
    return user


def _login(client, email, password):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.get_json()
    return res.get_json()["data"]["token"]


def _auth(client, email, password):
    return {"Authorization": f"Bearer {_login(client, email, password)}"}


def _setup(app_ctx):
    """Two residents, one staff, one doc type. Returns (client, headers...)."""
    _user("alice@example.com", "Password123", "resident")
    _user("bob@example.com", "Password123", "resident")
    _user("staff@example.com", "Staff123!", "staff")
    doc = DocumentType(name="Barangay Clearance")
    db.session.add(doc)
    db.session.commit()
    client = app_ctx.test_client()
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


def test_submit_returns_reference_and_history(app_ctx):
    client, alice, _, _, doc_id = _setup(app_ctx)
    res = _submit(client, alice, doc_id)
    assert res.status_code == 201, res.get_json()
    data = res.get_json()["data"]
    assert REF_RE.match(data["reference_number"]), data
    assert data["status"] == "Submitted"

    hist = client.get(
        f"/api/requests/{data['id']}/history", headers=alice
    )
    assert hist.status_code == 200
    entries = hist.get_json()["data"]
    assert len(entries) == 1
    assert entries[0]["prev_status"] is None
    assert entries[0]["new_status"] == "Submitted"


def test_submit_validation(app_ctx):
    client, alice, _, _, doc_id = _setup(app_ctx)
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


def test_resident_isolation(app_ctx):
    client, alice, bob, staff, doc_id = _setup(app_ctx)
    rid = _submit(client, alice, doc_id).get_json()["data"]["id"]

    assert client.get(f"/api/requests/{rid}", headers=bob).status_code == 404
    assert client.get(f"/api/requests/{rid}/history", headers=bob).status_code == 404
    assert client.get(f"/api/requests/{rid}", headers=staff).status_code == 200

    mine = client.get("/api/requests", headers=bob).get_json()["data"]
    assert mine["total"] == 0
    all_q = client.get("/api/requests", headers=staff).get_json()["data"]
    assert all_q["total"] == 1


def test_staff_review_transitions_and_guards(app_ctx):
    client, alice, _, staff, doc_id = _setup(app_ctx)
    rid = _submit(client, alice, doc_id).get_json()["data"]["id"]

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
    assert res.status_code == 200, res.get_json()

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
    assert res.status_code == 200, res.get_json()
    assert res.get_json()["data"]["status"] == "Under Review"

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
    hist = client.get(f"/api/requests/{rid}/history", headers=alice).get_json()[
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
    detail = client.get(f"/api/requests/{rid}", headers=alice).get_json()["data"]
    assert detail["pickup_instructions"] == "Window 3, bring original ID."

    # A notification was created for the resident.
    notes = Notification.query.filter_by(request_id=rid).all()
    assert len(notes) >= 5


def test_cancel_rules(app_ctx):
    client, alice, bob, staff, doc_id = _setup(app_ctx)
    rid = _submit(client, alice, doc_id).get_json()["data"]["id"]
    # Other resident cannot cancel.
    assert (
        client.post(f"/api/requests/{rid}/cancel", headers=bob).status_code == 404
    )
    # Owner cancels from Submitted.
    res = client.post(f"/api/requests/{rid}/cancel", headers=alice)
    assert res.status_code == 200
    assert res.get_json()["data"]["status"] == "Cancelled"
    # Double cancel rejected.
    assert client.post(f"/api/requests/{rid}/cancel", headers=alice).status_code == 422


def test_pagination_search_filter(app_ctx):
    client, alice, _, staff, doc_id = _setup(app_ctx)
    doc2 = DocumentType(name="Certificate of Residency")
    db.session.add(doc2)
    db.session.commit()
    for i in range(12):
        _submit(
            client, alice, doc_id if i % 2 == 0 else doc2.id, purpose=f"Purpose {i}"
        )
    page1 = client.get("/api/requests?per_page=5", headers=staff).get_json()["data"]
    assert page1["total"] == 12 and page1["pages"] == 3 and len(page1["items"]) == 5
    page3 = client.get("/api/requests?per_page=5&page=3", headers=staff).get_json()["data"]
    assert len(page3["items"]) == 2
    filt = client.get(
        f"/api/requests?document_type_id={doc2.id}", headers=staff
    ).get_json()["data"]
    assert filt["total"] == 6
    search = client.get("/api/requests?search=Purpose 1", headers=staff).get_json()["data"]
    assert search["total"] >= 2  # Purpose 1, 10, 11
    bad = client.get("/api/requests?page=abc", headers=staff)
    assert bad.status_code == 422


def test_attachments(app_ctx, tmp_path):
    import services.requests as req_svc

    old = req_svc.upload_dir
    req_svc.upload_dir = lambda: str(tmp_path)
    try:
        client, alice, bob, staff, doc_id = _setup(app_ctx)
        rid = _submit(client, alice, doc_id).get_json()["data"]["id"]

        png = (
            io.BytesIO(b"\x89PNG\r\n\x1a\n" + b"0" * 100),
            "id.png",
            "image/png",
        )
        res = client.post(
            f"/api/requests/{rid}/attachments",
            headers=alice,
            data={"file": png},
            content_type="multipart/form-data",
        )
        assert res.status_code == 201, res.get_json()
        aid = res.get_json()["data"]["id"]

        # Bad type rejected.
        exe = (
            io.BytesIO(b"MZ" + b"0" * 100),
            "evil.exe",
            "application/x-msdownload",
        )
        res = client.post(
            f"/api/requests/{rid}/attachments",
            headers=alice,
            data={"file": exe},
            content_type="multipart/form-data",
        )
        assert res.status_code == 422

        # Oversized rejected.
        big = (
            io.BytesIO(b"0" * (6 * 1024 * 1024)),
            "big.png",
            "image/png",
        )
        res = client.post(
            f"/api/requests/{rid}/attachments",
            headers=alice,
            data={"file": big},
            content_type="multipart/form-data",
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


def test_document_types_catalog(app_ctx):
    from seed import seed_all

    seed_all()
    client = app_ctx.test_client()
    token = _login(client, "maria.santos@example.com", "Resident123!")
    res = client.get(
        "/api/document-types", headers={"Authorization": f"Bearer {token}"}
    )
    assert res.status_code == 200
    names = [d["name"] for d in res.get_json()["data"]]
    assert "Barangay Clearance" in names
    assert client.get("/api/document-types").status_code == 401
    first = res.get_json()["data"][0]
    detail = client.get(
        f"/api/document-types/{first['id']}",
        headers={"Authorization": f"Bearer {token}"},
    )
    assert detail.status_code == 200
    assert "requirements" in detail.get_json()["data"]
