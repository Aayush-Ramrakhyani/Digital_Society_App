from contextlib import contextmanager
import os
import sqlite3
from typing import Optional

from fastapi import Depends, FastAPI, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field

from auth import (
    COMMITTEE_ROLES,
    create_access_token,
    decode_access_token,
    hash_password,
    is_bcrypt_hash,
    verify_password,
)

app = FastAPI(title="Digital Society API", version="2.1.0")

# Environment-driven CORS: explicit origins when configured, local dev regex otherwise.
_raw_cors = os.getenv("GRIHA_CORS_ORIGINS", "").strip()
if _raw_cors == "*":
    app.add_middleware(
        CORSMiddleware,
        allow_origins=["*"],
        allow_methods=["*"],
        allow_headers=["*"],
    )
elif _raw_cors:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=[o.strip() for o in _raw_cors.split(",") if o.strip()],
        allow_methods=["*"],
        allow_headers=["*"],
    )
else:
    app.add_middleware(
        CORSMiddleware,
        allow_origin_regex=r"^https?://(localhost|127\.0\.0\.1|10\.0\.2\.2)(:\d+)?$",
        allow_methods=["*"],
        allow_headers=["*"],
    )

DB_PATH = os.path.join(os.path.dirname(__file__), "society.db")
_bearer_scheme = HTTPBearer(auto_error=False)


def get_db() -> sqlite3.Connection:
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    return conn


@contextmanager
def db_session():
    """Yield a SQLite connection with foreign keys enabled and guaranteed close."""
    conn = get_db()
    try:
        yield conn
    finally:
        conn.close()


def init_db() -> None:
    with db_session() as conn:
        conn.executescript("""
            CREATE TABLE IF NOT EXISTS members (
                houseno              TEXT PRIMARY KEY,
                familyname           TEXT NOT NULL,
                totalmembers         INTEGER DEFAULT 0,
                password             TEXT NOT NULL,
                role                 TEXT DEFAULT 'member',
                must_change_password INTEGER DEFAULT 0
            );

            CREATE TABLE IF NOT EXISTS family_details (
                id        INTEGER PRIMARY KEY AUTOINCREMENT,
                houseno   TEXT NOT NULL,
                name      TEXT NOT NULL,
                contactno TEXT,
                age       TEXT,
                gender    TEXT,
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS complaints (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                houseno     TEXT NOT NULL,
                title       TEXT NOT NULL,
                description TEXT,
                date        TEXT NOT NULL,
                status      TEXT DEFAULT 'Pending',
                finish_date TEXT,
                action      TEXT,
                feedback    TEXT,
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS notices (
                id       INTEGER PRIMARY KEY AUTOINCREMENT,
                head     TEXT NOT NULL,
                content  TEXT NOT NULL,
                date     TEXT NOT NULL,
                issue_by TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS maintenance (
                id             INTEGER PRIMARY KEY AUTOINCREMENT,
                houseno        TEXT NOT NULL,
                month          TEXT NOT NULL,
                year           TEXT NOT NULL,
                amount         REAL DEFAULT 0,
                status         TEXT DEFAULT 'Pending',
                paid_date      TEXT,
                transaction_id TEXT,
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE
            );
        """)

        # Schema migration for existing databases
        cols = {
            r["name"]
            for r in conn.execute("PRAGMA table_info(members)").fetchall()
        }
        if "must_change_password" not in cols:
            conn.execute(
                "ALTER TABLE members ADD COLUMN must_change_password INTEGER DEFAULT 0"
            )

        # Transparently upgrade any pre-existing plaintext passwords to bcrypt hashes
        existing_rows = conn.execute(
            "SELECT houseno, password FROM members"
        ).fetchall()
        for row in existing_rows:
            if not is_bcrypt_hash(row["password"]):
                conn.execute(
                    "UPDATE members SET password = ? WHERE houseno = ?",
                    (hash_password(row["password"]), row["houseno"]),
                )

        # Seed default committee accounts (with hashed passwords) if absent
        seeds = [
            (
                "C001",
                "Chairman",
                "chairman",
                os.getenv("GRIHA_DEFAULT_CHAIRMAN_PW", "chairman123"),
            ),
            (
                "S001",
                "Secretary",
                "secretary",
                os.getenv("GRIHA_DEFAULT_SECRETARY_PW", "secretary123"),
            ),
            (
                "T001",
                "Treasurer",
                "treasurer",
                os.getenv("GRIHA_DEFAULT_TREASURER_PW", "treasurer123"),
            ),
        ]
        for houseno, name, role, default_pw in seeds:
            conn.execute(
                """
                INSERT OR IGNORE INTO members
                    (houseno, familyname, totalmembers, password, role, must_change_password)
                VALUES (?, ?, 1, ?, ?, 1)
                """,
                (houseno, name, hash_password(default_pw), role),
            )

        conn.commit()


