"""Notification list/read tests — own notifications only."""

from extensions import db
from models import Notification, Role, User
from services.auth import hash_password


def _user(email, password, role_name):
    role = Role.query.filter_by(name=role_name).first()
    if role is None:
        role = Role(name=role_name, description="test")
        db.session.add(role)
        db.session.flush()
    user = User(
        email=email, password_hash=hash_password(password), role_id=role.id
    )
    db.session.add(user)
    db.session.commit()
    return user


def _login(client, email, password):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.get_json()
    return {"Authorization": f"Bearer {res.get_json()['data']['token']}"}


def test_notifications_own_list_and_read(app_ctx):
    alice = _user("alice@example.com", "Password123", "resident")
    bob = _user("bob@example.com", "Password123", "resident")
    db.session.add(
        Notification(user_id=alice.id, title="T1", body="B1")
    )
    db.session.add(
        Notification(user_id=alice.id, title="T2", body="B2", is_read=True)
    )
    db.session.add(Notification(user_id=bob.id, title="Other", body="X"))
    db.session.commit()

    client = app_ctx.test_client()
    alice_h = _login(client, "alice@example.com", "Password123")

    assert client.get("/api/notifications").status_code == 401
    res = client.get("/api/notifications", headers=alice_h)
    assert res.status_code == 200
    data = res.get_json()["data"]
    assert len(data["items"]) == 2
    assert data["unread_count"] == 1
    assert all("Other" not in n["title"] for n in data["items"])

    unread = client.get(
        "/api/notifications?unread_only=1", headers=alice_h
    ).get_json()["data"]
    assert len(unread["items"]) == 1

    nid = data["items"][0]["id"]
    mark = client.patch(f"/api/notifications/{nid}/read", headers=alice_h)
    assert mark.status_code == 200
    assert mark.get_json()["data"]["is_read"] is True

    # Bob's notification id is invisible to Alice (404, not 403 — no leaking).
    bob_note = Notification.query.filter_by(user_id=bob.id).first()
    assert (
        client.patch(
            f"/api/notifications/{bob_note.id}/read", headers=alice_h
        ).status_code
        == 404
    )

    all_read = client.post("/api/notifications/read-all", headers=alice_h)
    assert all_read.status_code == 200
    assert (
        client.get("/api/notifications", headers=alice_h).get_json()["data"][
            "unread_count"
        ]
        == 0
    )
