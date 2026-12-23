import csv
import io
import os
import sys

from fastapi.testclient import TestClient
import pytest

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main  # noqa: E402


@pytest.fixture()
def ctx(tmp_path, monkeypatch):
    test_db = str(tmp_path / "test_finance.db")
    monkeypatch.setattr(main, "DB_PATH", test_db)
    main.init_db()
    client = TestClient(main.app)

    sec_token = client.post(
        "/login",
        json={"houseno": "S001", "password": "secretary123"},
    ).json()["access_token"]
    sec_headers = {"Authorization": f"Bearer {sec_token}"}

    client.post(
        "/members",
        headers=sec_headers,
        json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
    )
    client.post(
        "/members",
        headers=sec_headers,
        json={"houseno": "B202", "familyname": "Patel", "password": "pass456"},
    )

    treasurer_token = client.post(
        "/login",
        json={"houseno": "T001", "password": "treasurer123"},
    ).json()["access_token"]
    comm_headers = {"Authorization": f"Bearer {treasurer_token}"}

    res_token = client.post(
        "/login",
        json={"houseno": "A101", "password": "pass123"},
    ).json()["access_token"]
    res_headers = {"Authorization": f"Bearer {res_token}"}

    return client, comm_headers, res_headers


def test_society_settings_rbac_and_update(ctx):
    client, comm_headers, res_headers = ctx

    # Resident can read society settings (needed for UPI ID)
    read_res = client.get("/settings", headers=res_headers)
    assert read_res.status_code == 200
    assert read_res.json()["society_name"] == "Griha Society"

    # Resident cannot mutate settings
    assert client.put(
        "/settings",
        headers=res_headers,
        json={"upi_id": "hacker@upi"},
    ).status_code == 403

    # Committee updates settings
    upd = client.put(
        "/settings",
        headers=comm_headers,
        json={
            "society_name": "Shanti Residency",
            "upi_id": "shantiresidency@okicici",
            "bank_name": "ICICI Bank",
            "account_number": "123456789012",
            "ifsc_code": "ICIC0001234",
            "default_monthly_fee": 2000,
        },
    )
    assert upd.status_code == 200
    body = upd.json()
    assert body["society_name"] == "Shanti Residency"
    assert body["upi_id"] == "shantiresidency@okicici"
    assert body["default_monthly_fee"] == 2000


def test_resident_submit_payment_and_committee_verification_and_csv_export(ctx):
    client, comm_headers, res_headers = ctx

    client.post(
        "/maintenance/bulk",
        headers=comm_headers,
        json={"month": "December", "year": "2026", "amount": 2000},
    )
    bills = client.get("/maintenance/A101", headers=res_headers).json()
    a101_bill_id = bills[0]["id"]

    # Resident cannot spoof payment submission for B202
    b_bill_id = client.get("/maintenance", headers=comm_headers).json()
    b_id = [b["id"] for b in b_bill_id if b["houseno"] == "B202"][0]
    assert client.post(
        f"/maintenance/{b_id}/submit-payment",
        headers=res_headers,
        json={"transaction_id": "UTR99999"},
    ).status_code == 403

    # Resident submits UTR for own bill -> status becomes Verifying
    sub = client.post(
        f"/maintenance/{a101_bill_id}/submit-payment",
        headers=res_headers,
        json={"transaction_id": "UTR482910", "payment_note": "Paid via GPay"},
    )
    assert sub.status_code == 200
    updated = client.get("/maintenance/A101", headers=res_headers).json()[0]
    assert updated["status"] == "Verifying"
    assert updated["transaction_id"] == "UTR482910"
    assert updated["payment_note"] == "Paid via GPay"

    # Committee approves -> status becomes Paid
    assert client.put(
        f"/maintenance/{a101_bill_id}",
        headers=comm_headers,
        json={"status": "Paid", "transaction_id": "UTR482910"},
    ).status_code == 200

    # Export CSV ledger
    csv_res = client.get("/maintenance/export.csv", headers=comm_headers)
    assert csv_res.status_code == 200
    assert "text/csv" in csv_res.headers["content-type"]
    rows = list(csv.reader(io.StringIO(csv_res.text)))
    assert rows[0][0] == "ID"
    assert len(rows) == 3  # header + A101 + B202


def test_expenses_and_finance_summary(ctx):
    client, comm_headers, res_headers = ctx

    client.post(
        "/maintenance",
        headers=comm_headers,
        json={"houseno": "A101", "month": "December", "year": "2026", "amount": 2500},
    )
    bill_id = client.get("/maintenance/A101", headers=comm_headers).json()[0]["id"]
    client.put(
        f"/maintenance/{bill_id}",
        headers=comm_headers,
        json={"status": "Paid", "transaction_id": "CASH01"},
    )

    # Resident blocked from expenses & summary
    assert client.get("/expenses", headers=res_headers).status_code == 403
    assert client.get("/finance/summary", headers=res_headers).status_code == 403

    # Record expenses
    assert client.post(
        "/expenses",
        headers=comm_headers,
        json={
            "title": "Watchman Salary",
            "category": "Security",
            "amount": 1000,
            "paid_to": "Ramesh Security",
        },
    ).status_code == 200
    assert client.post(
        "/expenses",
        headers=comm_headers,
        json={
            "title": "Lift Servicing",
            "category": "AMC",
            "amount": 400,
            "paid_to": "Otis",
        },
    ).status_code == 200

    summary = client.get("/finance/summary", headers=comm_headers).json()
    assert summary["total_collected"] == 2500.0
    assert summary["total_expenses"] == 1400.0
    assert summary["net_balance"] == 1100.0
    assert len(summary["expenses_by_category"]) == 2

    exp_id = client.get("/expenses", headers=comm_headers).json()[0]["id"]
    assert client.delete(f"/expenses/{exp_id}", headers=comm_headers).status_code == 200
    summary_after = client.get("/finance/summary", headers=comm_headers).json()
    assert summary_after["total_expenses"] == 1000.0
