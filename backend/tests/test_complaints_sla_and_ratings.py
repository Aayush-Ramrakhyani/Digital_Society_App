from datetime import datetime, timedelta
import os
import sys

from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main as backend_main  # noqa: E402


def _login(client, houseno: str, password: str) -> dict:
    r = client.post("/login", json={"houseno": houseno, "password": password})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def test_complaint_sla_escalation_and_resident_rating(tmp_path, monkeypatch):
    db_file = str(tmp_path / "test_complaints_sla.db")
    monkeypatch.setattr(backend_main, "DB_PATH", db_file)
    backend_main.init_db()
    client = TestClient(backend_main.app)

    sec_h = _login(client, "S001", "secretary123")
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
    res_a = _login(client, "A101", "pass123")
    res_b = _login(client, "B202", "pass456")

    old_date = (datetime.now().date() - timedelta(days=4)).isoformat()

    # Urgent complaint filed 4 days ago -> 1-day SLA is breached
    r_add = client.post(
        "/complaints",
        headers=res_a,
        json={
            "houseno": "A101",
            "title": "Main Water Pipe Burst",
            "description": "Basement riser leaking heavily",
            "date": old_date,
            "priority": "Urgent",
        },
    )
    assert r_add.status_code == 200, r_add.text
    cid = r_add.json()["id"]

    # Check SLA breached flag before escalation
    mine = client.get("/complaints/A101", headers=res_a).json()
    assert len(mine) == 1
    assert mine[0]["priority"] == "Urgent"
    assert mine[0]["sla_breached"] is True
    assert mine[0]["escalated"] is False

    # Cannot rate unresolved complaint
    r_unres = client.post(
        f"/complaints/{cid}/rate",
        headers=res_a,
        json={"rating": 4, "review": "Still waiting"},
    )
    assert r_unres.status_code == 400

    # Neighbor B cannot escalate A101's complaint
    r_forbid = client.post(
        f"/complaints/{cid}/escalate",
        headers=res_b,
        json={"note": "Not my unit"},
    )
    assert r_forbid.status_code == 403

    # Resident A escalates SLA-breached complaint
    r_esc = client.post(
        f"/complaints/{cid}/escalate",
        headers=res_a,
        json={"note": "Water pooling near lift shaft"},
    )
    assert r_esc.status_code == 200, r_esc.text
    esc = r_esc.json()
    assert esc["escalated"] is True
    assert esc["escalation_note"] == "Water pooling near lift shaft"

    # Committee resolves complaint
    r_upd = client.put(
        f"/complaints/{cid}",
        headers=sec_h,
        json={"status": "Resolved", "action": "Valve replaced"},
    )
    assert r_upd.status_code == 200

    # Neighbor B still cannot rate A101's complaint
    assert (
        client.post(
            f"/complaints/{cid}/rate",
            headers=res_b,
            json={"rating": 2, "review": "Not mine"},
        ).status_code
        == 403
    )

    # Resident A rates the resolved complaint (5 stars)
    r_rate = client.post(
        f"/complaints/{cid}/rate",
        headers=res_a,
        json={"rating": 5, "review": "Quick emergency repair after escalation!"},
    )
    assert r_rate.status_code == 200, r_rate.text
    rated = r_rate.json()
    assert rated["resident_rating"] == 5
    assert rated["resident_review"] == "Quick emergency repair after escalation!"
    assert rated["sla_breached"] is False  # resolved bills/issues clear breach alert

    # Committee list reflects rating and escalation
    all_rows = client.get("/complaints", headers=sec_h).json()
    assert all_rows[0]["resident_rating"] == 5
    assert all_rows[0]["escalated"] is True
