import os
import sys

from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main as backend_main  # noqa: E402


def _login(client, houseno: str, password: str) -> tuple[dict, dict]:
    r = client.post(
        "/login",
        json={"houseno": houseno, "password": password},
    )
    assert r.status_code == 200, r.text
    data = r.json()
    return {"Authorization": f"Bearer {data['access_token']}"}, data["user"]


def test_sos_broadcast_acknowledge_resolve_and_rbac(tmp_path, monkeypatch):
    db_file = str(tmp_path / "test_sos.db")
    monkeypatch.setattr(backend_main, "DB_PATH", db_file)
    backend_main.init_db()
    client = TestClient(backend_main.app)

    sec_h, sec_user = _login(client, "S001", "secretary123")
    guard_h, guard_user = _login(client, "G001", "guard123")

    client.post(
        "/members",
        headers=sec_h,
        json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
    )
    client.post(
        "/members",
        headers=sec_h,
        json={"houseno": "B202", "familyname": "Patel", "password": "pass456"},
    )

    res_a, _ = _login(client, "A101", "pass123")
    res_b, _ = _login(client, "B202", "pass456")

    # Resident A triggers a Medical SOS
    r = client.post(
        "/sos",
        headers=res_a,
        json={"category": "Medical", "note": "Need wheelchair at Tower A lift"},
    )
    assert r.status_code == 200, r.text
    alert = r.json()
    alert_id = alert["id"]
    assert alert["houseno"] == "A101"
    assert alert["category"] == "Medical"
    assert alert["status"] == "Active"

    # Neighbor (Resident B) cannot acknowledge nor resolve Resident A's alert
    r = client.put(f"/sos/{alert_id}/acknowledge", headers=res_b)
    assert r.status_code == 403
    r = client.put(f"/sos/{alert_id}/resolve", headers=res_b)
    assert r.status_code == 403

    # Guard acknowledges alert
    r = client.put(f"/sos/{alert_id}/acknowledge", headers=guard_h)
    assert r.status_code == 200
    acked = r.json()
    assert acked["status"] == "Acknowledged"
    assert acked["acknowledged_by"] == guard_user["familyname"]

    # Resident B sees active/acknowledged society alert, and guard sees it too
    assert len(client.get("/sos", headers=guard_h).json()) == 1
    assert len(client.get("/sos", headers=res_b).json()) == 1

    # Committee resolves the alert
    r = client.put(f"/sos/{alert_id}/resolve", headers=sec_h)
    assert r.status_code == 200
    resolved = r.json()
    assert resolved["status"] == "Resolved"
    assert resolved["resolved_by"] == sec_user["familyname"]

    # Resident A triggers a second SOS and cancels/resolves their own false alarm
    r2 = client.post(
        "/sos",
        headers=res_a,
        json={"category": "Security", "note": "False tap check"},
    )
    assert r2.status_code == 200
    second_id = r2.json()["id"]
    r2_res = client.put(f"/sos/{second_id}/resolve", headers=res_a)
    assert r2_res.status_code == 200
    assert r2_res.json()["status"] == "Resolved"

    # Privacy check: Resident B only sees active/acknowledged or own alerts, not A101 resolved history
    assert client.get("/sos", headers=res_b).json() == []
    assert len(client.get("/sos", headers=res_a).json()) == 2
    assert len(client.get("/sos", headers=sec_h).json()) == 2