init_db()


# ── Auth & RBAC Dependencies ───────────────────────────────────────────────────


def get_current_user(
    credentials: Optional[HTTPAuthorizationCredentials] = Depends(_bearer_scheme),
) -> dict:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Authentication required.",
        )

    payload = decode_access_token(credentials.credentials)
    houseno = str(payload["sub"])

    with db_session() as conn:
        row = conn.execute(
            """
            SELECT houseno, familyname, role, must_change_password
            FROM members
            WHERE UPPER(houseno) = UPPER(?)
            """,
            (houseno,),
        ).fetchone()

    if row is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="User account not found.",
        )
    return {
        "houseno": row["houseno"],
        "familyname": row["familyname"],
        "role": row["role"],
        "must_change_password": bool(row["must_change_password"]),
    }


def require_committee(user: dict = Depends(get_current_user)) -> dict:
    if user["role"] not in COMMITTEE_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Committee access required.",
        )
    return user


def require_self_or_committee(
    houseno: str,
    user: dict = Depends(get_current_user),
) -> dict:
    if user["role"] not in COMMITTEE_ROLES and user["houseno"].upper() != houseno.upper():
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You can only access your own household data.",
        )
    return user


# ── Pydantic Models ────────────────────────────────────────────────────────────


class LoginRequest(BaseModel):
    houseno: str
    password: str


class PasswordChangeRequest(BaseModel):
    current_password: str
    new_password: str = Field(min_length=6)


class MemberCreate(BaseModel):
    houseno: str
    familyname: str
    totalmembers: int = 0
    password: str = Field(min_length=4)
    role: str = "member"


class FamilyMemberCreate(BaseModel):
    houseno: str
    name: str
    contactno: str = ""
    age: str = ""
    gender: str = "Male"


class ComplaintCreate(BaseModel):
    houseno: str
    title: str
    description: str
    date: str
    status: str = "Pending"


class ComplaintUpdate(BaseModel):
    status: Optional[str] = None
    action: Optional[str] = None
    feedback: Optional[str] = None
    finish_date: Optional[str] = None


class NoticeCreate(BaseModel):
    head: str
    content: str
    date: str
    issue_by: str


class MaintenanceCreate(BaseModel):
    houseno: str
    month: str
    year: str
    amount: float


class MaintenanceUpdate(BaseModel):
    status: str
    paid_date: Optional[str] = None
    transaction_id: Optional[str] = None


# ── Public & Auth Routes ───────────────────────────────────────────────────────


@app.get("/")
def root():
    return {"message": "Digital Society API v2.1 is running"}


@app.post("/login")
def login(creds: LoginRequest):
    houseno = creds.houseno.strip().upper()
    password = creds.password.strip()
    if not houseno or not password:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="House number and password are required.",
        )

    with db_session() as conn:
        row = conn.execute(
            """
            SELECT houseno, familyname, password, role, must_change_password
            FROM members
            WHERE UPPER(houseno) = UPPER(?)
            """,
            (houseno,),
        ).fetchone()

    if row is None or not verify_password(password, row["password"]):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid house number or password.",
        )

    # Transparently upgrade legacy plaintext password on login if encountered
    if not is_bcrypt_hash(row["password"]):
        with db_session() as conn:
            conn.execute(
                "UPDATE members SET password = ? WHERE houseno = ?",
                (hash_password(password), row["houseno"]),
            )
            conn.commit()

    token = create_access_token(
        houseno=row["houseno"],
        role=row["role"],
        familyname=row["familyname"],
    )
    return {
        "access_token": token,
        "token_type": "bearer",
        "user": {
            "houseno": row["houseno"],
            "familyname": row["familyname"],
            "role": row["role"],
            "must_change_password": bool(row["must_change_password"]),
        },
    }


@app.get("/me")
def get_me(user: dict = Depends(get_current_user)):
    return user


@app.put("/auth/password")
def change_password(
    req: PasswordChangeRequest,
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        row = conn.execute(
            "SELECT houseno, password FROM members WHERE houseno = ?",
            (user["houseno"],),
        ).fetchone()
        if row is None or not verify_password(req.current_password, row["password"]):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Current password is incorrect.",
            )
        conn.execute(
            "UPDATE members SET password = ?, must_change_password = 0 WHERE houseno = ?",
            (hash_password(req.new_password), user["houseno"]),
        )
        conn.commit()
    return {"response": "password updated"}


# ── Members ────────────────────────────────────────────────────────────────────


