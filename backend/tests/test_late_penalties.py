import os
import sys

from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main as backend_main  # noqa: E402


def _login(client, houseno: str, password: str) -> dict:
    r = client.post("/login", json={"houseno": houseno, "password": password})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def test_late_payment_billing_rules_penalties_and_waive(tmp_path, monkeypatch):
    db_file = str(tmp_path / "test_penalties.db")
    monkeypatch.setattr(backend_main, "DB_PATH", db_file)
    backend_main.init_db()
    client = TestClient(backend_main.app)

    sec_h = _login(client, "S001", "secretary123")
    treas_h = _login(client, "T001", "treasurer123")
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
    res_h = _login(client, "A101", "pass123")

    # Secretary cannot alter payment/penalty settings or trigger penalty runs
    assert (
        client.put("/settings", headers=sec_h, json={"due_day": 12}).status_code
        == 403
    )
    assert (
        client.post(
            "/maintenance/apply-penalties",
            headers=sec_h,
            json={"as_of_date": "2026-01-16"},
        ).status_code
        == 403
    )

    # Treasurer configures percent-based rule: due day 10, 5d grace, 10% late fee
    upd = client.put(
        "/settings",
        headers=treas_h,
        json={
            "due_day": 10,
            "grace_days": 5,
            "late_fee_type": "percent",
            "late_fee_value": 10,
            "auto_penalty_enabled": False,
        },
    )
    assert upd.status_code == 200, upd.text
    cfg = upd.json()
    assert cfg["due_day"] == 10
    assert cfg["grace_days"] == 5
    assert cfg["late_fee_type"] == "percent"
    assert cfg["late_fee_value"] == 10.0

    # Generate bulk bills for January 2026 -> due_date = 2026-01-10
    bulk = client.post(
        "/maintenance/bulk",
        headers=treas_h,
        json={"month": "January", "year": "2026", "amount": 2000},
    )
    assert bulk.status_code == 200, bulk.text
    assert bulk.json() == {
        "created": 2,
        "skipped": 0,
        "month": "January",
        "year": "2026",
    }

    # Mark B202 as Paid before overdue
    bills = client.get("/maintenance", headers=treas_h).json()
    assert bills[0]["due_date"] == "2026-01-10"
    b202_id = next(b["id"] for b in bills if b["houseno"] == "B202")
    a101_id = next(b["id"] for b in bills if b["houseno"] == "A101")
    client.put(f"/maintenance/{b202_id}", headers=treas_h, json={"status": "Paid"})

    # Within grace window (2026-01-15 <= Jan 10 + 5d) -> 0 penalties applied
    within_grace = client.post(
        "/maintenance/apply-penalties",
        headers=treas_h,
        json={"as_of_date": "2026-01-15"},
    )
    assert within_grace.status_code == 200
    assert within_grace.json()["updated"] == 0

    # Resident cannot run penalty batch
    assert (
        client.post(
            "/maintenance/apply-penalties",
            headers=res_h,
            json={"as_of_date": "2026-01-16"},
        ).status_code
        == 403
    )

    # Past grace window (2026-01-16) -> A101 gets 10% (200) added; B202 skipped because Paid
    past_grace = client.post(
        "/maintenance/apply-penalties",
        headers=treas_h,
        json={"as_of_date": "2026-01-16"},
    )
    assert past_grace.status_code == 200
    assert past_grace.json()["updated"] == 1
    assert past_grace.json()["total_penalty_added"] == 200.0

    # Re-running does not double-charge
    again = client.post(
        "/maintenance/apply-penalties",
        headers=treas_h,
        json={"as_of_date": "2026-01-20"},
    )
    assert again.json()["updated"] == 0

    a101_bill = client.get("/maintenance/A101", headers=res_h).json()[0]
    assert a101_bill["base_amount"] == 2000.0
    assert a101_bill["penalty_amount"] == 200.0
    assert a101_bill["amount"] == 2200.0
    assert a101_bill["due_date"] == "2026-01-10"

    # Waive penalty restores base amount
    assert (
        client.post(f"/maintenance/{a101_id}/waive-penalty", headers=res_h).status_code
        == 403
    )
    waive = client.post(f"/maintenance/{a101_id}/waive-penalty", headers=treas_h)
    assert waive.status_code == 200
    assert waive.json()["amount"] == 2000.0

    # Auto-penalty enabled mode accrues automatically on historical overdue bills
    client.put(
        "/settings",
        headers=treas_h,
        json={
            "late_fee_type": "flat",
            "late_fee_value": 150,
            "auto_penalty_enabled": True,
        },
    )
    refreshed = client.get("/maintenance/A101", headers=res_h).json()[0]
    assert refreshed["penalty_amount"] == 150.0
    assert refreshed["amount"] == 2150.0
