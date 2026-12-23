import os
import sqlite3
import sys

from fastapi.testclient import TestClient
import pytest

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main  # noqa: E402


@pytest.fixture()
def ctx(tmp_path, monkeypatch):
    test_db = str(tmp_path / "test_community.db")
    monkeypatch.setattr(main, "DB_PATH", test_db)
    monkeypatch.setattr(main, "UPLOAD_DIR", str(tmp_path / "uploads"))
    monkeypatch.setattr(main, "BACKUP_DIR", str(tmp_path / "backups"))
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

    return client, comm_headers, res_headers


def test_complaint_photo_upload_and_serving(ctx):
    client, comm_headers, res_headers = ctx

    created = client.post(
        "/complaints",
        headers=res_headers,
        json={"houseno": "A101", "title": "Pipe leak", "description": "Basement"},
    )
    assert created.status_code == 200
    cid = created.json()["id"]

    # Invalid file extension rejected
    bad_ext = client.post(
        f"/complaints/{cid}/photo",
        headers=res_headers,
        files={"file": ("script.txt", b"hello", "text/plain")},
    )
    assert bad_ext.status_code == 400

    # Valid PNG upload succeeds and serves via /uploads/...
    png_bytes = b"\x89PNG\r\n\x1a\n" + b"\x00" * 32
    up = client.post(
        f"/complaints/{cid}/photo",
        headers=res_headers,
        files={"file": ("leak.png", png_bytes, "image/png")},
    )
    assert up.status_code == 200
    photo_url = up.json()["photo_url"]
    assert photo_url.startswith("/uploads/")

    fetched = client.get(photo_url)
    assert fetched.status_code == 200
    assert fetched.content == png_bytes

    complaints = client.get("/complaints/A101", headers=res_headers).json()
    assert complaints[0]["photo_url"] == photo_url


def test_polls_enforce_single_vote_per_household_and_close(ctx):
    client, comm_headers, res_headers = ctx

    # Resident cannot create poll
    assert client.post(
        "/polls",
        headers=res_headers,
        json={"question": "Solar panels?", "options": ["Yes", "No"]},
    ).status_code == 403

    poll = client.post(
        "/polls",
        headers=comm_headers,
        json={"question": "Install rooftop solar?", "options": ["Approve", "Defer"]},
    )
    assert poll.status_code == 200
    pid = poll.json()["id"]

    # Resident votes once
    assert client.post(
        f"/polls/{pid}/vote",
        headers=res_headers,
        json={"option_index": 0},
    ).status_code == 200

    # Second vote from same household rejected
    dup_vote = client.post(
        f"/polls/{pid}/vote",
        headers=res_headers,
        json={"option_index": 1},
    )
    assert dup_vote.status_code == 400

    polls = client.get("/polls", headers=res_headers).json()
    assert polls[0]["counts"] == [1, 0]
    assert polls[0]["my_vote"] == 0

    # Close poll
    assert client.put(f"/polls/{pid}/close", headers=comm_headers).status_code == 200
    assert client.get("/polls", headers=res_headers).json()[0]["is_closed"] is True


def test_amenity_booking_prevents_conflicts(ctx):
    client, comm_headers, res_headers = ctx

    amenities = client.get("/amenities", headers=res_headers).json()
    assert len(amenities) >= 2
    clubhouse_id = amenities[0]["id"]

    # Resident books Morning slot
    b1 = client.post(
        "/bookings",
        headers=res_headers,
        json={
            "amenity_id": clubhouse_id,
            "booking_date": "2026-12-28",
            "time_slot": "Morning (9 AM - 12 PM)",
            "purpose": "Birthday",
        },
    )
    assert b1.status_code == 200
    bid = b1.json()["id"]

    # Another user trying same amenity + date + slot gets 409 Conflict
    b_conflict = client.post(
        "/bookings",
        headers=comm_headers,
        json={
            "amenity_id": clubhouse_id,
            "booking_date": "2026-12-28",
            "time_slot": "Morning (9 AM - 12 PM)",
            "purpose": "AGM",
        },
    )
    assert b_conflict.status_code == 409

    # Resident cancels own booking -> slot opens up
    assert client.delete(f"/bookings/{bid}", headers=res_headers).status_code == 200


def test_multi_society_isolation_and_sqlite_backup(ctx, tmp_path):
    client, comm_headers, _ = ctx

    # Secretary cannot create societies or run backups (Chairman only)
    assert client.post(
        "/societies",
        headers=comm_headers,
        json={"id": "SKYLINE", "name": "Skyline Towers", "city": "Ahmedabad"},
    ).status_code == 403
    assert client.post("/admin/backup", headers=comm_headers).status_code == 403

    chair_token = client.post(
        "/login",
        json={"houseno": "C001", "password": "chairman123"},
    ).json()["access_token"]
    chair_headers = {"Authorization": f"Bearer {chair_token}"}

    # Chairman creates second society and a member in it
    assert client.post(
        "/societies",
        headers=chair_headers,
        json={"id": "SKYLINE", "name": "Skyline Towers", "city": "Ahmedabad"},
    ).status_code == 200

    assert client.post(
        "/members",
        headers=chair_headers,
        json={
            "houseno": "X101",
            "familyname": "Kapoor",
            "password": "skyline123",
            "role": "member",
            "society_id": "SKYLINE",
        },
    ).status_code == 200

    # Post notice in DEFAULT society
    client.post(
        "/notices",
        headers=comm_headers,
        json={"head": "Default Only", "content": "Hidden from Skyline", "issue_by": "Secretary"},
    )

    # SKYLINE resident should not see DEFAULT notices
    sky_token = client.post(
        "/login",
        json={"houseno": "X101", "password": "skyline123", "society_id": "SKYLINE"},
    ).json()["access_token"]
    sky_headers = {"Authorization": f"Bearer {sky_token}"}

    sky_notices = client.get("/notices", headers=sky_headers).json()
    assert all(n["head"] != "Default Only" for n in sky_notices)

    # Backup creates a valid readable SQLite snapshot for Chairman
    backup_res = client.post("/admin/backup", headers=chair_headers)
    assert backup_res.status_code == 200
    b_info = backup_res.json()
    assert b_info["size_bytes"] > 0
    backup_file = tmp_path / "backups" / b_info["filename"]
    assert backup_file.is_file()
    verify_conn = sqlite3.connect(str(backup_file))
    assert verify_conn.execute("SELECT COUNT(*) FROM societies").fetchone()[0] >= 2
    verify_conn.close()