@app.get("/members")
def get_members(_: dict = Depends(require_committee)):
    with db_session() as conn:
        rows = conn.execute(
            "SELECT houseno, familyname, role, must_change_password FROM members"
        ).fetchall()
    return [
        {
            "houseno": r["houseno"],
            "familyname": r["familyname"],
            "role": r["role"],
            "must_change_password": bool(r["must_change_password"]),
        }
        for r in rows
    ]


@app.post("/members")
def add_member(m: MemberCreate, _: dict = Depends(require_committee)):
    houseno = m.houseno.strip().upper()
    role = m.role if m.role in (COMMITTEE_ROLES | {"member"}) else "member"
    with db_session() as conn:
        try:
            conn.execute(
                """
                INSERT INTO members (houseno, familyname, totalmembers, password, role, must_change_password)
                VALUES (?, ?, ?, ?, ?, 0)
                """,
                (houseno, m.familyname.strip(), m.totalmembers, hash_password(m.password), role),
            )
            conn.commit()
            return {"response": "successfully added"}
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="House number already exists",
            ) from exc


@app.get("/all_details")
def get_all_details(_: dict = Depends(require_committee)):
    with db_session() as conn:
        rows = conn.execute("""
            SELECT m.houseno, m.familyname,
                   f.name, f.contactno, f.age, f.gender
            FROM members m
            LEFT JOIN family_details f ON m.houseno = f.houseno
            WHERE m.role = 'member'
            ORDER BY m.houseno
        """).fetchall()

    result: dict = {}
    for r in rows:
        r = dict(r)
        hn = r["houseno"]
        if hn not in result:
            result[hn] = {"houseno": hn, "familyname": r["familyname"], "family": []}
        if r["name"]:
            result[hn]["family"].append({
                "name": r["name"],
                "contactno": r["contactno"],
                "age": r["age"],
                "gender": r["gender"],
            })
    return list(result.values())


@app.get("/members/{houseno}/details")
def get_member_details(
    houseno: str,
    _: dict = Depends(require_self_or_committee),
):
    with db_session() as conn:
        member_row = conn.execute(
            "SELECT houseno, familyname FROM members WHERE UPPER(houseno) = UPPER(?)",
            (houseno,),
        ).fetchone()
        if member_row is None:
            raise HTTPException(status_code=404, detail="Household not found")

        fam_rows = conn.execute(
            """
            SELECT name, contactno, age, gender
            FROM family_details
            WHERE UPPER(houseno) = UPPER(?)
            ORDER BY id
            """,
            (houseno,),
        ).fetchall()

    return {
        "houseno": member_row["houseno"],
        "familyname": member_row["familyname"],
        "family": [dict(f) for f in fam_rows],
    }


@app.post("/family_members")
def add_family_member(
    f: FamilyMemberCreate,
    _: dict = Depends(require_committee),
):
    with db_session() as conn:
        try:
            conn.execute(
                """
                INSERT INTO family_details (houseno, name, contactno, age, gender)
                VALUES (?, ?, ?, ?, ?)
                """,
                (f.houseno.strip().upper(), f.name.strip(), f.contactno, f.age, f.gender),
            )
            conn.commit()
            return {"response": "successfully added"}
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Referenced house number does not exist",
            ) from exc


# ── Notices ────────────────────────────────────────────────────────────────────


@app.get("/notices")
def get_notices(_: dict = Depends(get_current_user)):
    with db_session() as conn:
        rows = conn.execute(
            "SELECT * FROM notices ORDER BY date DESC, id DESC"
        ).fetchall()
    return [dict(r) for r in rows]


@app.post("/notices")
def add_notice(n: NoticeCreate, _: dict = Depends(require_committee)):
    with db_session() as conn:
        conn.execute(
            "INSERT INTO notices (head, content, date, issue_by) VALUES (?, ?, ?, ?)",
            (n.head.strip(), n.content.strip(), n.date, n.issue_by.strip()),
        )
        conn.commit()
    return {"response": "successfully added"}


@app.delete("/notices/{notice_id}")
def delete_notice(notice_id: int, _: dict = Depends(require_committee)):
    with db_session() as conn:
        cur = conn.execute("DELETE FROM notices WHERE id = ?", (notice_id,))
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Notice not found")
    return {"response": "deleted"}


# ── Complaints ─────────────────────────────────────────────────────────────────


@app.get("/complaints")
def get_complaints(_: dict = Depends(require_committee)):
    with db_session() as conn:
        rows = conn.execute(
            "SELECT * FROM complaints ORDER BY date DESC, id DESC"
        ).fetchall()
    return [dict(r) for r in rows]


