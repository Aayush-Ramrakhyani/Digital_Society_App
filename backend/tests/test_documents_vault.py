import os
import sys

from fastapi.testclient import TestClient

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

import main as backend_main  # noqa: E402


def _login(client, houseno: str, password: str) -> dict:
    r = client.post("/login", json={"houseno": houseno, "password": password})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def test_document_vault_upload_filter_download_and_rbac(tmp_path, monkeypatch):
    db_file = str(tmp_path / "test_docs.db")
    upload_dir = str(tmp_path / "uploads")
    monkeypatch.setattr(backend_main, "DB_PATH", db_file)
    monkeypatch.setattr(backend_main, "UPLOAD_DIR", upload_dir)
    backend_main.init_db()
    client = TestClient(backend_main.app)

    sec_h = _login(client, "S001", "secretary123")
    client.post(
        "/members",
        headers=sec_h,
        json={"houseno": "A101", "familyname": "Sharma", "password": "pass123"},
    )
    res_h = _login(client, "A101", "pass123")

    # Residents cannot upload documents
    r_forbidden = client.post(
        "/documents",
        headers=res_h,
        data={"title": "Fake Rule", "category": "Bylaws"},
        files={"file": ("rule.pdf", b"%PDF-1.4 fake", "application/pdf")},
    )
    assert r_forbidden.status_code == 403

    # Unsupported extension rejected
    r_bad = client.post(
        "/documents",
        headers=sec_h,
        data={"title": "Script", "category": "Bylaws"},
        files={"file": ("bad.exe", b"MZ", "application/octet-stream")},
    )
    assert r_bad.status_code == 400

    # Committee uploads Bylaws PDF & AGM Minutes TXT
    r1 = client.post(
        "/documents",
        headers=sec_h,
        data={
            "title": "Society Model Bylaws 2026",
            "category": "Bylaws",
            "description": "Approved cooperative housing bylaws",
        },
        files={"file": ("bylaws_2026.pdf", b"%PDF-1.4 bylaws body", "application/pdf")},
    )
    assert r1.status_code == 200, r1.text
    doc1 = r1.json()
    assert doc1["title"] == "Society Model Bylaws 2026"
    assert doc1["category"] == "Bylaws"
    assert doc1["file_name"] == "bylaws_2026.pdf"
    assert doc1["file_url"].startswith("/uploads/doc_")

    r2 = client.post(
        "/documents",
        headers=sec_h,
        data={
            "title": "Annual General Meeting Notes",
            "category": "AGM Minutes",
            "description": "Solar panel vote summary",
        },
        files={"file": ("agm_minutes.txt", b"AGM approved solar", "text/plain")},
    )
    assert r2.status_code == 200, r2.text
    doc2 = r2.json()

    # Resident can list all or filter by category and download the uploaded file
    all_docs = client.get("/documents", headers=res_h).json()
    assert len(all_docs) == 2
    assert all_docs[0]["id"] == doc2["id"]  # newest first

    bylaws_only = client.get(
        "/documents?category=Bylaws", headers=res_h
    ).json()
    assert len(bylaws_only) == 1
    assert bylaws_only[0]["id"] == doc1["id"]

    file_res = client.get(doc1["file_url"])
    assert file_res.status_code == 200
    assert file_res.content == b"%PDF-1.4 bylaws body"

    # Resident cannot delete; committee deletes cleanly along with file on disk
    assert client.delete(f"/documents/{doc1['id']}", headers=res_h).status_code == 403
    assert client.delete(f"/documents/{doc1['id']}", headers=sec_h).status_code == 200
    assert client.get(doc1["file_url"]).status_code == 404
