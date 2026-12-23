import os
import sys

from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main as backend_main  # noqa: E402


def _login(client, houseno: str, password: str) -> dict:
    r = client.post("/login", json={"houseno": houseno, "password": password})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def test_resident_marketplace_and_lost_found_rbac(tmp_path, monkeypatch):
    db_file = str(tmp_path / "test_marketplace.db")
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

    # Resident A creates a Lost & Found post, Resident B creates a For Sale item
    r1 = client.post(
        "/marketplace",
        headers=res_a,
        json={
            "listing_type": "Lost & Found",
            "title": "Found Honda car key near Tower A",
            "description": "Kept with main gate security",
            "contact_phone": "9988776601",
        },
    )
    assert r1.status_code == 200, r1.text
    p1 = r1.json()
    assert p1["status"] == "Open"
    assert p1["houseno"] == "A101"

    r2 = client.post(
        "/marketplace",
        headers=res_b,
        json={
            "listing_type": "For Sale",
            "title": "Kids Bicycle 20-inch",
            "description": "Barely used, good condition",
            "price": 2500,
            "contact_phone": "9988776602",
        },
    )
    assert r2.status_code == 200
    p2 = r2.json()

    # Filtering by listing_type works
    lf_only = client.get(
        "/marketplace?listing_type=Lost+%26+Found", headers=res_b
    ).json()
    assert len(lf_only) == 1
    assert lf_only[0]["id"] == p1["id"]

    # Neighbor B cannot alter or delete Resident A's listing
    assert (
        client.put(
            f"/marketplace/{p1['id']}/status",
            headers=res_b,
            json={"status": "Claimed"},
        ).status_code
        == 403
    )
    assert (
        client.delete(f"/marketplace/{p1['id']}", headers=res_b).status_code == 403
    )

    # Owner marks Claimed -> Open posts sort ahead of Claimed
    r_upd = client.put(
        f"/marketplace/{p1['id']}/status",
        headers=res_a,
        json={"status": "Claimed"},
    )
    assert r_upd.status_code == 200
    assert r_upd.json()["status"] == "Claimed"

    ordered = client.get("/marketplace", headers=res_a).json()
    assert [x["id"] for x in ordered] == [p2["id"], p1["id"]]

    # Owner deletes p1, Committee moderates/deletes p2
    assert client.delete(f"/marketplace/{p1['id']}", headers=res_a).status_code == 200
    assert client.delete(f"/marketplace/{p2['id']}", headers=sec_h).status_code == 200
    assert client.get("/marketplace", headers=res_a).json() == []