@app.get("/complaints/{houseno}")
def get_member_complaints(
    houseno: str,
    _: dict = Depends(require_self_or_committee),
):
    with db_session() as conn:
        rows = conn.execute(
            """
            SELECT * FROM complaints
            WHERE UPPER(houseno) = UPPER(?)
            ORDER BY date DESC, id DESC
            """,
            (houseno,),
        ).fetchall()
    return [dict(r) for r in rows]


@app.post("/complaints")
def add_complaint(
    c: ComplaintCreate,
    user: dict = Depends(get_current_user),
):
    target_house = c.houseno.strip().upper()
    if user["role"] not in COMMITTEE_ROLES and target_house != user["houseno"].upper():
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Residents can only file complaints for their own house.",
        )

    with db_session() as conn:
        try:
            conn.execute(
                """
                INSERT INTO complaints (houseno, title, description, date, status)
                VALUES (?, ?, ?, ?, ?)
                """,
                (target_house, c.title.strip(), c.description.strip(), c.date, c.status),
            )
            conn.commit()
            return {"response": "successfully added"}
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Referenced house number does not exist",
            ) from exc


@app.put("/complaints/{complaint_id}")
def update_complaint(
    complaint_id: int,
    u: ComplaintUpdate,
    _: dict = Depends(require_committee),
):
    with db_session() as conn:
        cur = conn.execute(
            """
            UPDATE complaints
            SET status      = COALESCE(?, status),
                action      = COALESCE(?, action),
                feedback    = COALESCE(?, feedback),
                finish_date = COALESCE(?, finish_date)
            WHERE id = ?
            """,
            (u.status, u.action, u.feedback, u.finish_date, complaint_id),
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Complaint not found")
    return {"response": "updated"}


# ── Maintenance ────────────────────────────────────────────────────────────────


@app.get("/maintenance")
def get_maintenance(_: dict = Depends(require_committee)):
    with db_session() as conn:
        rows = conn.execute("""
            SELECT ma.*, m.familyname
            FROM maintenance ma
            JOIN members m ON ma.houseno = m.houseno
            ORDER BY ma.year DESC, ma.month DESC
        """).fetchall()
    return [dict(r) for r in rows]


@app.get("/maintenance/{houseno}")
def get_member_maintenance(
    houseno: str,
    _: dict = Depends(require_self_or_committee),
):
    with db_session() as conn:
        rows = conn.execute(
            """
            SELECT * FROM maintenance
            WHERE UPPER(houseno) = UPPER(?)
            ORDER BY year DESC, month DESC
            """,
            (houseno,),
        ).fetchall()
    return [dict(r) for r in rows]


@app.post("/maintenance")
def add_maintenance(
    m: MaintenanceCreate,
    _: dict = Depends(require_committee),
):
    with db_session() as conn:
        try:
            conn.execute(
                "INSERT INTO maintenance (houseno, month, year, amount) VALUES (?, ?, ?, ?)",
                (m.houseno.strip().upper(), m.month, m.year, m.amount),
            )
            conn.commit()
            return {"response": "successfully added"}
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Referenced house number does not exist",
            ) from exc


@app.put("/maintenance/{maintenance_id}")
def update_maintenance(
    maintenance_id: int,
    u: MaintenanceUpdate,
    _: dict = Depends(require_committee),
):
    with db_session() as conn:
        cur = conn.execute(
            "UPDATE maintenance SET status=?, paid_date=?, transaction_id=? WHERE id=?",
            (u.status, u.paid_date, u.transaction_id, maintenance_id),
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Maintenance record not found")
    return {"response": "updated"}


# ── Stats (committee dashboard) ────────────────────────────────────────────────


@app.get("/stats")
def get_stats(_: dict = Depends(require_committee)):
    with db_session() as conn:
        total_members = conn.execute(
            "SELECT COUNT(*) FROM members WHERE role = 'member'"
        ).fetchone()[0]
        pending_complaints = conn.execute(
            "SELECT COUNT(*) FROM complaints WHERE status = 'Pending'"
        ).fetchone()[0]
        total_complaints = conn.execute(
            "SELECT COUNT(*) FROM complaints"
        ).fetchone()[0]
        total_notices = conn.execute(
            "SELECT COUNT(*) FROM notices"
        ).fetchone()[0]
        pending_maintenance = conn.execute(
            "SELECT COUNT(*) FROM maintenance WHERE status = 'Pending'"
        ).fetchone()[0]
    return {
        "total_members": total_members,
        "pending_complaints": pending_complaints,
        "total_complaints": total_complaints,
        "total_notices": total_notices,
        "pending_maintenance": pending_maintenance,
    }
