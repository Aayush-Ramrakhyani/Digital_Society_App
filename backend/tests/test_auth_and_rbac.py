import os
import sqlite3
import sys

from fastapi.testclient import TestClient
import pytest

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import auth  # noqa: E402
import main  # noqa: E402


@pytest.fixture()
def client(tmp_path, monkeypatch):
    test_db = str(tmp_path / "test_society.db")
    monkeypatch.setattr(main, "DB_PATH", test_db)
    main.init_db()
    return TestClient(main.app)


def _login(client: TestClient, houseno: str, password: str):
    return client.post("/login", json={"houseno": houseno, "password": password})


def _auth_header(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


def test_passwords_are_hashed_and_never_returned(client: TestClient):
    # Verify raw DB stores bcrypt hashes, not plaintext
    with main.db_session() as conn:
        rows = conn.execute("SELECT houseno, password FROM members").fetchall()
        assert {r["houseno"] for r in rows} >= {"C001", "S001", "T001", "G001"}
        for r in rows:
            assert auth.is_bcrypt_hash(r["password"])

    res = _login(client, "c001", "chairman123")
    assert res.status_code == 200
    body = res.json()
    assert "access_token" in body
    assert body["user"]["houseno"] == "C001"
    assert body["user"]["role"] == "chairman"
    assert body["user"]["must_change_password"] is True
    assert "password" not in body["user"]

    members_res = client.get("/members", headers=_auth_header(body["access_token"]))
    assert members_res.status_code == 200
    for m in members_res.json():
        assert "password" not in m


def test_unauthenticated_requests_are_rejected(client: TestClient):
    assert client.get("/notices").status_code == 401
    assert client.get("/members").status_code == 401
    assert client.get("/stats").status_code == 401
    assert client.post("/notices", json={
        "head": "Test",
        "content": "Body",
        "date": "2026-12-22",
        "issue_by": "Chairman",
    }).status_code == 401


def test_invalid_login_returns_401(client: TestClient):
    res = _login(client, "C001", "wrong-password")
    assert res.status_code == 401


def test_rbac_restricts_resident_to_own_household_and_read_notices(client: TestClient):
    comm_token = _login(client, "S001", "secretary123").json()["access_token"]

    # Committee creates two households
    assert client.post(
        "/members",
        headers=_auth_header(comm_token),
        json={"houseno": "A101", "familyname": "Sharma", "totalmembers": 0, "password": "pass123"},
    ).status_code == 200
    assert client.post(
        "/members",
        headers=_auth_header(comm_token),
        json={"houseno": "B202", "familyname": "Patel", "totalmembers": 0, "password": "pass456"},
    ).status_code == 200

    # Committee posts a notice
    assert client.post(
        "/notices",
        headers=_auth_header(comm_token),
        json={"head": "Meeting", "content": "Sunday 10am", "date": "2026-12-22", "issue_by": "Secretary"},
    ).status_code == 200

    res_token = _login(client, "A101", "pass123").json()["access_token"]

    # Resident can read notices, own profile details, and file own complaint
    assert client.get("/notices", headers=_auth_header(res_token)).status_code == 200
    assert client.get("/members/A101/details", headers=_auth_header(res_token)).status_code == 200
    assert client.post(
        "/complaints",
        headers=_auth_header(res_token),
        json={"houseno": "A101", "title": "Tap leak", "description": "Kitchen tap", "date": "2026-12-22"},
    ).status_code == 200

    # Resident cannot access committee-only endpoints
    assert client.get("/members", headers=_auth_header(res_token)).status_code == 403
    assert client.get("/all_details", headers=_auth_header(res_token)).status_code == 403
    assert client.get("/complaints", headers=_auth_header(res_token)).status_code == 403
    assert client.get("/maintenance", headers=_auth_header(res_token)).status_code == 403
    assert client.get("/stats", headers=_auth_header(res_token)).status_code == 403
    assert client.delete("/notices/1", headers=_auth_header(res_token)).status_code == 403

    # Resident cannot access or spoof another household
    assert client.get("/members/B202/details", headers=_auth_header(res_token)).status_code == 403
    assert client.get("/complaints/B202", headers=_auth_header(res_token)).status_code == 403
    assert client.get("/maintenance/B202", headers=_auth_header(res_token)).status_code == 403
    assert client.post(
        "/complaints",
        headers=_auth_header(res_token),
        json={"houseno": "B202", "title": "Spoof", "description": "Nope", "date": "2026-12-22"},
    ).status_code == 403


def test_change_password_and_foreign_key_enforcement(client: TestClient):
    token = _login(client, "T001", "treasurer123").json()["access_token"]

    # Wrong current password rejected
    bad_pw = client.put(
        "/auth/password",
        headers=_auth_header(token),
        json={"current_password": "wrong", "new_password": "newstrong99"},
    )
    assert bad_pw.status_code == 400

    # Valid change succeeds and clears must_change_password
    good_pw = client.put(
        "/auth/password",
        headers=_auth_header(token),
        json={"current_password": "treasurer123", "new_password": "newstrong99"},
    )
    assert good_pw.status_code == 200
    assert _login(client, "T001", "treasurer123").status_code == 401
    new_login = _login(client, "T001", "newstrong99")
    assert new_login.status_code == 200
    assert new_login.json()["user"]["must_change_password"] is False

    # SQLite foreign key rejects inserting maintenance for unknown house
    orphan = client.post(
        "/maintenance",
        headers=_auth_header(new_login.json()["access_token"]),
        json={"houseno": "Z999", "month": "December", "year": "2026", "amount": 1500},
    )
    assert orphan.status_code == 400

    # Confirm PRAGMA foreign_keys is active
    with main.db_session() as conn:
        assert conn.execute("PRAGMA foreign_keys").fetchone()[0] == 1


def test_legacy_plaintext_password_migrates_on_init_db(tmp_path, monkeypatch):
    legacy_db = str(tmp_path / "legacy.db")
    conn = sqlite3.connect(legacy_db)
    conn.execute("""
        CREATE TABLE members (
            houseno TEXT PRIMARY KEY,
            familyname TEXT NOT NULL,
            totalmembers INTEGER DEFAULT 0,
            password TEXT NOT NULL,
            role TEXT DEFAULT 'member'
        )
    """)
    conn.execute(
        "INSERT INTO members VALUES ('A105', 'Desai', 2, 'legacyplain', 'member')"
    )
    conn.commit()
    conn.close()

    monkeypatch.setattr(main, "DB_PATH", legacy_db)
    main.init_db()

    with main.db_session() as check_conn:
        pw = check_conn.execute(
            "SELECT password FROM members WHERE houseno = 'A105'"
        ).fetchone()["password"]
        assert auth.is_bcrypt_hash(pw)

    client = TestClient(main.app)
    res = _login(client, "A105", "legacyplain")
    assert res.status_code == 200
    assert res.json()["user"]["familyname"] == "Desai"
