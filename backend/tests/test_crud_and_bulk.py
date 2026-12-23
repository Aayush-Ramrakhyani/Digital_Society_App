import os
import sys

from fastapi.testclient import TestClient
import pytest

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main  # noqa: E402


@pytest.fixture()
def ctx(tmp_path, monkeypatch):
    test_db = str(tmp_path / "test_crud.db")
    monkeypatch.setattr(main, "DB_PATH", test_db)
    main.init_db()
    client = TestClient(main.app)
    token = client.post(
        "/login",
        json={"houseno": "S001", "password": "secretary123"},
    ).json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}
    return client, headers


def test_maintenance_chronological_sorting_and_duplicate_prevention(ctx):
    client, headers = ctx
    treas_token = client.post(
        "/login",
        json={"houseno": "T001", "password": "treasurer123"},
    ).json()["access_token"]
    treas_h = {"Authorization": f"Bearer {treas_token}"}

    client.post(
        "/members",
        headers=headers,
        json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
    )

    # Secretary cannot create maintenance bills directly (Treasurer / Chairman only)
    assert client.post(
        "/maintenance",
        headers=headers,
        json={"houseno": "A101", "month": "January", "year": "2026", "amount": 1500},
    ).status_code == 403

    for m, y in [("January", "2026"), ("December", "2026"), ("September", "2026"), ("May", "2026"), ("December", "2025")]:
        res = client.post(
            "/maintenance",
            headers=treas_h,
            json={"houseno": "A101", "month": m, "year": y, "amount": 1500},
        )
        assert res.status_code == 200

    # Duplicate bill for same house + month + year is rejected
    dup = client.post(
        "/maintenance",
        headers=treas_h,
        json={"houseno": "A101", "month": "September", "year": "2026", "amount": 1500},
    )
    assert dup.status_code == 400
    assert "already exists" in dup.json()["detail"].lower()

    # Chronological descending order: Dec 2026 -> Sep 2026 -> May 2026 -> Jan 2026 -> Dec 2025
    records = client.get("/maintenance/A101", headers=treas_h).json()
    periods = [(r["month"], r["year"]) for r in records]
    assert periods == [
        ("December", "2026"),
        ("September", "2026"),
        ("May", "2026"),
        ("January", "2026"),
        ("December", "2025"),
    ]


def test_bulk_maintenance_endpoint_creates_and_skips_atomically(ctx):
    client, headers = ctx
    treas_token = client.post(
        "/login",
        json={"houseno": "T001", "password": "treasurer123"},
    ).json()["access_token"]
    treas_h = {"Authorization": f"Bearer {treas_token}"}

    for hn, name in [("A101", "Sharma"), ("A102", "Verma"), ("B201", "Patel")]:
        client.post(
            "/members",
            headers=headers,
            json={"houseno": hn, "familyname": name, "password": "pass123"},
        )

    # Pre-bill A102 for December 2026
    client.post(
        "/maintenance",
        headers=treas_h,
        json={"houseno": "A102", "month": "December", "year": "2026", "amount": 1500},
    )

    bulk_res = client.post(
        "/maintenance/bulk",
        headers=treas_h,
        json={"month": "December", "year": "2026", "amount": 1800},
    )
    assert bulk_res.status_code == 200
    assert bulk_res.json() == {
        "created": 2,
        "skipped": 1,
        "month": "December",
        "year": "2026",
    }

    # Verify deletion of a maintenance bill works for Treasurer
    all_bills = client.get("/maintenance", headers=treas_h).json()
    assert len(all_bills) == 3
    bill_id = all_bills[0]["id"]
    assert client.delete(f"/maintenance/{bill_id}", headers=treas_h).status_code == 200
    assert len(client.get("/maintenance", headers=treas_h).json()) == 2


def test_complaint_reopening_clears_finish_date(ctx):
    client, headers = ctx
    client.post(
        "/members",
        headers=headers,
        json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
    )
    client.post(
        "/complaints",
        headers=headers,
        json={"houseno": "A101", "title": "Lift noise", "description": "Rattling"},
    )
    cid = client.get("/complaints", headers=headers).json()[0]["id"]

    # Resolve complaint -> finish_date stamped server-side
    client.put(
        f"/complaints/{cid}",
        headers=headers,
        json={"status": "Resolved", "action": "Greased rails"},
    )
    resolved = client.get("/complaints/A101", headers=headers).json()[0]
    assert resolved["status"] == "Resolved"
    assert resolved["finish_date"] is not None

    # Reopen to In Progress -> finish_date must be cleared to None
    client.put(
        f"/complaints/{cid}",
        headers=headers,
        json={"status": "In Progress", "finish_date": None},
    )
    reopened = client.get("/complaints/A101", headers=headers).json()[0]
    assert reopened["status"] == "In Progress"
    assert reopened["finish_date"] is None


def test_member_and_family_crud_syncs_totalmembers_and_cascade(ctx):
    client, headers = ctx
    client.post(
        "/members",
        headers=headers,
        json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
    )
    client.post(
        "/family_members",
        headers=headers,
        json={"houseno": "A101", "name": "Rohan", "contactno": "9999999999", "age": "34", "gender": "Male"},
    )
    client.post(
        "/family_members",
        headers=headers,
        json={"houseno": "A101", "name": "Meera", "contactno": "8888888888", "age": "31", "gender": "Female"},
    )

    members = {m["houseno"]: m for m in client.get("/members", headers=headers).json()}
    assert members["A101"]["totalmembers"] == 2

    details = client.get("/members/A101/details", headers=headers).json()
    rohan_id = details["family"][0]["id"]

    # Update family member
    assert client.put(
        f"/family_members/{rohan_id}",
        headers=headers,
        json={"name": "Rohan Sharma", "age": "35"},
    ).status_code == 200
    updated_details = client.get("/members/A101/details", headers=headers).json()
    assert updated_details["family"][0]["name"] == "Rohan Sharma"

    # Delete family member -> totalmembers drops to 1
    assert client.delete(f"/family_members/{rohan_id}", headers=headers).status_code == 200
    members_after = {m["houseno"]: m for m in client.get("/members", headers=headers).json()}
    assert members_after["A101"]["totalmembers"] == 1

    # Update household name and cascade delete household
    assert client.put(
        "/members/A101",
        headers=headers,
        json={"familyname": "Sharma Household"},
    ).status_code == 200
    assert client.delete("/members/A101", headers=headers).status_code == 200
    assert client.get("/members/A101/details", headers=headers).status_code == 404


def test_notice_edit_and_pagination(ctx):
    client, headers = ctx
    for i in range(5):
        client.post(
            "/notices",
            headers=headers,
            json={"head": f"Notice {i}", "content": f"Body {i}", "issue_by": "Secretary"},
        )

    page = client.get("/notices?limit=2&offset=1", headers=headers).json()
    assert len(page) == 2
    assert page[0]["head"] == "Notice 3"

    nid = page[0]["id"]
    assert client.put(
        f"/notices/{nid}",
        headers=headers,
        json={"head": "Notice 3 Updated"},
    ).status_code == 200
    all_notices = client.get("/notices", headers=headers).json()
    assert any(n["head"] == "Notice 3 Updated" for n in all_notices)
