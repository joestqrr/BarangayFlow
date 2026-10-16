"""Phase 8 integration tests — upload cap env, dispatch seam, file round-trip.

Isolated temp DB, fictional data only.
"""

import io

from config import Config
from extensions import db
from models import DocumentType, Role, User
from services.auth import hash_password
from services.notifications import (
    clear_providers,
    dispatch,
    register_provider,
)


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
    return {"Authorization": f"Bearer {res.get_json()['data']['token']}"}


def _setup(app_ctx):
    _user("alice@example.com", "Password123", "resident")
    _user("staff@example.com", "Staff123!", "staff")
    doc = DocumentType(name="Barangay Clearance")
    db.session.add(doc)
    db.session.commit()
    client = app_ctx.test_client()
    return (
        client,
        _login(client, "alice@example.com", "Password123"),
        _login(client, "staff@example.com", "Staff123!"),
        doc.id,
    )


def _png(nbytes):
    return (io.BytesIO(b"\x89PNG\r\n\x1a\n" + b"0" * nbytes), "id.png", "image/png")


def test_upload_cap_reads_env(app_ctx, tmp_path):
    import services.requests as req_svc

    old_dir = req_svc.upload_dir
    old_mb = Config.MAX_UPLOAD_MB
    req_svc.upload_dir = lambda: str(tmp_path)
    try:
        client, alice, _, doc_id = _setup(app_ctx)
        rid = client.post(
            "/api/requests",
            headers=alice,
            json={"document_type_id": doc_id, "purpose": "Cap check"},
        ).get_json()["data"]["id"]

        # Default cap is 5 MB: 6 MB rejected with the default message.
        big = client.post(
            f"/api/requests/{rid}/attachments",
            headers=alice,
            data={"file": _png(6 * 1024 * 1024)},
            content_type="multipart/form-data",
        )
        assert big.status_code == 413
        assert "5 MB" in big.get_json()["message"]

        # Staging override to 1 MB is honored without a code change.
        Config.MAX_UPLOAD_MB = 1
        over = client.post(
            f"/api/requests/{rid}/attachments",
            headers=alice,
            data={"file": _png(2 * 1024 * 1024)},
            content_type="multipart/form-data",
        )
        assert over.status_code == 413
        assert "1 MB" in over.get_json()["message"]
        under = client.post(
            f"/api/requests/{rid}/attachments",
            headers=alice,
            data={"file": _png(100)},
            content_type="multipart/form-data",
        )
        assert under.status_code == 201, under.get_json()
    finally:
        req_svc.upload_dir = old_dir
        Config.MAX_UPLOAD_MB = old_mb


def test_dispatch_seam_pluggable(app_ctx):
    client, alice, staff, doc_id = _setup(app_ctx)
    rid = client.post(
        "/api/requests",
        headers=alice,
        json={"document_type_id": doc_id, "purpose": "Dispatch check"},
    ).get_json()["data"]["id"]

    received = []

    class FakePush:
        def send(self, notification):
            received.append(notification)

    # No providers registered: transitions still work (in-app only).
    clear_providers()
    res = client.patch(
        f"/api/requests/{rid}/status",
        headers=staff,
        json={"status": "Under Review"},
    )
    assert res.status_code == 200
    assert received == []

    # Registered providers get the committed notification row.
    register_provider("push", FakePush())
    try:
        res = client.patch(
            f"/api/requests/{rid}/status",
            headers=staff,
            json={"status": "Processing", "remarks": "ok"},
        )
        assert res.status_code == 200
        assert len(received) == 1
        assert received[0].request_id == rid
        assert received[0].id is not None
    finally:
        clear_providers()

    # A broken provider never breaks the workflow (in-app still commits).
    class BrokenPush:
        def send(self, notification):
            raise RuntimeError("provider down")

    register_provider("push", BrokenPush())
    try:
        res = client.patch(
            f"/api/requests/{rid}/status",
            headers=staff,
            json={
                "status": "Ready for Pickup",
                "remarks": "done",
                "pickup_instructions": "Window 3.",
            },
        )
        assert res.status_code == 200, res.get_json()
    finally:
        clear_providers()

    # register_provider validates the interface.
    try:
        register_provider("push", object())
        raise AssertionError("should have raised")
    except ValueError:
        pass
    dispatch(object())  # no providers: safe no-op path is covered above


def test_attachment_bytes_round_trip(app_ctx, tmp_path):
    """Joint-integration proof: resident bytes == staff-downloaded bytes."""
    import services.requests as req_svc

    old = req_svc.upload_dir
    req_svc.upload_dir = lambda: str(tmp_path)
    try:
        client, alice, staff, doc_id = _setup(app_ctx)
        rid = client.post(
            "/api/requests",
            headers=alice,
            json={"document_type_id": doc_id, "purpose": "Round trip"},
        ).get_json()["data"]["id"]
        payload = b"\x89PNG\r\n\x1a\n" + bytes(range(256)) * 4
        up = client.post(
            f"/api/requests/{rid}/attachments",
            headers=alice,
            data={"file": (io.BytesIO(payload), "id.png", "image/png")},
            content_type="multipart/form-data",
        )
        assert up.status_code == 201, up.get_json()
        aid = up.get_json()["data"]["id"]
        for headers in (alice, staff):
            dl = client.get(
                f"/api/requests/{rid}/attachments/{aid}/download",
                headers=headers,
            )
            assert dl.status_code == 200
            assert dl.data == payload
    finally:
        req_svc.upload_dir = old
