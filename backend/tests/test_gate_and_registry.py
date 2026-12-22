import os
import sys

from fastapi.testclient import TestClient
import pytest

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main  # noqa: E402


@pytest.fixture()
def ctx(tmp_path, monkeypatch):
    test_db = str(tmp_path / "test_gate.db")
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

    res_token = client.post(
        "/login",
        json={"houseno": "A101", "password": "pass123"},
    ).json()["access_token"]
    res_headers = {"Authorization": f"Bearer {res_token}"}

    guard_token = client.post(
        "/login",
        json={"houseno": "G001", "password": "guard123"},
    ).json()["access_token"]
    guard_headers = {"Authorization": f"Bearer {guard_token}"}

    return client, comm_headers, res_headers, guard_headers


def test_guard_role_permissions_and_visitor_otp_flow(ctx):
    client, comm_headers, res_headers, guard_headers = ctx

    # Guard can list units for autocomplete, but cannot access committee finance/members
    assert client.get("/units", headers=guard_headers).status_code == 200
    assert client.get("/finance/summary", headers=guard_headers).status_code == 403
    assert client.get("/members", headers=guard_headers).status_code == 403

    # Resident creates pre-approved guest pass for A101
    invite = client.post(
        "/visitors/invite",
        headers=res_headers,
        json={"visitor_name": "Karan Mehta", "purpose": "Guest", "phone": "9876543210"},
    )
    assert invite.status_code == 200
    invite_data = invite.json()
    assert invite_data["status"] == "Expected"
    pass_code = invite_data["pass_code"]
    assert len(pass_code) == 6

    # Resident cannot invite for another flat or check out visitors
    assert client.post(
        "/visitors/invite",
        headers=res_headers,
        json={"houseno": "B202", "visitor_name": "Nope"},
    ).status_code == 403
    assert client.post(
        "/visitors/verify-pass",
        headers=res_headers,
        json={"pass_code": pass_code},
    ).status_code == 403

    # Guard verifies guest OTP -> visitor moves to Inside with entry_time
    verified = client.post(
        "/visitors/verify-pass",
        headers=guard_headers,
        json={"pass_code": pass_code},
    )
    assert verified.status_code == 200
    assert verified.json()["status"] == "Inside"
    assert verified.json()["entry_time"] is not None

    # Reusing the same OTP fails
    assert client.post(
        "/visitors/verify-pass",
        headers=guard_headers,
        json={"pass_code": pass_code},
    ).status_code == 404

    # Guard logs a walk-in delivery for B202 and checks both visitors out
    walkin = client.post(
        "/visitors",
        headers=guard_headers,
        json={"houseno": "B202", "visitor_name": "Amazon Courier", "purpose": "Delivery"},
    )
    assert walkin.status_code == 200
    walkin_id = walkin.json()["id"]

    # Resident A101 only sees A101 visitors
    res_visitors = client.get("/visitors", headers=res_headers).json()
    assert len(res_visitors) == 1
    assert res_visitors[0]["visitor_name"] == "Karan Mehta"

    # Guard sees both and checks out walk-in
    guard_visitors = client.get("/visitors", headers=guard_headers).json()
    assert len(guard_visitors) == 2
    assert client.put(f"/visitors/{walkin_id}/checkout", headers=guard_headers).status_code == 200


def test_vehicle_registry_and_emergency_contacts(ctx):
    client, comm_headers, res_headers, guard_headers = ctx

    # Resident registers own vehicle
    veh = client.post(
        "/vehicles",
        headers=res_headers,
        json={
            "plate_no": "gj01 ab 1234",
            "vehicle_type": "4-Wheeler",
            "model": "Honda City",
            "parking_slot": "P-12",
        },
    )
    assert veh.status_code == 200
    assert veh.json()["plate_no"] == "GJ01AB1234"
    veh_id = veh.json()["id"]

    # Duplicate plate rejected
    assert client.post(
        "/vehicles",
        headers=comm_headers,
        json={"houseno": "B202", "plate_no": "GJ01AB1234"},
    ).status_code == 400

    # Guard searches plate and finds A101 Sharma
    search = client.get("/vehicles?q=GJ01", headers=guard_headers).json()
    assert len(search) == 1
    assert search[0]["houseno"] == "A101"
    assert search[0]["familyname"] == "Sharma"

    # Guard cannot delete resident's vehicle; owner resident can
    assert client.delete(f"/vehicles/{veh_id}", headers=guard_headers).status_code == 403
    assert client.delete(f"/vehicles/{veh_id}", headers=res_headers).status_code == 200

    # Emergency contacts seeded + committee CRUD
    seeded = client.get("/contacts", headers=res_headers).json()
    assert len(seeded) >= 3
    assert client.post(
        "/contacts",
        headers=res_headers,
        json={"name": "Ramesh", "role_label": "Plumber", "phone": "9998887776"},
    ).status_code == 403

    added = client.post(
        "/contacts",
        headers=comm_headers,
        json={"name": "Ramesh", "role_label": "Plumber", "phone": "9998887776"},
    )
    assert added.status_code == 200
    cid = added.json()["id"]
    assert client.delete(f"/contacts/{cid}", headers=comm_headers).status_code == 200
