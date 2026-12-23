import os
import sys

from fastapi.testclient import TestClient
import pytest

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main  # noqa: E402


@pytest.fixture()
def ctx(tmp_path, monkeypatch):
    test_db = str(tmp_path / "test_staff.db")
    monkeypatch.setattr(main, "DB_PATH", test_db)
    main.init_db()
    client = TestClient(main.app)

    comm_token = client.post(
        "/login",
        json={"houseno": "S001", "password": "secretary123"},
    ).json()["access_token"]
    comm_headers = {"Authorization": f"Bearer {comm_token}"}

    client.post(
        "/members",
        headers=comm_headers,
        json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
    )
    client.post(
        "/members",
        headers=comm_headers,
        json={"houseno": "B202", "familyname": "Patel", "password": "pass456"},
    )

    res1_token = client.post(
        "/login",
        json={"houseno": "A101", "password": "pass123"},
    ).json()["access_token"]
    res2_token = client.post(
        "/login",
        json={"houseno": "B202", "password": "pass456"},
    ).json()["access_token"]
    guard_token = client.post(
        "/login",
        json={"houseno": "G001", "password": "guard123"},
    ).json()["access_token"]

    return (
        client,
        comm_headers,
        {"Authorization": f"Bearer {res1_token}"},
        {"Authorization": f"Bearer {res2_token}"},
        {"Authorization": f"Bearer {guard_token}"},
    )


def test_staff_registration_assignments_checkin_checkout_and_ratings(ctx):
    client, comm_headers, res1_h, res2_h, guard_h = ctx

    # Resident cannot register staff directly
    assert client.post(
        "/staff",
        headers=res1_h,
        json={"name": "Sunita", "role_type": "Maid"},
    ).status_code == 403

    # Guard registers Sunita with A101 assigned
    created = client.post(
        "/staff",
        headers=guard_h,
        json={
            "name": "Sunita Devi",
            "role_type": "Maid",
            "phone": "9898989898",
            "houses": ["A101"],
        },
    )
    assert created.status_code == 200
    staff = created.json()
    sid = staff["id"]
    assert staff["badge_code"].startswith("ST-")
    assert staff["assigned_houses"] == ["A101"]
    assert staff["is_inside"] is False

    # Resident B202 links Sunita to B202, but cannot assign for A101
    assert client.post(
        f"/staff/{sid}/assign",
        headers=res2_h,
        json={"houseno": "A101"},
    ).status_code == 403
    assert client.post(
        f"/staff/{sid}/assign",
        headers=res2_h,
        json={},
    ).status_code == 200

    # Guard checks Sunita in -> double check-in blocked -> check out works
    assert client.post(f"/staff/{sid}/checkin", headers=res1_h).status_code == 403
    checked_in = client.post(f"/staff/{sid}/checkin", headers=guard_h)
    assert checked_in.status_code == 200
    assert checked_in.json()["is_inside"] is True
    assert client.post(f"/staff/{sid}/checkin", headers=guard_h).status_code == 400

    checked_out = client.post(f"/staff/{sid}/checkout", headers=guard_h)
    assert checked_out.status_code == 200
    assert checked_out.json()["is_inside"] is False

    logs = client.get(f"/staff/{sid}/attendance", headers=res1_h).json()
    assert len(logs) == 1
    assert logs[0]["checkin_time"] is not None
    assert logs[0]["checkout_time"] is not None

    # Both households rate Sunita -> average computed + upsert on re-rating
    client.post(f"/staff/{sid}/review", headers=res1_h, json={"rating": 5, "comment": "Very punctual"})
    r2 = client.post(f"/staff/{sid}/review", headers=res2_h, json={"rating": 3, "comment": "Good"})
    assert r2.status_code == 200
    assert r2.json()["avg_rating"] == 4.0
    assert r2.json()["review_count"] == 2

    # Unlink B202 and verify mine_only filter
    assert client.delete(f"/staff/{sid}/assign/B202", headers=res2_h).status_code == 200
    assert len(client.get("/staff?mine_only=true", headers=res2_h).json()) == 0
    assert len(client.get("/staff?mine_only=true", headers=res1_h).json()) == 1

    # Committee deletes staff profile
    assert client.delete(f"/staff/{sid}", headers=comm_headers).status_code == 200
    assert client.get("/staff", headers=comm_headers).json() == []
