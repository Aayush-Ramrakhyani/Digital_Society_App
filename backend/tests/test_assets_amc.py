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


def test_assets_amc_lifecycle_status_and_rbac(tmp_path, monkeypatch):
    db_file = str(tmp_path / "test_assets.db")
    monkeypatch.setattr(backend_main, "DB_PATH", db_file)
    backend_main.init_db()
    client = TestClient(backend_main.app)

    sec_h = _login(client, "S001", "secretary123")
    client.post(
        "/members",
        headers=sec_h,
        json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
    )
    res_h = _login(client, "A101", "pass123")

    today = datetime.now().date()
    soon = (today + timedelta(days=10)).isoformat()
    past = (today - timedelta(days=5)).isoformat()
    future = (today + timedelta(days=180)).isoformat()

    # Residents cannot create assets
    assert (
        client.post(
            "/assets",
            headers=res_h,
            json={"name": "Lift A", "vendor_name": "Otis", "amc_end": future},
        ).status_code
        == 403
    )

    # Create 3 assets across Expired, Expiring Soon, and Active
    r_exp = client.post(
        "/assets",
        headers=sec_h,
        json={
            "name": "DG Set 125kVA",
            "category": "Generator",
            "location": "Basement",
            "vendor_name": "Kirloskar Care",
            "vendor_phone": "9988776655",
            "amc_end": past,
            "annual_cost": 18000,
        },
    )
    assert r_exp.status_code == 200, r_exp.text
    dg = r_exp.json()
    assert dg["amc_status"] == "Expired"
    assert dg["days_to_expiry"] == -5

    r_soon = client.post(
        "/assets",
        headers=sec_h,
        json={
            "name": "Tower A Passenger Lift",
            "category": "Lift",
            "location": "Tower A",
            "vendor_name": "Kone India",
            "amc_end": soon,
            "annual_cost": 42000,
            "next_service_on": past,
        },
    )
    assert r_soon.status_code == 200
    lift = r_soon.json()
    assert lift["amc_status"] == "Expiring Soon"
    assert lift["service_due"] is True

    r_act = client.post(
        "/assets",
        headers=sec_h,
        json={
            "name": "Main Gate CCTV NVR",
            "category": "CCTV",
            "location": "Gate Cabin",
            "vendor_name": "HikVision Partner",
            "amc_end": future,
            "annual_cost": 9500,
        },
    )
    assert r_act.status_code == 200
    assert r_act.json()["amc_status"] == "Active"

    # Resident can read society assets, and Attention filter catches Expired + Expiring Soon
    assert len(client.get("/assets", headers=res_h).json()) == 3
    attention = client.get("/assets?status=Attention", headers=res_h).json()
    assert len(attention) == 2

    # Log service visit and extend Lift AMC
    next_q = (today + timedelta(days=90)).isoformat()
    r_svc = client.post(
        f"/assets/{lift['id']}/service",
        headers=sec_h,
        json={
            "service_date": today.isoformat(),
            "next_service_on": next_q,
            "notes": "Replaced door sensor",
        },
    )
    assert r_svc.status_code == 200
    assert r_svc.json()["last_service_on"] == today.isoformat()
    assert r_svc.json()["service_due"] is False

    r_upd = client.put(
        f"/assets/{dg['id']}",
        headers=sec_h,
        json={"amc_end": future, "annual_cost": 21000},
    )
    assert r_upd.status_code == 200
    assert r_upd.json()["amc_status"] == "Active"
    assert r_upd.json()["annual_cost"] == 21000.0

    # Delete RBAC & execution
    assert client.delete(f"/assets/{dg['id']}", headers=res_h).status_code == 403
    assert client.delete(f"/assets/{dg['id']}", headers=sec_h).status_code == 200
    assert len(client.get("/assets", headers=sec_h).json()) == 2
