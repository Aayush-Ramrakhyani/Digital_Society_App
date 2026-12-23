import os
import sys

from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main as backend_main  # noqa: E402


def _login(client, houseno: str, password: str) -> dict:
    r = client.post("/login", json={"houseno": houseno, "password": password})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def test_five_committee_roles_separation_of_duties_and_approvals(
    tmp_path, monkeypatch
):
    db_file = str(tmp_path / "test_rbac_matrix.db")
    monkeypatch.setattr(backend_main, "DB_PATH", db_file)
    monkeypatch.setattr(backend_main, "UPLOAD_DIR", str(tmp_path / "uploads"))
    monkeypatch.setattr(backend_main, "BACKUP_DIR", str(tmp_path / "backups"))
    backend_main.init_db()
    client = TestClient(backend_main.app)

    chair_h = _login(client, "C001", "chairman123")
    sec_h = _login(client, "S001", "secretary123")
    treas_h = _login(client, "T001", "treasurer123")
    jsec_h = _login(client, "J001", "jointsec123")
    fac_h = _login(client, "F001", "facility123")

    # Chairman and Secretary can add resident A101; Treasurer, Joint Sec & Facility cannot
    assert (
        client.post(
            "/members",
            headers=treas_h,
            json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/members",
            headers=jsec_h,
            json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/members",
            headers=fac_h,
            json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/members",
            headers=sec_h,
            json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
        ).status_code
        == 200
    )

    # Only Chairman can assign committee roles (Secretary cannot promote A101 to treasurer)
    assert (
        client.put(
            "/members/A101",
            headers=sec_h,
            json={"role": "treasurer"},
        ).status_code
        == 403
    )
    assert (
        client.put(
            "/members/A101",
            headers=chair_h,
            json={"role": "facility"},
        ).status_code
        == 200
    )
    assert (
        client.put(
            "/members/A101",
            headers=chair_h,
            json={"role": "member"},
        ).status_code
        == 200
    )

    # Treasurer owns Expenses / CSV / Finance; Secretary & Facility get 403
    assert (
        client.post(
            "/expenses",
            headers=sec_h,
            json={"title": "Generator Diesel", "category": "Utility", "amount": 5000},
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/expenses",
            headers=treas_h,
            json={"title": "Generator Diesel", "category": "Utility", "amount": 5000},
        ).status_code
        == 200
    )
    assert client.get("/maintenance/export.csv", headers=jsec_h).status_code == 403
    assert client.get("/maintenance/export.csv", headers=treas_h).status_code == 200

    # Notices: Secretary & Joint Secretary allowed; Treasurer & Facility blocked
    assert (
        client.post(
            "/notices",
            headers=treas_h,
            json={"head": "FY Audit", "content": "Details", "issue_by": "Treasurer"},
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/notices",
            headers=fac_h,
            json={"head": "Lift Shutdown", "content": "Details", "issue_by": "Facility"},
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/notices",
            headers=jsec_h,
            json={"head": "Cultural Night", "content": "Clubhouse 7PM", "issue_by": "Joint Sec"},
        ).status_code
        == 200
    )

    # Document Vault: Treasurer can upload Audit Reports, blocked from Bylaws
    assert (
        client.post(
            "/documents",
            headers=treas_h,
            data={"title": "Modified Bylaws", "category": "Bylaws"},
            files={"file": ("bylaws.txt", b"bylaws", "text/plain")},
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/documents",
            headers=treas_h,
            data={"title": "FY26 Audit Statement", "category": "Audit Reports"},
            files={"file": ("audit.txt", b"audited", "text/plain")},
        ).status_code
        == 200
    )
    assert (
        client.post(
            "/documents",
            headers=fac_h,
            data={"title": "Policy", "category": "Circulars"},
            files={"file": ("pol.txt", b"text", "text/plain")},
        ).status_code
        == 403
    )

    # Facility Head can manage Assets & Contacts & Complaints, blocked from Polls
    assert (
        client.post(
            "/assets",
            headers=fac_h,
            json={"name": "Main Fire Pump", "vendor_name": "Grundfos", "amc_end": "2027-06-30"},
        ).status_code
        == 200
    )
    assert (
        client.post(
            "/assets",
            headers=jsec_h,
            json={"name": "Gate Boom", "vendor_name": "FAAC", "amc_end": "2027-06-30"},
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/contacts",
            headers=fac_h,
            json={"name": "Lift 24x7 Tech", "role_label": "Lift Helpline", "phone": "9988112233"},
        ).status_code
        == 200
    )
    assert (
        client.post(
            "/polls",
            headers=fac_h,
            json={"question": "Parking fee?", "options": ["Yes", "No"]},
        ).status_code
        == 403
    )

    # Chairman retains full approval & executive control over all actions
    assert (
        client.post(
            "/societies",
            headers=treas_h,
            json={"id": "NORTH", "name": "North Wing", "city": "Surat"},
        ).status_code
        == 403
    )
    assert (
        client.post(
            "/societies",
            headers=chair_h,
            json={"id": "NORTH", "name": "North Wing", "city": "Surat"},
        ).status_code
        == 200
    )
    assert client.post("/admin/backup", headers=chair_h).status_code == 200
