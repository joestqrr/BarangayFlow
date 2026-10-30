"""Notification list/read tests — own notifications only."""

from models import Notification
from tests.factories import default_barangay, make_user


def _user(db, email, password, role_name):
    return make_user(db, email, password, role_name)


def _login(client, email, password):
    res = client.post("/api/auth/login", json={"email": email, "password": password})
    assert res.status_code == 200, res.json()
    return {"Authorization": f"Bearer {res.json()['data']['token']}"}


def test_notifications_own_list_and_read(client, db):
    alice = _user(db, "alice@example.com", "Password123", "resident")
    bob = _user(db, "bob@example.com", "Password123", "resident")
    tenant = default_barangay(db)
    db.add(
        Notification(
            barangay_id=tenant.id, user_id=alice.id, title="T1", body="B1"
        )
    )
    db.add(
        Notification(
            barangay_id=tenant.id,
            user_id=alice.id,
            title="T2",
            body="B2",
            is_read=True,
        )
    )
    db.add(
        Notification(
            barangay_id=tenant.id, user_id=bob.id, title="Other", body="X"
        )
    )
    db.commit()

    alice_h = _login(client, "alice@example.com", "Password123")

    assert client.get("/api/notifications").status_code == 401
    res = client.get("/api/notifications", headers=alice_h)
    assert res.status_code == 200
    data = res.json()["data"]
    assert len(data["items"]) == 2
    assert data["unread_count"] == 1
    assert all("Other" not in n["title"] for n in data["items"])

    unread = client.get(
        "/api/notifications", headers=alice_h, params={"unread_only": 1}
    ).json()["data"]
    assert len(unread["items"]) == 1

    nid = data["items"][0]["id"]
    mark = client.patch(f"/api/notifications/{nid}/read", headers=alice_h)
    assert mark.status_code == 200
    assert mark.json()["data"]["is_read"] is True

    # Bob's notification id is invisible to Alice (404, not 403 — no leaking).
    bob_note = db.query(Notification).filter_by(user_id=bob.id).first()
    assert (
        client.patch(
            f"/api/notifications/{bob_note.id}/read", headers=alice_h
        ).status_code
        == 404
    )

    all_read = client.post("/api/notifications/read-all", headers=alice_h)
    assert all_read.status_code == 200
    assert (
        client.get("/api/notifications", headers=alice_h).json()["data"][
            "unread_count"
        ]
        == 0
    )
