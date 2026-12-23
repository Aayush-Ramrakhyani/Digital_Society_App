import calendar
from contextlib import contextmanager
import csv
from datetime import datetime, timedelta
import io
import json
import os
import secrets
import sqlite3
from typing import List, Optional
import uuid

from fastapi import Depends, FastAPI, File, Form, HTTPException, Query, UploadFile, status
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, Response
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field

from auth import (
    ADMIN_ROLES,
    ALL_ROLES,
    ASSET_ROLES,
    CHAIRMAN_ROLES,
    COMMITTEE_ROLES,
    CONTACTS_ROLES,
    FINANCE_ROLES,
    GOVERNANCE_ROLES,
    GUARD_ROLES,
    OPERATIONS_ROLES,
    create_access_token,
    decode_access_token,
    hash_password,
    is_bcrypt_hash,
    verify_password,
)

app = FastAPI(title="Digital Society API", version="2.2.0")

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
UPLOAD_DIR = os.path.join(os.path.dirname(__file__), "uploads")
BACKUP_DIR = os.path.join(os.path.dirname(__file__), "backups")
ALLOWED_PHOTO_EXTS = {".png", ".jpg", ".jpeg", ".webp"}
MAX_PHOTO_BYTES = 5 * 1024 * 1024
ALLOWED_DOC_EXTS = {".pdf", ".png", ".jpg", ".jpeg", ".webp", ".txt", ".doc", ".docx"}
MAX_DOC_BYTES = 10 * 1024 * 1024
_bearer_scheme = HTTPBearer(auto_error=False)

MONTH_NAMES = [
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December",
]
MONTH_MAP = {name.lower(): idx for idx, name in enumerate(MONTH_NAMES, start=1)}
ALLOWED_COMPLAINT_STATUSES = {"Pending", "In Progress", "Resolved"}
PRIORITY_SLA_DAYS = {"Low": 10, "Medium": 5, "High": 2, "Urgent": 1}


def _resolve_month(month: str) -> tuple[str, int]:
    cleaned = month.strip().lower()
    if cleaned not in MONTH_MAP:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid month '{month}'. Expected full month name.",
        )
    num = MONTH_MAP[cleaned]
    return MONTH_NAMES[num - 1], num


def _today_iso() -> str:
    return datetime.now().strftime("%Y-%m-%d")


def _now_stamp() -> str:
    return datetime.now().strftime("%Y-%m-%d %H:%M")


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


def _sync_total_members(conn: sqlite3.Connection, houseno: str) -> None:
    count = conn.execute(
        "SELECT COUNT(*) FROM family_details WHERE UPPER(houseno) = UPPER(?)",
        (houseno,),
    ).fetchone()[0]
    conn.execute(
        "UPDATE members SET totalmembers = ? WHERE UPPER(houseno) = UPPER(?)",
        (count, houseno),
    )


def init_db() -> None:
    with db_session() as conn:
        conn.executescript("""
            CREATE TABLE IF NOT EXISTS societies (
                id         TEXT PRIMARY KEY,
                name       TEXT NOT NULL,
                city       TEXT DEFAULT '',
                created_at TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS members (
                houseno              TEXT PRIMARY KEY,
                familyname           TEXT NOT NULL,
                totalmembers         INTEGER DEFAULT 0,
                password             TEXT NOT NULL,
                role                 TEXT DEFAULT 'member',
                must_change_password INTEGER DEFAULT 0,
                society_id           TEXT NOT NULL DEFAULT 'DEFAULT'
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
                id              INTEGER PRIMARY KEY AUTOINCREMENT,
                houseno         TEXT NOT NULL,
                title           TEXT NOT NULL,
                description     TEXT,
                date            TEXT NOT NULL,
                status          TEXT DEFAULT 'Pending',
                finish_date     TEXT,
                action          TEXT,
                feedback        TEXT,
                photo_url       TEXT,
                priority        TEXT NOT NULL DEFAULT 'Medium',
                sla_due_date    TEXT,
                escalated       INTEGER DEFAULT 0,
                escalated_at    TEXT,
                escalation_note TEXT DEFAULT '',
                resident_rating INTEGER,
                resident_review TEXT DEFAULT '',
                society_id      TEXT NOT NULL DEFAULT 'DEFAULT',
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS notices (
                id         INTEGER PRIMARY KEY AUTOINCREMENT,
                head       TEXT NOT NULL,
                content    TEXT NOT NULL,
                date       TEXT NOT NULL,
                issue_by   TEXT NOT NULL,
                society_id TEXT NOT NULL DEFAULT 'DEFAULT'
            );

            CREATE TABLE IF NOT EXISTS maintenance (
                id                 INTEGER PRIMARY KEY AUTOINCREMENT,
                houseno            TEXT NOT NULL,
                month              TEXT NOT NULL,
                month_num          INTEGER DEFAULT 0,
                year               TEXT NOT NULL,
                amount             REAL DEFAULT 0,
                base_amount        REAL DEFAULT 0,
                penalty_amount     REAL DEFAULT 0,
                due_date           TEXT,
                penalty_applied_at TEXT,
                status             TEXT DEFAULT 'Pending',
                paid_date          TEXT,
                transaction_id     TEXT,
                payment_note       TEXT,
                society_id         TEXT NOT NULL DEFAULT 'DEFAULT',
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS society_settings (
                id                   INTEGER PRIMARY KEY CHECK (id = 1),
                society_name         TEXT NOT NULL DEFAULT 'Griha Society',
                upi_id               TEXT NOT NULL DEFAULT 'societyupi@okaxis',
                bank_name            TEXT DEFAULT '',
                account_number       TEXT DEFAULT '',
                ifsc_code            TEXT DEFAULT '',
                default_monthly_fee  REAL DEFAULT 1500,
                due_day              INTEGER NOT NULL DEFAULT 10,
                grace_days           INTEGER NOT NULL DEFAULT 5,
                late_fee_type        TEXT NOT NULL DEFAULT 'flat',
                late_fee_value       REAL NOT NULL DEFAULT 100,
                auto_penalty_enabled INTEGER NOT NULL DEFAULT 0
            );

            CREATE TABLE IF NOT EXISTS expenses (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                title       TEXT NOT NULL,
                category    TEXT NOT NULL DEFAULT 'Other',
                amount      REAL NOT NULL,
                date        TEXT NOT NULL,
                paid_to     TEXT DEFAULT '',
                notes       TEXT DEFAULT '',
                recorded_by TEXT NOT NULL,
                society_id  TEXT NOT NULL DEFAULT 'DEFAULT'
            );

            CREATE TABLE IF NOT EXISTS visitors (
                id           INTEGER PRIMARY KEY AUTOINCREMENT,
                houseno      TEXT NOT NULL,
                visitor_name TEXT NOT NULL,
                phone        TEXT DEFAULT '',
                purpose      TEXT NOT NULL DEFAULT 'Guest',
                vehicle_no   TEXT DEFAULT '',
                pass_code    TEXT DEFAULT '',
                status       TEXT NOT NULL DEFAULT 'Inside',
                entry_time   TEXT,
                exit_time    TEXT,
                logged_by    TEXT NOT NULL,
                society_id   TEXT NOT NULL DEFAULT 'DEFAULT',
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS vehicles (
                id           INTEGER PRIMARY KEY AUTOINCREMENT,
                houseno      TEXT NOT NULL,
                plate_no     TEXT NOT NULL,
                vehicle_type TEXT NOT NULL DEFAULT '4-Wheeler',
                model        TEXT DEFAULT '',
                parking_slot TEXT DEFAULT '',
                society_id   TEXT NOT NULL DEFAULT 'DEFAULT',
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS contacts (
                id              INTEGER PRIMARY KEY AUTOINCREMENT,
                name            TEXT NOT NULL,
                role_label      TEXT NOT NULL,
                phone           TEXT NOT NULL,
                available_hours TEXT DEFAULT '24x7',
                is_emergency    INTEGER DEFAULT 0,
                society_id      TEXT NOT NULL DEFAULT 'DEFAULT'
            );

            CREATE TABLE IF NOT EXISTS polls (
                id           INTEGER PRIMARY KEY AUTOINCREMENT,
                society_id   TEXT NOT NULL DEFAULT 'DEFAULT',
                question     TEXT NOT NULL,
                options_json TEXT NOT NULL,
                closes_on    TEXT DEFAULT '',
                created_by   TEXT NOT NULL,
                created_at   TEXT NOT NULL,
                is_closed    INTEGER DEFAULT 0
            );

            CREATE TABLE IF NOT EXISTS poll_votes (
                id           INTEGER PRIMARY KEY AUTOINCREMENT,
                poll_id      INTEGER NOT NULL,
                houseno      TEXT NOT NULL,
                option_index INTEGER NOT NULL,
                voted_at     TEXT NOT NULL,
                FOREIGN KEY (poll_id) REFERENCES polls(id) ON DELETE CASCADE,
                UNIQUE(poll_id, houseno)
            );

            CREATE TABLE IF NOT EXISTS amenities (
                id               INTEGER PRIMARY KEY AUTOINCREMENT,
                society_id       TEXT NOT NULL DEFAULT 'DEFAULT',
                name             TEXT NOT NULL,
                location         TEXT DEFAULT '',
                booking_note     TEXT DEFAULT '',
                requires_approval INTEGER DEFAULT 0
            );

            CREATE TABLE IF NOT EXISTS bookings (
                id           INTEGER PRIMARY KEY AUTOINCREMENT,
                society_id   TEXT NOT NULL DEFAULT 'DEFAULT',
                amenity_id   INTEGER NOT NULL,
                houseno      TEXT NOT NULL,
                booking_date TEXT NOT NULL,
                time_slot    TEXT NOT NULL,
                purpose      TEXT DEFAULT '',
                status       TEXT NOT NULL DEFAULT 'Confirmed',
                created_at   TEXT NOT NULL,
                FOREIGN KEY (amenity_id) REFERENCES amenities(id) ON DELETE CASCADE,
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS daily_staff (
                id            INTEGER PRIMARY KEY AUTOINCREMENT,
                society_id    TEXT NOT NULL DEFAULT 'DEFAULT',
                name          TEXT NOT NULL,
                role_type     TEXT NOT NULL DEFAULT 'Maid',
                phone         TEXT DEFAULT '',
                badge_code    TEXT NOT NULL,
                is_inside     INTEGER DEFAULT 0,
                last_checkin  TEXT,
                last_checkout TEXT,
                created_at    TEXT NOT NULL,
                UNIQUE(society_id, badge_code)
            );

            CREATE TABLE IF NOT EXISTS staff_assignments (
                id       INTEGER PRIMARY KEY AUTOINCREMENT,
                staff_id INTEGER NOT NULL,
                houseno  TEXT NOT NULL,
                FOREIGN KEY (staff_id) REFERENCES daily_staff(id) ON DELETE CASCADE,
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE,
                UNIQUE(staff_id, houseno)
            );

            CREATE TABLE IF NOT EXISTS staff_attendance (
                id            INTEGER PRIMARY KEY AUTOINCREMENT,
                staff_id      INTEGER NOT NULL,
                society_id    TEXT NOT NULL DEFAULT 'DEFAULT',
                checkin_time  TEXT NOT NULL,
                checkout_time TEXT,
                logged_by     TEXT NOT NULL,
                FOREIGN KEY (staff_id) REFERENCES daily_staff(id) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS staff_reviews (
                id         INTEGER PRIMARY KEY AUTOINCREMENT,
                staff_id   INTEGER NOT NULL,
                houseno    TEXT NOT NULL,
                rating     INTEGER NOT NULL,
                comment    TEXT DEFAULT '',
                created_at TEXT NOT NULL,
                FOREIGN KEY (staff_id) REFERENCES daily_staff(id) ON DELETE CASCADE,
                UNIQUE(staff_id, houseno)
            );

            CREATE TABLE IF NOT EXISTS sos_alerts (
                id              INTEGER PRIMARY KEY AUTOINCREMENT,
                society_id      TEXT NOT NULL DEFAULT 'DEFAULT',
                houseno         TEXT NOT NULL,
                familyname      TEXT NOT NULL,
                category        TEXT NOT NULL DEFAULT 'Security',
                note            TEXT DEFAULT '',
                status          TEXT NOT NULL DEFAULT 'Active',
                created_at      TEXT NOT NULL,
                acknowledged_by TEXT,
                acknowledged_at TEXT,
                resolved_by     TEXT,
                resolved_at     TEXT,
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE
            );

            CREATE TABLE IF NOT EXISTS society_documents (
                id          INTEGER PRIMARY KEY AUTOINCREMENT,
                society_id  TEXT NOT NULL DEFAULT 'DEFAULT',
                title       TEXT NOT NULL,
                category    TEXT NOT NULL DEFAULT 'Bylaws',
                description TEXT DEFAULT '',
                file_name   TEXT NOT NULL,
                file_url    TEXT NOT NULL,
                file_size   INTEGER DEFAULT 0,
                uploaded_by TEXT NOT NULL,
                created_at  TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS society_assets (
                id              INTEGER PRIMARY KEY AUTOINCREMENT,
                society_id      TEXT NOT NULL DEFAULT 'DEFAULT',
                name            TEXT NOT NULL,
                category        TEXT NOT NULL DEFAULT 'Lift',
                location        TEXT DEFAULT '',
                vendor_name     TEXT NOT NULL,
                vendor_phone    TEXT DEFAULT '',
                amc_start       TEXT DEFAULT '',
                amc_end         TEXT NOT NULL,
                annual_cost     REAL DEFAULT 0,
                last_service_on TEXT DEFAULT '',
                next_service_on TEXT DEFAULT '',
                notes           TEXT DEFAULT '',
                created_at      TEXT NOT NULL
            );

            CREATE TABLE IF NOT EXISTS marketplace_posts (
                id            INTEGER PRIMARY KEY AUTOINCREMENT,
                society_id    TEXT NOT NULL DEFAULT 'DEFAULT',
                houseno       TEXT NOT NULL,
                familyname    TEXT NOT NULL,
                listing_type  TEXT NOT NULL DEFAULT 'For Sale',
                title         TEXT NOT NULL,
                description   TEXT DEFAULT '',
                price         REAL DEFAULT 0,
                contact_phone TEXT DEFAULT '',
                status        TEXT NOT NULL DEFAULT 'Open',
                created_at    TEXT NOT NULL,
                FOREIGN KEY (houseno) REFERENCES members(houseno) ON DELETE CASCADE
            );
        """)

        conn.execute(
            """
            INSERT OR IGNORE INTO societies (id, name, city, created_at)
            VALUES ('DEFAULT', 'Griha Society', 'Ahmedabad', ?)
            """,
            (_today_iso(),),
        )

        if conn.execute("SELECT COUNT(*) FROM amenities").fetchone()[0] == 0:
            conn.executemany(
                """
                INSERT INTO amenities (society_id, name, location, booking_note, requires_approval)
                VALUES ('DEFAULT', ?, ?, ?, 0)
                """,
                [
                    ("Clubhouse Hall", "Ground Floor, Wing A", "Max 80 guests · Keep tidy"),
                    ("Terrace Lawn", "Rooftop Block B", "Quiet hours after 10:00 PM"),
                ],
            )

        conn.execute(
            """
            CREATE UNIQUE INDEX IF NOT EXISTS idx_vehicles_plate_unique
            ON vehicles(UPPER(plate_no))
            """
        )

        if conn.execute("SELECT COUNT(*) FROM contacts").fetchone()[0] == 0:
            conn.executemany(
                """
                INSERT INTO contacts (name, role_label, phone, available_hours, is_emergency)
                VALUES (?, ?, ?, ?, ?)
                """,
                [
                    ("Main Gate Security", "Security", "100", "24x7", 1),
                    ("Ambulance Helpline", "Emergency", "108", "24x7", 1),
                    ("Fire & Rescue", "Emergency", "101", "24x7", 1),
                ],
            )

        conn.execute(
            """
            INSERT OR IGNORE INTO society_settings
                (id, society_name, upi_id, default_monthly_fee)
            VALUES (1, 'Griha Society', 'societyupi@okaxis', 1500)
            """
        )

        # Schema migrations for existing databases
        member_cols = {
            r["name"]
            for r in conn.execute("PRAGMA table_info(members)").fetchall()
        }
        if "must_change_password" not in member_cols:
            conn.execute(
                "ALTER TABLE members ADD COLUMN must_change_password INTEGER DEFAULT 0"
            )
        if "society_id" not in member_cols:
            conn.execute(
                "ALTER TABLE members ADD COLUMN society_id TEXT NOT NULL DEFAULT 'DEFAULT'"
            )

        complaint_cols = {
            r["name"]
            for r in conn.execute("PRAGMA table_info(complaints)").fetchall()
        }
        if "photo_url" not in complaint_cols:
            conn.execute("ALTER TABLE complaints ADD COLUMN photo_url TEXT")
        if "society_id" not in complaint_cols:
            conn.execute(
                "ALTER TABLE complaints ADD COLUMN society_id TEXT NOT NULL DEFAULT 'DEFAULT'"
            )
        if "priority" not in complaint_cols:
            conn.execute(
                "ALTER TABLE complaints ADD COLUMN priority TEXT NOT NULL DEFAULT 'Medium'"
            )
        if "sla_due_date" not in complaint_cols:
            conn.execute(
                "ALTER TABLE complaints ADD COLUMN sla_due_date TEXT"
            )
        if "escalated" not in complaint_cols:
            conn.execute(
                "ALTER TABLE complaints ADD COLUMN escalated INTEGER DEFAULT 0"
            )
        if "escalated_at" not in complaint_cols:
            conn.execute(
                "ALTER TABLE complaints ADD COLUMN escalated_at TEXT"
            )
        if "escalation_note" not in complaint_cols:
            conn.execute(
                "ALTER TABLE complaints ADD COLUMN escalation_note TEXT DEFAULT ''"
            )
        if "resident_rating" not in complaint_cols:
            conn.execute(
                "ALTER TABLE complaints ADD COLUMN resident_rating INTEGER"
            )
        if "resident_review" not in complaint_cols:
            conn.execute(
                "ALTER TABLE complaints ADD COLUMN resident_review TEXT DEFAULT ''"
            )

        for tbl in ("notices", "maintenance", "expenses", "visitors", "vehicles", "contacts"):
            tbl_cols = {
                r["name"]
                for r in conn.execute(f"PRAGMA table_info({tbl})").fetchall()
            }
            if "society_id" not in tbl_cols:
                conn.execute(
                    f"ALTER TABLE {tbl} ADD COLUMN society_id TEXT NOT NULL DEFAULT 'DEFAULT'"
                )

        maint_cols = {
            r["name"]
            for r in conn.execute("PRAGMA table_info(maintenance)").fetchall()
        }
        if "month_num" not in maint_cols:
            conn.execute(
                "ALTER TABLE maintenance ADD COLUMN month_num INTEGER DEFAULT 0"
            )
        if "payment_note" not in maint_cols:
            conn.execute(
                "ALTER TABLE maintenance ADD COLUMN payment_note TEXT"
            )
        if "base_amount" not in maint_cols:
            conn.execute(
                "ALTER TABLE maintenance ADD COLUMN base_amount REAL DEFAULT 0"
            )
        if "penalty_amount" not in maint_cols:
            conn.execute(
                "ALTER TABLE maintenance ADD COLUMN penalty_amount REAL DEFAULT 0"
            )
        if "due_date" not in maint_cols:
            conn.execute(
                "ALTER TABLE maintenance ADD COLUMN due_date TEXT"
            )
        if "penalty_applied_at" not in maint_cols:
            conn.execute(
                "ALTER TABLE maintenance ADD COLUMN penalty_applied_at TEXT"
            )

        conn.execute(
            """
            UPDATE maintenance
            SET base_amount = amount
            WHERE (base_amount IS NULL OR base_amount = 0) AND amount > 0
            """
        )

        settings_cols = {
            r["name"]
            for r in conn.execute("PRAGMA table_info(society_settings)").fetchall()
        }
        if "due_day" not in settings_cols:
            conn.execute(
                "ALTER TABLE society_settings ADD COLUMN due_day INTEGER NOT NULL DEFAULT 10"
            )
        if "grace_days" not in settings_cols:
            conn.execute(
                "ALTER TABLE society_settings ADD COLUMN grace_days INTEGER NOT NULL DEFAULT 5"
            )
        if "late_fee_type" not in settings_cols:
            conn.execute(
                "ALTER TABLE society_settings ADD COLUMN late_fee_type TEXT NOT NULL DEFAULT 'flat'"
            )
        if "late_fee_value" not in settings_cols:
            conn.execute(
                "ALTER TABLE society_settings ADD COLUMN late_fee_value REAL NOT NULL DEFAULT 100"
            )
        if "auto_penalty_enabled" not in settings_cols:
            conn.execute(
                "ALTER TABLE society_settings ADD COLUMN auto_penalty_enabled INTEGER NOT NULL DEFAULT 0"
            )

        # Backfill month_num for chronological sorting
        for m_row in conn.execute(
            "SELECT id, month FROM maintenance WHERE month_num IS NULL OR month_num = 0"
        ).fetchall():
            num = MONTH_MAP.get((m_row["month"] or "").strip().lower(), 0)
            if num:
                conn.execute(
                    "UPDATE maintenance SET month_num = ? WHERE id = ?",
                    (num, m_row["id"]),
                )

        try:
            conn.execute(
                """
                CREATE UNIQUE INDEX IF NOT EXISTS idx_maintenance_unique_period
                ON maintenance(UPPER(houseno), month, year)
                """
            )
        except sqlite3.IntegrityError:
            pass

        # Upgrade any pre-existing plaintext passwords to bcrypt hashes
        for row in conn.execute("SELECT houseno, password FROM members").fetchall():
            if not is_bcrypt_hash(row["password"]):
                conn.execute(
                    "UPDATE members SET password = ? WHERE houseno = ?",
                    (hash_password(row["password"]), row["houseno"]),
                )

        # Sync totalmembers count across resident households
        for row in conn.execute(
            "SELECT houseno FROM members WHERE role = 'member'"
        ).fetchall():
            _sync_total_members(conn, row["houseno"])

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
            (
                "J001",
                "Joint Secretary",
                "joint_secretary",
                os.getenv("GRIHA_DEFAULT_JOINT_SEC_PW", "jointsec123"),
            ),
            (
                "F001",
                "Facility Head",
                "facility",
                os.getenv("GRIHA_DEFAULT_FACILITY_PW", "facility123"),
            ),
            (
                "G001",
                "Main Gate Security",
                "guard",
                os.getenv("GRIHA_DEFAULT_GUARD_PW", "guard123"),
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
            SELECT houseno, familyname, role, must_change_password, society_id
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
        "society_id": row["society_id"] or "DEFAULT",
    }


def require_committee(user: dict = Depends(get_current_user)) -> dict:
    if user["role"] not in COMMITTEE_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Committee access required.",
        )
    return user


def require_chairman(user: dict = Depends(get_current_user)) -> dict:
    if user["role"] not in CHAIRMAN_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Chairman authorization required.",
        )
    return user


def require_admin(user: dict = Depends(get_current_user)) -> dict:
    if user["role"] not in ADMIN_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Chairman or Secretary access required for member administration.",
        )
    return user


def require_finance(user: dict = Depends(get_current_user)) -> dict:
    if user["role"] not in FINANCE_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Chairman or Treasurer access required for billing and finance.",
        )
    return user


def require_governance(user: dict = Depends(get_current_user)) -> dict:
    if user["role"] not in GOVERNANCE_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Chairman, Secretary, or Joint Secretary access required.",
        )
    return user


def require_operations(user: dict = Depends(get_current_user)) -> dict:
    if user["role"] not in OPERATIONS_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Operations committee access required.",
        )
    return user


def require_assets_manager(user: dict = Depends(get_current_user)) -> dict:
    if user["role"] not in ASSET_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Chairman, Secretary, Treasurer, or Facility Head access required.",
        )
    return user


def require_contacts_manager(user: dict = Depends(get_current_user)) -> dict:
    if user["role"] not in CONTACTS_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Chairman, Secretary, or Facility Head access required.",
        )
    return user


def require_guard_or_committee(user: dict = Depends(get_current_user)) -> dict:
    if user["role"] not in (COMMITTEE_ROLES | GUARD_ROLES):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Security guard or committee access required.",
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
    society_id: Optional[str] = None


class SocietyCreate(BaseModel):
    id: str = Field(min_length=2)
    name: str
    city: str = ""


class PollCreate(BaseModel):
    question: str
    options: List[str] = Field(min_length=2, max_length=6)
    closes_on: str = ""


class PollVoteCreate(BaseModel):
    option_index: int = Field(ge=0)


class AmenityCreate(BaseModel):
    name: str
    location: str = ""
    booking_note: str = ""


class BookingCreate(BaseModel):
    amenity_id: int
    booking_date: str
    time_slot: str
    purpose: str = ""


class StaffCreate(BaseModel):
    name: str
    role_type: str = "Maid"
    phone: str = ""
    houses: List[str] = Field(default_factory=list)


class StaffAssignRequest(BaseModel):
    houseno: Optional[str] = None


class StaffReviewCreate(BaseModel):
    rating: int = Field(ge=1, le=5)
    comment: str = ""


class PasswordChangeRequest(BaseModel):
    current_password: str
    new_password: str = Field(min_length=6)


class MemberCreate(BaseModel):
    houseno: str
    familyname: str
    totalmembers: int = 0
    password: str = Field(min_length=4)
    role: str = "member"
    society_id: Optional[str] = None


class MemberUpdate(BaseModel):
    familyname: Optional[str] = None
    role: Optional[str] = None
    password: Optional[str] = Field(default=None, min_length=4)


class FamilyMemberCreate(BaseModel):
    houseno: str
    name: str
    contactno: str = ""
    age: str = ""
    gender: str = "Male"


class FamilyMemberUpdate(BaseModel):
    name: Optional[str] = None
    contactno: Optional[str] = None
    age: Optional[str] = None
    gender: Optional[str] = None


class ComplaintCreate(BaseModel):
    houseno: str
    title: str
    description: str
    date: Optional[str] = None
    status: str = "Pending"
    priority: str = "Medium"


class ComplaintUpdate(BaseModel):
    status: Optional[str] = None
    action: Optional[str] = None
    feedback: Optional[str] = None
    finish_date: Optional[str] = None
    priority: Optional[str] = None


class ComplaintEscalateRequest(BaseModel):
    note: str = ""


class ComplaintRatingRequest(BaseModel):
    rating: int = Field(ge=1, le=5)
    review: str = ""


class NoticeCreate(BaseModel):
    head: str
    content: str
    date: Optional[str] = None
    issue_by: str


class NoticeUpdate(BaseModel):
    head: Optional[str] = None
    content: Optional[str] = None


class MaintenanceCreate(BaseModel):
    houseno: str
    month: str
    year: str
    amount: float = Field(gt=0)
    due_date: Optional[str] = None


class BulkMaintenanceCreate(BaseModel):
    month: str
    year: str
    amount: float = Field(gt=0)
    housenos: Optional[List[str]] = None
    due_date: Optional[str] = None


class MaintenanceUpdate(BaseModel):
    status: str
    paid_date: Optional[str] = None
    transaction_id: Optional[str] = None


class PaymentSubmission(BaseModel):
    transaction_id: str = Field(min_length=3)
    payment_note: Optional[str] = None


class SocietySettingsUpdate(BaseModel):
    society_name: Optional[str] = None
    upi_id: Optional[str] = None
    bank_name: Optional[str] = None
    account_number: Optional[str] = None
    ifsc_code: Optional[str] = None
    default_monthly_fee: Optional[float] = Field(default=None, gt=0)
    due_day: Optional[int] = Field(default=None, ge=1, le=28)
    grace_days: Optional[int] = Field(default=None, ge=0, le=60)
    late_fee_type: Optional[str] = None
    late_fee_value: Optional[float] = Field(default=None, ge=0)
    auto_penalty_enabled: Optional[bool] = None


class ApplyPenaltiesRequest(BaseModel):
    as_of_date: Optional[str] = None


class ExpenseCreate(BaseModel):
    title: str
    category: str = "Other"
    amount: float = Field(gt=0)
    date: Optional[str] = None
    paid_to: str = ""
    notes: str = ""


class VisitorLogCreate(BaseModel):
    houseno: str
    visitor_name: str
    phone: str = ""
    purpose: str = "Guest"
    vehicle_no: str = ""


class GuestInviteCreate(BaseModel):
    houseno: Optional[str] = None
    visitor_name: str
    phone: str = ""
    purpose: str = "Guest"
    vehicle_no: str = ""


class GuestPassVerify(BaseModel):
    pass_code: str = Field(min_length=4)


class VehicleCreate(BaseModel):
    houseno: Optional[str] = None
    plate_no: str = Field(min_length=3)
    vehicle_type: str = "4-Wheeler"
    model: str = ""
    parking_slot: str = ""


class ContactCreate(BaseModel):
    name: str
    role_label: str
    phone: str = Field(min_length=3)
    available_hours: str = "24x7"
    is_emergency: bool = False


# ── Public & Auth Routes ───────────────────────────────────────────────────────


@app.get("/")
def root():
    return {"message": "Digital Society API v2.2 is running"}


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
        if creds.society_id and creds.society_id.strip():
            row = conn.execute(
                """
                SELECT houseno, familyname, password, role, must_change_password, society_id
                FROM members
                WHERE UPPER(houseno) = UPPER(?) AND UPPER(society_id) = UPPER(?)
                """,
                (houseno, creds.society_id.strip()),
            ).fetchone()
        else:
            row = conn.execute(
                """
                SELECT houseno, familyname, password, role, must_change_password, society_id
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

    if not is_bcrypt_hash(row["password"]):
        with db_session() as conn:
            conn.execute(
                "UPDATE members SET password = ? WHERE houseno = ?",
                (hash_password(password), row["houseno"]),
            )
            conn.commit()

    society_id = row["society_id"] or "DEFAULT"
    token = create_access_token(
        houseno=row["houseno"],
        role=row["role"],
        familyname=row["familyname"],
        society_id=society_id,
    )
    return {
        "access_token": token,
        "token_type": "bearer",
        "user": {
            "houseno": row["houseno"],
            "familyname": row["familyname"],
            "role": row["role"],
            "must_change_password": bool(row["must_change_password"]),
            "society_id": society_id,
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


# ── Members & Family Details ───────────────────────────────────────────────────


@app.get("/members")
def get_members(_: dict = Depends(require_committee)):
    with db_session() as conn:
        rows = conn.execute(
            "SELECT houseno, familyname, totalmembers, role, must_change_password FROM members"
        ).fetchall()
    return [
        {
            "houseno": r["houseno"],
            "familyname": r["familyname"],
            "totalmembers": r["totalmembers"],
            "role": r["role"],
            "must_change_password": bool(r["must_change_password"]),
        }
        for r in rows
    ]


@app.post("/members")
def add_member(m: MemberCreate, user: dict = Depends(require_admin)):
    houseno = m.houseno.strip().upper()
    role = m.role if m.role in ALL_ROLES else "member"
    if role in COMMITTEE_ROLES and user["role"] not in CHAIRMAN_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Only the Chairman can create committee office-bearer accounts.",
        )
    society_id = (m.society_id or "").strip().upper() or user["society_id"]
    with db_session() as conn:
        try:
            conn.execute(
                """
                INSERT INTO members (houseno, familyname, totalmembers, password, role, must_change_password, society_id)
                VALUES (?, ?, ?, ?, ?, 0, ?)
                """,
                (
                    houseno,
                    m.familyname.strip(),
                    m.totalmembers,
                    hash_password(m.password),
                    role,
                    society_id,
                ),
            )
            conn.commit()
            return {"response": "successfully added"}
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="House number already exists",
            ) from exc


@app.put("/members/{houseno}")
def update_member(
    houseno: str,
    u: MemberUpdate,
    user: dict = Depends(require_admin),
):
    target = houseno.strip().upper()
    updates = []
    params = []
    if u.familyname is not None and u.familyname.strip():
        updates.append("familyname = ?")
        params.append(u.familyname.strip())
    if u.role is not None:
        if user["role"] not in CHAIRMAN_ROLES:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Only the Chairman can assign or change member roles.",
            )
        if u.role not in ALL_ROLES:
            raise HTTPException(status_code=400, detail="Invalid role")
        if target == user["houseno"].upper() and u.role != "chairman":
            raise HTTPException(
                status_code=400,
                detail="Chairman cannot demote their own active account.",
            )
        updates.append("role = ?")
        params.append(u.role)
    if u.password is not None:
        updates.append("password = ?")
        params.append(hash_password(u.password))
        updates.append("must_change_password = 0")

    if not updates:
        raise HTTPException(status_code=400, detail="No fields to update")

    params.append(target)
    with db_session() as conn:
        cur = conn.execute(
            f"UPDATE members SET {', '.join(updates)} WHERE UPPER(houseno) = ?",
            params,
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Household not found")
    return {"response": "updated"}


@app.delete("/members/{houseno}")
def delete_member(
    houseno: str,
    user: dict = Depends(require_admin),
):
    target = houseno.strip().upper()
    if target == user["houseno"].upper():
        raise HTTPException(
            status_code=400,
            detail="You cannot delete your own active account.",
        )
    with db_session() as conn:
        existing = conn.execute(
            "SELECT role FROM members WHERE UPPER(houseno) = ?",
            (target,),
        ).fetchone()
        if existing is None:
            raise HTTPException(status_code=404, detail="Household not found")
        if existing["role"] in COMMITTEE_ROLES and user["role"] not in CHAIRMAN_ROLES:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Only the Chairman can remove a committee office-bearer account.",
            )
        conn.execute(
            "DELETE FROM members WHERE UPPER(houseno) = ?",
            (target,),
        )
        conn.commit()
    return {"response": "deleted"}


@app.get("/all_details")
def get_all_details(
    limit: Optional[int] = Query(default=None, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    _: dict = Depends(require_committee),
):
    with db_session() as conn:
        rows = conn.execute("""
            SELECT m.houseno, m.familyname,
                   f.id AS member_id, f.name, f.contactno, f.age, f.gender
            FROM members m
            LEFT JOIN family_details f ON m.houseno = f.houseno
            WHERE m.role = 'member'
            ORDER BY m.houseno, f.id
        """).fetchall()

    result: dict = {}
    for r in rows:
        r = dict(r)
        hn = r["houseno"]
        if hn not in result:
            result[hn] = {"houseno": hn, "familyname": r["familyname"], "family": []}
        if r["name"]:
            result[hn]["family"].append({
                "id": r["member_id"],
                "name": r["name"],
                "contactno": r["contactno"],
                "age": r["age"],
                "gender": r["gender"],
            })
    values = list(result.values())
    if limit is not None:
        return values[offset : offset + limit]
    return values[offset:]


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
            SELECT id, name, contactno, age, gender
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
    _: dict = Depends(require_admin),
):
    houseno = f.houseno.strip().upper()
    with db_session() as conn:
        try:
            conn.execute(
                """
                INSERT INTO family_details (houseno, name, contactno, age, gender)
                VALUES (?, ?, ?, ?, ?)
                """,
                (houseno, f.name.strip(), f.contactno, f.age, f.gender),
            )
            _sync_total_members(conn, houseno)
            conn.commit()
            return {"response": "successfully added"}
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Referenced house number does not exist",
            ) from exc


@app.put("/family_members/{member_id}")
def update_family_member(
    member_id: int,
    u: FamilyMemberUpdate,
    _: dict = Depends(require_admin),
):
    updates = []
    params = []
    for col, val in [
        ("name", u.name),
        ("contactno", u.contactno),
        ("age", u.age),
        ("gender", u.gender),
    ]:
        if val is not None:
            updates.append(f"{col} = ?")
            params.append(val.strip() if col == "name" else val)

    if not updates:
        raise HTTPException(status_code=400, detail="No fields to update")

    params.append(member_id)
    with db_session() as conn:
        cur = conn.execute(
            f"UPDATE family_details SET {', '.join(updates)} WHERE id = ?",
            params,
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Family member not found")
    return {"response": "updated"}


@app.delete("/family_members/{member_id}")
def delete_family_member(
    member_id: int,
    _: dict = Depends(require_admin),
):
    with db_session() as conn:
        row = conn.execute(
            "SELECT houseno FROM family_details WHERE id = ?",
            (member_id,),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Family member not found")
        houseno = row["houseno"]
        conn.execute("DELETE FROM family_details WHERE id = ?", (member_id,))
        _sync_total_members(conn, houseno)
        conn.commit()
    return {"response": "deleted"}


# ── Notices ────────────────────────────────────────────────────────────────────


@app.get("/notices")
def get_notices(
    limit: Optional[int] = Query(default=None, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        if limit is not None:
            rows = conn.execute(
                """
                SELECT * FROM notices
                WHERE society_id = ?
                ORDER BY date DESC, id DESC
                LIMIT ? OFFSET ?
                """,
                (user["society_id"], limit, offset),
            ).fetchall()
        else:
            rows = conn.execute(
                """
                SELECT * FROM notices
                WHERE society_id = ?
                ORDER BY date DESC, id DESC
                LIMIT -1 OFFSET ?
                """,
                (user["society_id"], offset),
            ).fetchall()
    return [dict(r) for r in rows]


@app.post("/notices")
def add_notice(n: NoticeCreate, user: dict = Depends(require_governance)):
    notice_date = (n.date or "").strip() or _today_iso()
    with db_session() as conn:
        conn.execute(
            "INSERT INTO notices (head, content, date, issue_by, society_id) VALUES (?, ?, ?, ?, ?)",
            (
                n.head.strip(),
                n.content.strip(),
                notice_date,
                n.issue_by.strip(),
                user["society_id"],
            ),
        )
        conn.commit()
    return {"response": "successfully added"}


@app.put("/notices/{notice_id}")
def update_notice(
    notice_id: int,
    u: NoticeUpdate,
    _: dict = Depends(require_governance),
):
    updates = []
    params = []
    if u.head is not None and u.head.strip():
        updates.append("head = ?")
        params.append(u.head.strip())
    if u.content is not None and u.content.strip():
        updates.append("content = ?")
        params.append(u.content.strip())
    if not updates:
        raise HTTPException(status_code=400, detail="No fields to update")

    params.append(notice_id)
    with db_session() as conn:
        cur = conn.execute(
            f"UPDATE notices SET {', '.join(updates)} WHERE id = ?",
            params,
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Notice not found")
    return {"response": "updated"}


@app.delete("/notices/{notice_id}")
def delete_notice(notice_id: int, _: dict = Depends(require_governance)):
    with db_session() as conn:
        cur = conn.execute("DELETE FROM notices WHERE id = ?", (notice_id,))
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Notice not found")
    return {"response": "deleted"}


# ── Complaints ─────────────────────────────────────────────────────────────────


def _normalize_priority(raw: Optional[str]) -> str:
    cleaned = (raw or "Medium").strip().title()
    return cleaned if cleaned in PRIORITY_SLA_DAYS else "Medium"


def _compute_sla_due_date(filed_date: str, priority: str) -> str:
    days = PRIORITY_SLA_DAYS.get(priority, 5)
    try:
        dt = datetime.strptime((filed_date or "").strip(), "%Y-%m-%d").date()
    except ValueError:
        dt = datetime.now().date()
    return (dt + timedelta(days=days)).isoformat()


def _serialize_complaint_row(row: sqlite3.Row) -> dict:
    d = dict(row)
    prio = _normalize_priority(d.get("priority"))
    sla_due = (d.get("sla_due_date") or "").strip() or _compute_sla_due_date(
        d.get("date") or "", prio
    )
    sla_breached = False
    if d.get("status") != "Resolved":
        try:
            due_dt = datetime.strptime(sla_due, "%Y-%m-%d").date()
            sla_breached = datetime.now().date() > due_dt
        except ValueError:
            sla_breached = False
    d["priority"] = prio
    d["sla_due_date"] = sla_due
    d["sla_breached"] = sla_breached
    d["escalated"] = bool(d.get("escalated"))
    d["escalation_note"] = d.get("escalation_note") or ""
    d["resident_review"] = d.get("resident_review") or ""
    return d


@app.get("/complaints")
def get_complaints(
    limit: Optional[int] = Query(default=None, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    _: dict = Depends(require_committee),
):
    with db_session() as conn:
        if limit is not None:
            rows = conn.execute(
                "SELECT * FROM complaints ORDER BY date DESC, id DESC LIMIT ? OFFSET ?",
                (limit, offset),
            ).fetchall()
        else:
            rows = conn.execute(
                "SELECT * FROM complaints ORDER BY date DESC, id DESC LIMIT -1 OFFSET ?",
                (offset,),
            ).fetchall()
    return [_serialize_complaint_row(r) for r in rows]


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
    return [_serialize_complaint_row(r) for r in rows]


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

    complaint_date = (c.date or "").strip() or _today_iso()
    status_val = c.status if c.status in ALLOWED_COMPLAINT_STATUSES else "Pending"
    priority = _normalize_priority(c.priority)
    sla_due = _compute_sla_due_date(complaint_date, priority)

    with db_session() as conn:
        try:
            cur = conn.execute(
                """
                INSERT INTO complaints
                    (houseno, title, description, date, status, priority, sla_due_date, society_id)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    target_house,
                    c.title.strip(),
                    c.description.strip(),
                    complaint_date,
                    status_val,
                    priority,
                    sla_due,
                    user["society_id"],
                ),
            )
            conn.commit()
            return {"id": cur.lastrowid, "response": "successfully added"}
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Referenced house number does not exist",
            ) from exc


@app.post("/complaints/{complaint_id}/photo")
async def upload_complaint_photo(
    complaint_id: int,
    file: UploadFile = File(...),
    user: dict = Depends(get_current_user),
):
    ext = os.path.splitext(file.filename or "")[1].lower()
    if ext not in ALLOWED_PHOTO_EXTS:
        raise HTTPException(
            status_code=400,
            detail="Only PNG, JPG, JPEG, or WEBP images are supported.",
        )

    data = await file.read()
    if not data or len(data) > MAX_PHOTO_BYTES:
        raise HTTPException(
            status_code=400,
            detail="Image must be non-empty and under 5 MB.",
        )

    with db_session() as conn:
        row = conn.execute(
            "SELECT id, houseno FROM complaints WHERE id = ?",
            (complaint_id,),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Complaint not found")
        if (
            user["role"] not in COMMITTEE_ROLES
            and row["houseno"].upper() != user["houseno"].upper()
        ):
            raise HTTPException(
                status_code=403,
                detail="You can only attach photos to your own complaints.",
            )

        os.makedirs(UPLOAD_DIR, exist_ok=True)
        fname = f"complaint_{complaint_id}_{uuid.uuid4().hex[:10]}{ext}"
        dest = os.path.join(UPLOAD_DIR, fname)
        with open(dest, "wb") as f:
            f.write(data)

        photo_url = f"/uploads/{fname}"
        conn.execute(
            "UPDATE complaints SET photo_url = ? WHERE id = ?",
            (photo_url, complaint_id),
        )
        conn.commit()
    return {"photo_url": photo_url}


@app.get("/uploads/{filename}")
def serve_upload(filename: str):
    safe_name = os.path.basename(filename)
    path = os.path.join(UPLOAD_DIR, safe_name)
    if not os.path.isfile(path):
        raise HTTPException(status_code=404, detail="File not found")
    return FileResponse(path)


@app.put("/complaints/{complaint_id}")
def update_complaint(
    complaint_id: int,
    u: ComplaintUpdate,
    _: dict = Depends(require_operations),
):
    fields = u.model_fields_set
    updates = []
    params = []

    if "status" in fields and u.status is not None:
        if u.status not in ALLOWED_COMPLAINT_STATUSES:
            raise HTTPException(status_code=400, detail="Invalid complaint status")
        updates.append("status = ?")
        params.append(u.status)

    if "action" in fields:
        updates.append("action = ?")
        params.append(u.action)

    if "feedback" in fields:
        updates.append("feedback = ?")
        params.append(u.feedback)

    if "finish_date" in fields:
        updates.append("finish_date = ?")
        params.append(u.finish_date)
    elif u.status == "Resolved":
        updates.append("finish_date = ?")
        params.append(_today_iso())
    elif u.status is not None and u.status != "Resolved":
        # Clear finish_date cleanly when reopening a resolved complaint
        updates.append("finish_date = NULL")

    if "priority" in fields and u.priority is not None:
        prio = _normalize_priority(u.priority)
        updates.append("priority = ?")
        params.append(prio)

    if not updates:
        raise HTTPException(status_code=400, detail="No fields to update")

    params.append(complaint_id)
    with db_session() as conn:
        cur = conn.execute(
            f"UPDATE complaints SET {', '.join(updates)} WHERE id = ?",
            params,
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Complaint not found")
    return {"response": "updated"}


@app.post("/complaints/{complaint_id}/escalate")
def escalate_complaint(
    complaint_id: int,
    req: ComplaintEscalateRequest,
    user: dict = Depends(get_current_user),
):
    stamp = _now_stamp()
    note = req.note.strip()[:240]
    with db_session() as conn:
        row = conn.execute(
            "SELECT * FROM complaints WHERE id = ? AND society_id = ?",
            (complaint_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Complaint not found")
        if (
            user["role"] not in COMMITTEE_ROLES
            and row["houseno"].upper() != user["houseno"].upper()
        ):
            raise HTTPException(
                status_code=403,
                detail="You can only escalate complaints from your own unit.",
            )
        if row["status"] == "Resolved":
            raise HTTPException(
                status_code=400, detail="Resolved complaints cannot be escalated."
            )
        conn.execute(
            """
            UPDATE complaints
            SET escalated = 1,
                escalated_at = ?,
                escalation_note = ?
            WHERE id = ?
            """,
            (stamp, note, complaint_id),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM complaints WHERE id = ?", (complaint_id,)
        ).fetchone()
    return _serialize_complaint_row(updated)


@app.post("/complaints/{complaint_id}/rate")
def rate_complaint(
    complaint_id: int,
    req: ComplaintRatingRequest,
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        row = conn.execute(
            "SELECT * FROM complaints WHERE id = ? AND society_id = ?",
            (complaint_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Complaint not found")
        if row["houseno"].upper() != user["houseno"].upper():
            raise HTTPException(
                status_code=403,
                detail="Only the raising household can rate resolution satisfaction.",
            )
        if row["status"] != "Resolved":
            raise HTTPException(
                status_code=400,
                detail="Ratings can only be submitted once the complaint is Resolved.",
            )
        conn.execute(
            """
            UPDATE complaints
            SET resident_rating = ?,
                resident_review = ?
            WHERE id = ?
            """,
            (req.rating, req.review.strip()[:240], complaint_id),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM complaints WHERE id = ?", (complaint_id,)
        ).fetchone()
    return _serialize_complaint_row(updated)


# ── Maintenance ────────────────────────────────────────────────────────────────


def _compute_due_date(year_str: str, month_num: int, due_day: int) -> str:
    try:
        yr = int(year_str.strip())
    except ValueError:
        yr = datetime.now().year
    last_day = calendar.monthrange(yr, month_num)[1]
    clamped_day = min(max(int(due_day), 1), last_day)
    return f"{yr:04d}-{month_num:02d}-{clamped_day:02d}"


def _apply_overdue_penalties_conn(
    conn: sqlite3.Connection,
    society_id: str,
    as_of_date: Optional[str] = None,
    auto_only: bool = False,
) -> tuple[int, float, str]:
    settings = conn.execute(
        """
        SELECT due_day, grace_days, late_fee_type, late_fee_value, auto_penalty_enabled
        FROM society_settings
        WHERE id = 1
        """
    ).fetchone()
    if settings is None:
        return 0, 0.0, _today_iso()
    if auto_only and not settings["auto_penalty_enabled"]:
        return 0, 0.0, _today_iso()

    eval_day = (
        datetime.strptime(as_of_date.strip(), "%Y-%m-%d").date()
        if as_of_date and as_of_date.strip()
        else datetime.now().date()
    )
    grace = int(settings["grace_days"] or 0)
    fee_type = (settings["late_fee_type"] or "flat").strip().lower()
    fee_val = float(settings["late_fee_value"] or 0)
    if fee_val <= 0:
        return 0, 0.0, eval_day.isoformat()

    candidates = conn.execute(
        """
        SELECT id, amount, base_amount, penalty_amount, due_date
        FROM maintenance
        WHERE society_id = ?
          AND status = 'Pending'
          AND (penalty_amount IS NULL OR penalty_amount = 0)
          AND due_date IS NOT NULL
          AND TRIM(due_date) != ''
        """,
        (society_id,),
    ).fetchall()

    updated = 0
    total_added = 0.0
    for row in candidates:
        try:
            due_dt = datetime.strptime(row["due_date"].strip(), "%Y-%m-%d").date()
        except ValueError:
            continue
        if eval_day <= due_dt + timedelta(days=grace):
            continue
        base = float(row["base_amount"] or 0) or float(row["amount"] or 0)
        penalty = (
            round(base * (fee_val / 100.0), 2)
            if fee_type == "percent"
            else round(fee_val, 2)
        )
        if penalty <= 0:
            continue
        new_total = round(base + penalty, 2)
        conn.execute(
            """
            UPDATE maintenance
            SET base_amount = ?,
                penalty_amount = ?,
                amount = ?,
                penalty_applied_at = ?
            WHERE id = ?
            """,
            (base, penalty, new_total, eval_day.isoformat(), row["id"]),
        )
        updated += 1
        total_added += penalty

    if updated > 0:
        conn.commit()
    return updated, round(total_added, 2), eval_day.isoformat()


@app.get("/maintenance")
def get_maintenance(
    limit: Optional[int] = Query(default=None, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    user: dict = Depends(require_committee),
):
    with db_session() as conn:
        _apply_overdue_penalties_conn(conn, user["society_id"], auto_only=True)
        sql = """
            SELECT ma.*, m.familyname
            FROM maintenance ma
            JOIN members m ON UPPER(ma.houseno) = UPPER(m.houseno)
            ORDER BY CAST(ma.year AS INTEGER) DESC, ma.month_num DESC, ma.id DESC
        """
        if limit is not None:
            rows = conn.execute(f"{sql} LIMIT ? OFFSET ?", (limit, offset)).fetchall()
        else:
            rows = conn.execute(f"{sql} LIMIT -1 OFFSET ?", (offset,)).fetchall()
    return [dict(r) for r in rows]


@app.get("/maintenance/export.csv")
def export_maintenance_csv(_: dict = Depends(require_finance)):
    with db_session() as conn:
        rows = conn.execute("""
            SELECT ma.id, ma.houseno, m.familyname, ma.month, ma.year,
                   ma.amount, ma.base_amount, ma.penalty_amount, ma.due_date,
                   ma.status, ma.paid_date, ma.transaction_id, ma.payment_note
            FROM maintenance ma
            JOIN members m ON UPPER(ma.houseno) = UPPER(m.houseno)
            ORDER BY CAST(ma.year AS INTEGER) DESC, ma.month_num DESC, ma.id DESC
        """).fetchall()

    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow([
        "ID",
        "HouseNo",
        "FamilyName",
        "Month",
        "Year",
        "Amount",
        "BaseAmount",
        "PenaltyAmount",
        "DueDate",
        "Status",
        "PaidDate",
        "TransactionID",
        "PaymentNote",
    ])
    for r in rows:
        base = float(r["base_amount"] or 0) or float(r["amount"] or 0)
        penalty = float(r["penalty_amount"] or 0)
        writer.writerow([
            r["id"],
            r["houseno"],
            r["familyname"],
            r["month"],
            r["year"],
            f"{r['amount']:.2f}",
            f"{base:.2f}",
            f"{penalty:.2f}",
            r["due_date"] or "",
            r["status"],
            r["paid_date"] or "",
            r["transaction_id"] or "",
            r["payment_note"] or "",
        ])

    return Response(
        content=buf.getvalue(),
        media_type="text/csv",
        headers={
            "Content-Disposition": 'attachment; filename="griha_maintenance_ledger.csv"'
        },
    )


@app.get("/maintenance/{houseno}")
def get_member_maintenance(
    houseno: str,
    user: dict = Depends(require_self_or_committee),
):
    with db_session() as conn:
        _apply_overdue_penalties_conn(conn, user["society_id"], auto_only=True)
        rows = conn.execute(
            """
            SELECT * FROM maintenance
            WHERE UPPER(houseno) = UPPER(?)
            ORDER BY CAST(year AS INTEGER) DESC, month_num DESC, id DESC
            """,
            (houseno,),
        ).fetchall()
    return [dict(r) for r in rows]


@app.post("/maintenance")
def add_maintenance(
    m: MaintenanceCreate,
    user: dict = Depends(require_finance),
):
    month_name, month_num = _resolve_month(m.month)
    houseno = m.houseno.strip().upper()
    year = m.year.strip()
    if m.due_date and m.due_date.strip():
        _parse_iso_date(m.due_date)
    with db_session() as conn:
        settings = conn.execute(
            "SELECT due_day FROM society_settings WHERE id = 1"
        ).fetchone()
        due_day = int(settings["due_day"]) if settings else 10
        due_date = (
            m.due_date.strip()
            if m.due_date and m.due_date.strip()
            else _compute_due_date(year, month_num, due_day)
        )
        try:
            conn.execute(
                """
                INSERT INTO maintenance
                    (houseno, month, month_num, year, amount, base_amount, penalty_amount, due_date, society_id)
                VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?)
                """,
                (houseno, month_name, month_num, year, m.amount, m.amount, due_date, user["society_id"]),
            )
            conn.commit()
            return {"response": "successfully added", "due_date": due_date}
        except sqlite3.IntegrityError as exc:
            msg = str(exc).lower()
            if "unique" in msg:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Maintenance already exists for {houseno} ({month_name} {year})",
                ) from exc
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Referenced house number does not exist",
            ) from exc


@app.post("/maintenance/bulk")
def add_maintenance_bulk(
    b: BulkMaintenanceCreate,
    user: dict = Depends(require_finance),
):
    month_name, month_num = _resolve_month(b.month)
    year = b.year.strip()
    if b.due_date and b.due_date.strip():
        _parse_iso_date(b.due_date)

    with db_session() as conn:
        settings = conn.execute(
            "SELECT due_day FROM society_settings WHERE id = 1"
        ).fetchone()
        due_day = int(settings["due_day"]) if settings else 10
        due_date = (
            b.due_date.strip()
            if b.due_date and b.due_date.strip()
            else _compute_due_date(year, month_num, due_day)
        )
        if b.housenos:
            targets = [h.strip().upper() for h in b.housenos if h.strip()]
        else:
            targets = [
                r["houseno"]
                for r in conn.execute(
                    "SELECT houseno FROM members WHERE role = 'member' ORDER BY houseno"
                ).fetchall()
            ]

        existing = {
            r["houseno"].upper()
            for r in conn.execute(
                "SELECT houseno FROM maintenance WHERE month = ? AND year = ?",
                (month_name, year),
            ).fetchall()
        }

        created = 0
        skipped = 0
        for hn in targets:
            if hn in existing:
                skipped += 1
                continue
            try:
                conn.execute(
                    """
                    INSERT INTO maintenance
                        (houseno, month, month_num, year, amount, base_amount, penalty_amount, due_date, society_id)
                    VALUES (?, ?, ?, ?, ?, ?, 0, ?, ?)
                    """,
                    (hn, month_name, month_num, year, b.amount, b.amount, due_date, user["society_id"]),
                )
                created += 1
            except sqlite3.IntegrityError:
                skipped += 1

        conn.commit()
    return {
        "created": created,
        "skipped": skipped,
        "month": month_name,
        "year": year,
    }


@app.post("/maintenance/apply-penalties")
def apply_late_penalties(
    req: Optional[ApplyPenaltiesRequest] = None,
    user: dict = Depends(require_finance),
):
    as_of = req.as_of_date if req is not None else None
    if as_of and as_of.strip():
        _parse_iso_date(as_of)
    with db_session() as conn:
        updated, total_added, eval_iso = _apply_overdue_penalties_conn(
            conn,
            user["society_id"],
            as_of_date=as_of,
            auto_only=False,
        )
    return {
        "updated": updated,
        "total_penalty_added": total_added,
        "as_of_date": eval_iso,
    }


@app.post("/maintenance/{maintenance_id}/waive-penalty")
def waive_maintenance_penalty(
    maintenance_id: int,
    user: dict = Depends(require_finance),
):
    with db_session() as conn:
        row = conn.execute(
            """
            SELECT id, status, amount, base_amount, penalty_amount
            FROM maintenance
            WHERE id = ? AND society_id = ?
            """,
            (maintenance_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Maintenance record not found")
        if row["status"] == "Paid":
            raise HTTPException(
                status_code=400, detail="Cannot waive penalty on an already paid bill."
            )
        base = float(row["base_amount"] or 0) or max(
            0.0, float(row["amount"] or 0) - float(row["penalty_amount"] or 0)
        )
        conn.execute(
            """
            UPDATE maintenance
            SET amount = ?,
                base_amount = ?,
                penalty_amount = 0,
                penalty_applied_at = NULL
            WHERE id = ?
            """,
            (base, base, maintenance_id),
        )
        conn.commit()
    return {"response": "penalty waived", "amount": base}


@app.post("/maintenance/{maintenance_id}/submit-payment")
def submit_maintenance_payment(
    maintenance_id: int,
    sub: PaymentSubmission,
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        row = conn.execute(
            "SELECT id, houseno, status FROM maintenance WHERE id = ?",
            (maintenance_id,),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Maintenance record not found")
        if user["role"] not in COMMITTEE_ROLES and row["houseno"].upper() != user["houseno"].upper():
            raise HTTPException(
                status_code=403,
                detail="You can only submit payment proof for your own household.",
            )
        if row["status"] == "Paid":
            raise HTTPException(status_code=400, detail="This bill is already marked Paid.")

        conn.execute(
            """
            UPDATE maintenance
            SET status = 'Verifying',
                transaction_id = ?,
                payment_note = ?,
                paid_date = ?
            WHERE id = ?
            """,
            (
                sub.transaction_id.strip(),
                (sub.payment_note or "").strip() or None,
                _today_iso(),
                maintenance_id,
            ),
        )
        conn.commit()
    return {"response": "payment submitted for verification"}


@app.put("/maintenance/{maintenance_id}")
def update_maintenance(
    maintenance_id: int,
    u: MaintenanceUpdate,
    _: dict = Depends(require_finance),
):
    paid_date = u.paid_date
    txn_id = u.transaction_id
    if u.status == "Paid" and not (paid_date or "").strip():
        paid_date = _today_iso()
    elif u.status == "Pending":
        paid_date = None
        txn_id = None

    with db_session() as conn:
        cur = conn.execute(
            """
            UPDATE maintenance
            SET status = ?, paid_date = ?, transaction_id = ?,
                payment_note = CASE WHEN ? = 'Pending' THEN NULL ELSE payment_note END
            WHERE id = ?
            """,
            (u.status, paid_date, txn_id, u.status, maintenance_id),
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Maintenance record not found")
    return {"response": "updated"}


@app.delete("/maintenance/{maintenance_id}")
def delete_maintenance(
    maintenance_id: int,
    _: dict = Depends(require_finance),
):
    with db_session() as conn:
        cur = conn.execute("DELETE FROM maintenance WHERE id = ?", (maintenance_id,))
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Maintenance record not found")
    return {"response": "deleted"}


# ── Society Settings ───────────────────────────────────────────────────────────


@app.get("/settings")
def get_settings(_: dict = Depends(get_current_user)):
    with db_session() as conn:
        row = conn.execute(
            """
            SELECT society_name, upi_id, bank_name, account_number, ifsc_code,
                   default_monthly_fee, due_day, grace_days, late_fee_type,
                   late_fee_value, auto_penalty_enabled
            FROM society_settings
            WHERE id = 1
            """
        ).fetchone()
    d = dict(row)
    d["auto_penalty_enabled"] = bool(d.get("auto_penalty_enabled"))
    return d


@app.put("/settings")
def update_settings(
    u: SocietySettingsUpdate,
    _: dict = Depends(require_finance),
):
    updates = []
    params = []
    for col, val in [
        ("society_name", u.society_name),
        ("upi_id", u.upi_id),
        ("bank_name", u.bank_name),
        ("account_number", u.account_number),
        ("ifsc_code", u.ifsc_code),
    ]:
        if val is not None:
            updates.append(f"{col} = ?")
            params.append(val.strip())
    if u.default_monthly_fee is not None:
        updates.append("default_monthly_fee = ?")
        params.append(u.default_monthly_fee)
    if u.due_day is not None:
        updates.append("due_day = ?")
        params.append(u.due_day)
    if u.grace_days is not None:
        updates.append("grace_days = ?")
        params.append(u.grace_days)
    if u.late_fee_type is not None:
        lt = u.late_fee_type.strip().lower()
        if lt not in ("flat", "percent"):
            raise HTTPException(
                status_code=400,
                detail="late_fee_type must be 'flat' or 'percent'.",
            )
        updates.append("late_fee_type = ?")
        params.append(lt)
    if u.late_fee_value is not None:
        updates.append("late_fee_value = ?")
        params.append(u.late_fee_value)
    if u.auto_penalty_enabled is not None:
        updates.append("auto_penalty_enabled = ?")
        params.append(1 if u.auto_penalty_enabled else 0)

    if not updates:
        raise HTTPException(status_code=400, detail="No settings fields provided")

    with db_session() as conn:
        conn.execute(
            f"UPDATE society_settings SET {', '.join(updates)} WHERE id = 1",
            params,
        )
        conn.commit()
        row = conn.execute(
            """
            SELECT society_name, upi_id, bank_name, account_number, ifsc_code,
                   default_monthly_fee, due_day, grace_days, late_fee_type,
                   late_fee_value, auto_penalty_enabled
            FROM society_settings
            WHERE id = 1
            """
        ).fetchone()
    d = dict(row)
    d["auto_penalty_enabled"] = bool(d.get("auto_penalty_enabled"))
    return d


# ── Expenses & Financial Summary ───────────────────────────────────────────────


@app.get("/expenses")
def get_expenses(
    category: Optional[str] = None,
    limit: Optional[int] = Query(default=None, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    _: dict = Depends(require_committee),
):
    with db_session() as conn:
        where = "WHERE category = ?" if category else ""
        base_params: list = [category] if category else []
        sql = f"SELECT * FROM expenses {where} ORDER BY date DESC, id DESC"
        if limit is not None:
            rows = conn.execute(f"{sql} LIMIT ? OFFSET ?", [*base_params, limit, offset]).fetchall()
        else:
            rows = conn.execute(f"{sql} LIMIT -1 OFFSET ?", [*base_params, offset]).fetchall()
    return [dict(r) for r in rows]


@app.post("/expenses")
def add_expense(
    e: ExpenseCreate,
    user: dict = Depends(require_finance),
):
    expense_date = (e.date or "").strip() or _today_iso()
    with db_session() as conn:
        conn.execute(
            """
            INSERT INTO expenses (title, category, amount, date, paid_to, notes, recorded_by)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            """,
            (
                e.title.strip(),
                e.category.strip() or "Other",
                e.amount,
                expense_date,
                e.paid_to.strip(),
                e.notes.strip(),
                user["familyname"],
            ),
        )
        conn.commit()
    return {"response": "expense recorded"}


@app.delete("/expenses/{expense_id}")
def delete_expense(
    expense_id: int,
    _: dict = Depends(require_finance),
):
    with db_session() as conn:
        cur = conn.execute("DELETE FROM expenses WHERE id = ?", (expense_id,))
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Expense not found")
    return {"response": "deleted"}


@app.get("/finance/summary")
def get_finance_summary(_: dict = Depends(require_committee)):
    with db_session() as conn:
        m_row = conn.execute(
            """
            SELECT
                COALESCE(SUM(amount), 0) AS total_billed,
                COALESCE(SUM(CASE WHEN status = 'Paid' THEN amount ELSE 0 END), 0) AS total_collected,
                COALESCE(SUM(CASE WHEN status != 'Paid' THEN amount ELSE 0 END), 0) AS total_pending,
                COALESCE(SUM(CASE WHEN status = 'Verifying' THEN 1 ELSE 0 END), 0) AS verifying_count
            FROM maintenance
            """
        ).fetchone()
        total_expenses = conn.execute(
            "SELECT COALESCE(SUM(amount), 0) FROM expenses"
        ).fetchone()[0]
        cats = conn.execute(
            """
            SELECT category, COALESCE(SUM(amount), 0) AS total
            FROM expenses
            GROUP BY category
            ORDER BY total DESC
            """
        ).fetchall()

    collected = float(m_row["total_collected"])
    expenses = float(total_expenses)
    return {
        "total_billed": float(m_row["total_billed"]),
        "total_collected": collected,
        "total_pending": float(m_row["total_pending"]),
        "verifying_count": int(m_row["verifying_count"]),
        "total_expenses": expenses,
        "net_balance": collected - expenses,
        "expenses_by_category": [
            {"category": c["category"], "total": float(c["total"])} for c in cats
        ],
    }


# ── Gatekeeper, Visitors & Guest Passes ────────────────────────────────────────


@app.get("/units")
def get_unit_directory(_: dict = Depends(require_guard_or_committee)):
    with db_session() as conn:
        rows = conn.execute(
            "SELECT houseno, familyname FROM members WHERE role = 'member' ORDER BY houseno"
        ).fetchall()
    return [dict(r) for r in rows]


@app.get("/visitors")
def get_visitors(
    status_filter: Optional[str] = Query(default=None, alias="status"),
    limit: Optional[int] = Query(default=None, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    user: dict = Depends(get_current_user),
):
    clauses = []
    params: list = []

    if user["role"] not in (COMMITTEE_ROLES | GUARD_ROLES):
        clauses.append("UPPER(houseno) = UPPER(?)")
        params.append(user["houseno"])

    if status_filter:
        clauses.append("status = ?")
        params.append(status_filter)

    where = f"WHERE {' AND '.join(clauses)}" if clauses else ""
    sql = f"SELECT * FROM visitors {where} ORDER BY id DESC"

    with db_session() as conn:
        if limit is not None:
            rows = conn.execute(f"{sql} LIMIT ? OFFSET ?", [*params, limit, offset]).fetchall()
        else:
            rows = conn.execute(f"{sql} LIMIT -1 OFFSET ?", [*params, offset]).fetchall()
    return [dict(r) for r in rows]


@app.post("/visitors")
def log_walkin_visitor(
    v: VisitorLogCreate,
    user: dict = Depends(require_guard_or_committee),
):
    houseno = v.houseno.strip().upper()
    with db_session() as conn:
        try:
            cur = conn.execute(
                """
                INSERT INTO visitors
                    (houseno, visitor_name, phone, purpose, vehicle_no, status, entry_time, logged_by)
                VALUES (?, ?, ?, ?, ?, 'Inside', ?, ?)
                """,
                (
                    houseno,
                    v.visitor_name.strip(),
                    v.phone.strip(),
                    v.purpose.strip() or "Guest",
                    v.vehicle_no.strip().upper(),
                    _now_stamp(),
                    user["familyname"],
                ),
            )
            conn.commit()
            row = conn.execute(
                "SELECT * FROM visitors WHERE id = ?", (cur.lastrowid,)
            ).fetchone()
            return dict(row)
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=400,
                detail="Referenced house number does not exist",
            ) from exc


@app.post("/visitors/invite")
def invite_guest(
    inv: GuestInviteCreate,
    user: dict = Depends(get_current_user),
):
    if user["role"] in COMMITTEE_ROLES and inv.houseno:
        target_house = inv.houseno.strip().upper()
    else:
        if inv.houseno and inv.houseno.strip().upper() != user["houseno"].upper():
            raise HTTPException(
                status_code=403,
                detail="Residents can only create guest passes for their own unit.",
            )
        target_house = user["houseno"].upper()

    pass_code = f"{secrets.randbelow(900000) + 100000}"
    with db_session() as conn:
        try:
            cur = conn.execute(
                """
                INSERT INTO visitors
                    (houseno, visitor_name, phone, purpose, vehicle_no, pass_code, status, logged_by)
                VALUES (?, ?, ?, ?, ?, ?, 'Expected', ?)
                """,
                (
                    target_house,
                    inv.visitor_name.strip(),
                    inv.phone.strip(),
                    inv.purpose.strip() or "Guest",
                    inv.vehicle_no.strip().upper(),
                    pass_code,
                    user["familyname"],
                ),
            )
            conn.commit()
            row = conn.execute(
                "SELECT * FROM visitors WHERE id = ?", (cur.lastrowid,)
            ).fetchone()
            return dict(row)
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=400,
                detail="Referenced house number does not exist",
            ) from exc


@app.post("/visitors/verify-pass")
def verify_guest_pass(
    req: GuestPassVerify,
    user: dict = Depends(require_guard_or_committee),
):
    code = req.pass_code.strip()
    with db_session() as conn:
        row = conn.execute(
            """
            SELECT * FROM visitors
            WHERE pass_code = ? AND status = 'Expected'
            ORDER BY id DESC
            LIMIT 1
            """,
            (code,),
        ).fetchone()
        if row is None:
            raise HTTPException(
                status_code=404,
                detail="Invalid or already used guest pass code.",
            )
        conn.execute(
            """
            UPDATE visitors
            SET status = 'Inside', entry_time = ?, logged_by = ?
            WHERE id = ?
            """,
            (_now_stamp(), user["familyname"], row["id"]),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM visitors WHERE id = ?", (row["id"],)
        ).fetchone()
    return dict(updated)


@app.put("/visitors/{visitor_id}/checkout")
def checkout_visitor(
    visitor_id: int,
    _: dict = Depends(require_guard_or_committee),
):
    with db_session() as conn:
        cur = conn.execute(
            """
            UPDATE visitors
            SET status = 'Exited', exit_time = ?
            WHERE id = ? AND status = 'Inside'
            """,
            (_now_stamp(), visitor_id),
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(
                status_code=404,
                detail="Active inside visitor not found",
            )
    return {"response": "checked out"}


# ── Vehicle & Parking Registry ─────────────────────────────────────────────────


@app.get("/vehicles")
def get_vehicles(
    q: Optional[str] = None,
    _: dict = Depends(get_current_user),
):
    with db_session() as conn:
        if q and q.strip():
            like = f"%{q.strip()}%"
            rows = conn.execute(
                """
                SELECT v.*, m.familyname
                FROM vehicles v
                JOIN members m ON UPPER(v.houseno) = UPPER(m.houseno)
                WHERE UPPER(v.plate_no) LIKE UPPER(?)
                   OR UPPER(v.houseno) LIKE UPPER(?)
                   OR UPPER(v.parking_slot) LIKE UPPER(?)
                ORDER BY v.houseno, v.plate_no
                """,
                (like, like, like),
            ).fetchall()
        else:
            rows = conn.execute(
                """
                SELECT v.*, m.familyname
                FROM vehicles v
                JOIN members m ON UPPER(v.houseno) = UPPER(m.houseno)
                ORDER BY v.houseno, v.plate_no
                """
            ).fetchall()
    return [dict(r) for r in rows]


@app.post("/vehicles")
def add_vehicle(
    v: VehicleCreate,
    user: dict = Depends(get_current_user),
):
    if user["role"] in COMMITTEE_ROLES and v.houseno:
        target_house = v.houseno.strip().upper()
    else:
        if v.houseno and v.houseno.strip().upper() != user["houseno"].upper():
            raise HTTPException(
                status_code=403,
                detail="Residents can only register vehicles for their own house.",
            )
        target_house = user["houseno"].upper()

    plate = v.plate_no.strip().upper().replace(" ", "")
    with db_session() as conn:
        try:
            cur = conn.execute(
                """
                INSERT INTO vehicles (houseno, plate_no, vehicle_type, model, parking_slot)
                VALUES (?, ?, ?, ?, ?)
                """,
                (
                    target_house,
                    plate,
                    v.vehicle_type.strip() or "4-Wheeler",
                    v.model.strip(),
                    v.parking_slot.strip().upper(),
                ),
            )
            conn.commit()
            return {"id": cur.lastrowid, "plate_no": plate, "houseno": target_house}
        except sqlite3.IntegrityError as exc:
            msg = str(exc).lower()
            if "unique" in msg:
                raise HTTPException(
                    status_code=400,
                    detail=f"Vehicle plate {plate} is already registered",
                ) from exc
            raise HTTPException(
                status_code=400,
                detail="Referenced house number does not exist",
            ) from exc


@app.delete("/vehicles/{vehicle_id}")
def delete_vehicle(
    vehicle_id: int,
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        row = conn.execute(
            "SELECT id, houseno FROM vehicles WHERE id = ?", (vehicle_id,)
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Vehicle not found")
        if (
            user["role"] not in COMMITTEE_ROLES
            and row["houseno"].upper() != user["houseno"].upper()
        ):
            raise HTTPException(
                status_code=403,
                detail="You can only remove your own registered vehicles.",
            )
        conn.execute("DELETE FROM vehicles WHERE id = ?", (vehicle_id,))
        conn.commit()
    return {"response": "deleted"}


# ── Emergency & Society Vendor Contacts ────────────────────────────────────────


@app.get("/contacts")
def get_contacts(_: dict = Depends(get_current_user)):
    with db_session() as conn:
        rows = conn.execute(
            "SELECT * FROM contacts ORDER BY is_emergency DESC, name ASC"
        ).fetchall()
    return [
        {
            "id": r["id"],
            "name": r["name"],
            "role_label": r["role_label"],
            "phone": r["phone"],
            "available_hours": r["available_hours"],
            "is_emergency": bool(r["is_emergency"]),
        }
        for r in rows
    ]


@app.post("/contacts")
def add_contact(c: ContactCreate, _: dict = Depends(require_contacts_manager)):
    with db_session() as conn:
        cur = conn.execute(
            """
            INSERT INTO contacts (name, role_label, phone, available_hours, is_emergency)
            VALUES (?, ?, ?, ?, ?)
            """,
            (
                c.name.strip(),
                c.role_label.strip(),
                c.phone.strip(),
                c.available_hours.strip() or "24x7",
                1 if c.is_emergency else 0,
            ),
        )
        conn.commit()
        return {"id": cur.lastrowid, "response": "contact added"}


@app.delete("/contacts/{contact_id}")
def delete_contact(contact_id: int, _: dict = Depends(require_contacts_manager)):
    with db_session() as conn:
        cur = conn.execute("DELETE FROM contacts WHERE id = ?", (contact_id,))
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Contact not found")
    return {"response": "deleted"}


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


# ── Multi-Society Tenancy, Polls, Amenities & Ops Backup ───────────────────────


@app.get("/societies")
def get_societies():
    with db_session() as conn:
        rows = conn.execute(
            "SELECT id, name, city, created_at FROM societies ORDER BY name ASC"
        ).fetchall()
    return [dict(r) for r in rows]


@app.post("/societies")
def create_society(s: SocietyCreate, _: dict = Depends(require_chairman)):
    sid = s.id.strip().upper().replace(" ", "_")
    with db_session() as conn:
        try:
            conn.execute(
                "INSERT INTO societies (id, name, city, created_at) VALUES (?, ?, ?, ?)",
                (sid, s.name.strip(), s.city.strip(), _today_iso()),
            )
            conn.commit()
            return {"id": sid, "name": s.name.strip(), "city": s.city.strip()}
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=400, detail="Society ID already exists"
            ) from exc


@app.get("/polls")
def get_polls(user: dict = Depends(get_current_user)):
    with db_session() as conn:
        poll_rows = conn.execute(
            """
            SELECT * FROM polls
            WHERE society_id = ?
            ORDER BY is_closed ASC, id DESC
            """,
            (user["society_id"],),
        ).fetchall()

        results = []
        for p in poll_rows:
            options = json.loads(p["options_json"])
            votes = conn.execute(
                "SELECT option_index, houseno FROM poll_votes WHERE poll_id = ?",
                (p["id"],),
            ).fetchall()
            counts = [0] * len(options)
            my_vote = None
            for v in votes:
                idx = v["option_index"]
                if 0 <= idx < len(counts):
                    counts[idx] += 1
                if v["houseno"].upper() == user["houseno"].upper():
                    my_vote = idx

            results.append(
                {
                    "id": p["id"],
                    "question": p["question"],
                    "options": options,
                    "counts": counts,
                    "total_votes": sum(counts),
                    "my_vote": my_vote,
                    "closes_on": p["closes_on"] or "",
                    "created_by": p["created_by"],
                    "created_at": p["created_at"],
                    "is_closed": bool(p["is_closed"]),
                }
            )
    return results


@app.post("/polls")
def create_poll(p: PollCreate, user: dict = Depends(require_governance)):
    cleaned_options = [o.strip() for o in p.options if o.strip()]
    if len(cleaned_options) < 2:
        raise HTTPException(
            status_code=400, detail="At least 2 non-empty poll options are required."
        )
    with db_session() as conn:
        cur = conn.execute(
            """
            INSERT INTO polls (society_id, question, options_json, closes_on, created_by, created_at)
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            (
                user["society_id"],
                p.question.strip(),
                json.dumps(cleaned_options),
                p.closes_on.strip(),
                user["familyname"],
                _today_iso(),
            ),
        )
        conn.commit()
    return {"id": cur.lastrowid, "response": "poll created"}


@app.post("/polls/{poll_id}/vote")
def cast_poll_vote(
    poll_id: int,
    v: PollVoteCreate,
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        poll = conn.execute(
            "SELECT * FROM polls WHERE id = ? AND society_id = ?",
            (poll_id, user["society_id"]),
        ).fetchone()
        if poll is None:
            raise HTTPException(status_code=404, detail="Poll not found")
        if poll["is_closed"]:
            raise HTTPException(status_code=400, detail="This poll is already closed.")

        options = json.loads(poll["options_json"])
        if v.option_index >= len(options):
            raise HTTPException(status_code=400, detail="Invalid option index.")

        try:
            conn.execute(
                """
                INSERT INTO poll_votes (poll_id, houseno, option_index, voted_at)
                VALUES (?, ?, ?, ?)
                """,
                (poll_id, user["houseno"].upper(), v.option_index, _now_stamp()),
            )
            conn.commit()
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=400,
                detail="Your household has already voted in this poll.",
            ) from exc
    return {"response": "vote recorded"}


@app.put("/polls/{poll_id}/close")
def close_poll(poll_id: int, user: dict = Depends(require_governance)):
    with db_session() as conn:
        cur = conn.execute(
            "UPDATE polls SET is_closed = 1 WHERE id = ? AND society_id = ?",
            (poll_id, user["society_id"]),
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Poll not found")
    return {"response": "poll closed"}


@app.delete("/polls/{poll_id}")
def delete_poll(poll_id: int, user: dict = Depends(require_governance)):
    with db_session() as conn:
        cur = conn.execute(
            "DELETE FROM polls WHERE id = ? AND society_id = ?",
            (poll_id, user["society_id"]),
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Poll not found")
    return {"response": "deleted"}


@app.get("/amenities")
def get_amenities(user: dict = Depends(get_current_user)):
    with db_session() as conn:
        rows = conn.execute(
            "SELECT * FROM amenities WHERE society_id = ? ORDER BY name ASC",
            (user["society_id"],),
        ).fetchall()
    return [dict(r) for r in rows]


@app.post("/amenities")
def create_amenity(a: AmenityCreate, user: dict = Depends(require_governance)):
    with db_session() as conn:
        cur = conn.execute(
            """
            INSERT INTO amenities (society_id, name, location, booking_note)
            VALUES (?, ?, ?, ?)
            """,
            (
                user["society_id"],
                a.name.strip(),
                a.location.strip(),
                a.booking_note.strip(),
            ),
        )
        conn.commit()
    return {"id": cur.lastrowid, "response": "amenity added"}


@app.get("/bookings")
def get_bookings(user: dict = Depends(get_current_user)):
    with db_session() as conn:
        rows = conn.execute(
            """
            SELECT b.*, a.name AS amenity_name
            FROM bookings b
            JOIN amenities a ON b.amenity_id = a.id
            WHERE b.society_id = ?
            ORDER BY b.booking_date DESC, b.id DESC
            """,
            (user["society_id"],),
        ).fetchall()
    return [dict(r) for r in rows]


@app.post("/bookings")
def create_booking(b: BookingCreate, user: dict = Depends(get_current_user)):
    b_date = b.booking_date.strip()
    slot = b.time_slot.strip()
    if not b_date or not slot:
        raise HTTPException(status_code=400, detail="Date and time slot are required.")

    with db_session() as conn:
        amenity = conn.execute(
            "SELECT id, name FROM amenities WHERE id = ? AND society_id = ?",
            (b.amenity_id, user["society_id"]),
        ).fetchone()
        if amenity is None:
            raise HTTPException(status_code=404, detail="Amenity not found")

        conflict = conn.execute(
            """
            SELECT id FROM bookings
            WHERE amenity_id = ? AND booking_date = ? AND time_slot = ? AND status != 'Cancelled'
            """,
            (b.amenity_id, b_date, slot),
        ).fetchone()
        if conflict is not None:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"{amenity['name']} is already booked on {b_date} ({slot}).",
            )

        cur = conn.execute(
            """
            INSERT INTO bookings
                (society_id, amenity_id, houseno, booking_date, time_slot, purpose, status, created_at)
            VALUES (?, ?, ?, ?, ?, ?, 'Confirmed', ?)
            """,
            (
                user["society_id"],
                b.amenity_id,
                user["houseno"].upper(),
                b_date,
                slot,
                b.purpose.strip(),
                _now_stamp(),
            ),
        )
        conn.commit()
    return {"id": cur.lastrowid, "response": "booking confirmed"}


@app.delete("/bookings/{booking_id}")
def cancel_booking(booking_id: int, user: dict = Depends(get_current_user)):
    with db_session() as conn:
        row = conn.execute(
            "SELECT id, houseno FROM bookings WHERE id = ? AND society_id = ?",
            (booking_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Booking not found")
        if (
            user["role"] not in GOVERNANCE_ROLES
            and row["houseno"].upper() != user["houseno"].upper()
        ):
            raise HTTPException(
                status_code=403,
                detail="You can only cancel your own household bookings.",
            )
        conn.execute("DELETE FROM bookings WHERE id = ?", (booking_id,))
        conn.commit()
    return {"response": "cancelled"}


@app.post("/admin/backup")
def create_sqlite_backup(_: dict = Depends(require_chairman)):
    os.makedirs(BACKUP_DIR, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    fname = f"society_backup_{stamp}.db"
    dest_path = os.path.join(BACKUP_DIR, fname)

    with db_session() as src_conn:
        dest_conn = sqlite3.connect(dest_path)
        try:
            src_conn.backup(dest_conn)
        finally:
            dest_conn.close()

    size_bytes = os.path.getsize(dest_path)
    return {"filename": fname, "size_bytes": size_bytes}


# ── Daily Domestic Help / Staff Attendance & Ratings ───────────────────────────


def _serialize_staff_row(
    conn: sqlite3.Connection,
    row: sqlite3.Row,
    caller_house: str,
) -> dict:
    sid = row["id"]
    houses = [
        r["houseno"]
        for r in conn.execute(
            "SELECT houseno FROM staff_assignments WHERE staff_id = ? ORDER BY houseno",
            (sid,),
        ).fetchall()
    ]
    rev_agg = conn.execute(
        """
        SELECT COALESCE(AVG(rating), 0) AS avg_rating, COUNT(*) AS review_count
        FROM staff_reviews
        WHERE staff_id = ?
        """,
        (sid,),
    ).fetchone()
    my_rev = conn.execute(
        """
        SELECT rating, comment FROM staff_reviews
        WHERE staff_id = ? AND UPPER(houseno) = UPPER(?)
        """,
        (sid, caller_house),
    ).fetchone()

    return {
        "id": sid,
        "name": row["name"],
        "role_type": row["role_type"],
        "phone": row["phone"] or "",
        "badge_code": row["badge_code"],
        "is_inside": bool(row["is_inside"]),
        "last_checkin": row["last_checkin"],
        "last_checkout": row["last_checkout"],
        "assigned_houses": houses,
        "avg_rating": round(float(rev_agg["avg_rating"]), 1),
        "review_count": int(rev_agg["review_count"]),
        "my_rating": int(my_rev["rating"]) if my_rev else None,
        "my_comment": my_rev["comment"] if my_rev else None,
    }


@app.get("/staff")
def get_staff(
    role: Optional[str] = None,
    mine_only: bool = False,
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        if role and role.strip() and role.strip().lower() != "all":
            rows = conn.execute(
                """
                SELECT * FROM daily_staff
                WHERE society_id = ? AND LOWER(role_type) = LOWER(?)
                ORDER BY is_inside DESC, name ASC
                """,
                (user["society_id"], role.strip()),
            ).fetchall()
        else:
            rows = conn.execute(
                """
                SELECT * FROM daily_staff
                WHERE society_id = ?
                ORDER BY is_inside DESC, name ASC
                """,
                (user["society_id"],),
            ).fetchall()

        result = [_serialize_staff_row(conn, r, user["houseno"]) for r in rows]

    if mine_only:
        caller = user["houseno"].upper()
        result = [
            s for s in result if caller in [h.upper() for h in s["assigned_houses"]]
        ]
    return result


@app.post("/staff")
def add_staff(
    s: StaffCreate,
    user: dict = Depends(require_guard_or_committee),
):
    name = s.name.strip()
    if not name:
        raise HTTPException(status_code=400, detail="Staff name is required.")

    with db_session() as conn:
        badge_code = ""
        for _ in range(10):
            candidate = f"ST-{secrets.randbelow(9000) + 1000}"
            exists = conn.execute(
                "SELECT 1 FROM daily_staff WHERE society_id = ? AND badge_code = ?",
                (user["society_id"], candidate),
            ).fetchone()
            if exists is None:
                badge_code = candidate
                break

        cur = conn.execute(
            """
            INSERT INTO daily_staff
                (society_id, name, role_type, phone, badge_code, is_inside, created_at)
            VALUES (?, ?, ?, ?, ?, 0, ?)
            """,
            (
                user["society_id"],
                name,
                s.role_type.strip() or "Maid",
                s.phone.strip(),
                badge_code,
                _today_iso(),
            ),
        )
        staff_id = cur.lastrowid

        for h in s.houses:
            hn = h.strip().upper()
            if not hn:
                continue
            try:
                conn.execute(
                    "INSERT OR IGNORE INTO staff_assignments (staff_id, houseno) VALUES (?, ?)",
                    (staff_id, hn),
                )
            except sqlite3.IntegrityError as exc:
                raise HTTPException(
                    status_code=400,
                    detail=f"House number {hn} does not exist.",
                ) from exc

        conn.commit()
        row = conn.execute(
            "SELECT * FROM daily_staff WHERE id = ?", (staff_id,)
        ).fetchone()
        return _serialize_staff_row(conn, row, user["houseno"])


@app.delete("/staff/{staff_id}")
def delete_staff(
    staff_id: int,
    user: dict = Depends(require_committee),
):
    with db_session() as conn:
        cur = conn.execute(
            "DELETE FROM daily_staff WHERE id = ? AND society_id = ?",
            (staff_id, user["society_id"]),
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Staff profile not found")
    return {"response": "deleted"}


@app.post("/staff/{staff_id}/assign")
def assign_staff_house(
    staff_id: int,
    req: StaffAssignRequest,
    user: dict = Depends(get_current_user),
):
    if user["role"] in (COMMITTEE_ROLES | GUARD_ROLES) and req.houseno:
        target_house = req.houseno.strip().upper()
    else:
        if req.houseno and req.houseno.strip().upper() != user["houseno"].upper():
            raise HTTPException(
                status_code=403,
                detail="Residents can only assign daily help to their own unit.",
            )
        target_house = user["houseno"].upper()

    with db_session() as conn:
        staff = conn.execute(
            "SELECT id FROM daily_staff WHERE id = ? AND society_id = ?",
            (staff_id, user["society_id"]),
        ).fetchone()
        if staff is None:
            raise HTTPException(status_code=404, detail="Staff profile not found")
        try:
            conn.execute(
                "INSERT OR IGNORE INTO staff_assignments (staff_id, houseno) VALUES (?, ?)",
                (staff_id, target_house),
            )
            conn.commit()
        except sqlite3.IntegrityError as exc:
            raise HTTPException(
                status_code=400,
                detail=f"House number {target_house} does not exist.",
            ) from exc
    return {"response": "assigned", "houseno": target_house}


@app.delete("/staff/{staff_id}/assign/{houseno}")
def unassign_staff_house(
    staff_id: int,
    houseno: str,
    user: dict = Depends(get_current_user),
):
    target_house = houseno.strip().upper()
    if (
        user["role"] not in (COMMITTEE_ROLES | GUARD_ROLES)
        and target_house != user["houseno"].upper()
    ):
        raise HTTPException(
            status_code=403,
            detail="Residents can only unlink daily help from their own unit.",
        )

    with db_session() as conn:
        conn.execute(
            "DELETE FROM staff_assignments WHERE staff_id = ? AND UPPER(houseno) = ?",
            (staff_id, target_house),
        )
        conn.commit()
    return {"response": "unassigned"}


@app.post("/staff/{staff_id}/checkin")
def checkin_staff(
    staff_id: int,
    user: dict = Depends(require_guard_or_committee),
):
    stamp = _now_stamp()
    with db_session() as conn:
        staff = conn.execute(
            "SELECT * FROM daily_staff WHERE id = ? AND society_id = ?",
            (staff_id, user["society_id"]),
        ).fetchone()
        if staff is None:
            raise HTTPException(status_code=404, detail="Staff profile not found")
        if staff["is_inside"]:
            raise HTTPException(
                status_code=400,
                detail=f"{staff['name']} is already checked in.",
            )
        conn.execute(
            """
            UPDATE daily_staff
            SET is_inside = 1, last_checkin = ?
            WHERE id = ?
            """,
            (stamp, staff_id),
        )
        conn.execute(
            """
            INSERT INTO staff_attendance (staff_id, society_id, checkin_time, logged_by)
            VALUES (?, ?, ?, ?)
            """,
            (staff_id, user["society_id"], stamp, user["familyname"]),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM daily_staff WHERE id = ?", (staff_id,)
        ).fetchone()
        return _serialize_staff_row(conn, updated, user["houseno"])


@app.post("/staff/{staff_id}/checkout")
def checkout_staff(
    staff_id: int,
    user: dict = Depends(require_guard_or_committee),
):
    stamp = _now_stamp()
    with db_session() as conn:
        staff = conn.execute(
            "SELECT * FROM daily_staff WHERE id = ? AND society_id = ?",
            (staff_id, user["society_id"]),
        ).fetchone()
        if staff is None:
            raise HTTPException(status_code=404, detail="Staff profile not found")
        if not staff["is_inside"]:
            raise HTTPException(
                status_code=400,
                detail=f"{staff['name']} is not currently checked in.",
            )
        conn.execute(
            """
            UPDATE daily_staff
            SET is_inside = 0, last_checkout = ?
            WHERE id = ?
            """,
            (stamp, staff_id),
        )
        open_log = conn.execute(
            """
            SELECT id FROM staff_attendance
            WHERE staff_id = ? AND checkout_time IS NULL
            ORDER BY id DESC LIMIT 1
            """,
            (staff_id,),
        ).fetchone()
        if open_log is not None:
            conn.execute(
                "UPDATE staff_attendance SET checkout_time = ? WHERE id = ?",
                (stamp, open_log["id"]),
            )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM daily_staff WHERE id = ?", (staff_id,)
        ).fetchone()
        return _serialize_staff_row(conn, updated, user["houseno"])


@app.get("/staff/{staff_id}/attendance")
def get_staff_attendance(
    staff_id: int,
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        staff = conn.execute(
            "SELECT id FROM daily_staff WHERE id = ? AND society_id = ?",
            (staff_id, user["society_id"]),
        ).fetchone()
        if staff is None:
            raise HTTPException(status_code=404, detail="Staff profile not found")
        rows = conn.execute(
            """
            SELECT * FROM staff_attendance
            WHERE staff_id = ?
            ORDER BY id DESC
            LIMIT 30
            """,
            (staff_id,),
        ).fetchall()
    return [dict(r) for r in rows]


@app.post("/staff/{staff_id}/review")
def rate_staff(
    staff_id: int,
    rev: StaffReviewCreate,
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        staff = conn.execute(
            "SELECT id FROM daily_staff WHERE id = ? AND society_id = ?",
            (staff_id, user["society_id"]),
        ).fetchone()
        if staff is None:
            raise HTTPException(status_code=404, detail="Staff profile not found")
        conn.execute(
            """
            INSERT INTO staff_reviews (staff_id, houseno, rating, comment, created_at)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(staff_id, houseno) DO UPDATE SET
                rating = excluded.rating,
                comment = excluded.comment,
                created_at = excluded.created_at
            """,
            (staff_id, user["houseno"].upper(), rev.rating, rev.comment.strip(), _today_iso()),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM daily_staff WHERE id = ?", (staff_id,)
        ).fetchone()
        return _serialize_staff_row(conn, updated, user["houseno"])


# ── In-App Panic / Emergency SOS Alert Broadcast ─────────────────────────────


class SosCreateRequest(BaseModel):
    category: str = "Security"
    note: str = ""


def _serialize_sos_row(row: sqlite3.Row) -> dict:
    return {
        "id": row["id"],
        "society_id": row["society_id"],
        "houseno": row["houseno"],
        "familyname": row["familyname"],
        "category": row["category"],
        "note": row["note"] or "",
        "status": row["status"],
        "created_at": row["created_at"],
        "acknowledged_by": row["acknowledged_by"],
        "acknowledged_at": row["acknowledged_at"],
        "resolved_by": row["resolved_by"],
        "resolved_at": row["resolved_at"],
    }


@app.get("/sos")
def list_sos_alerts(
    status: Optional[str] = None,
    user: dict = Depends(get_current_user),
):
    is_privileged = user["role"] in (COMMITTEE_ROLES | GUARD_ROLES)
    params: list = [user["society_id"]]
    where_clauses = ["society_id = ?"]

    if not is_privileged:
        where_clauses.append(
            "(UPPER(houseno) = UPPER(?) OR status IN ('Active', 'Acknowledged'))"
        )
        params.append(user["houseno"])

    if status and status.strip():
        where_clauses.append("status = ?")
        params.append(status.strip())

    where_sql = " AND ".join(where_clauses)
    with db_session() as conn:
        rows = conn.execute(
            f"""
            SELECT * FROM sos_alerts
            WHERE {where_sql}
            ORDER BY
                CASE status
                    WHEN 'Active' THEN 0
                    WHEN 'Acknowledged' THEN 1
                    ELSE 2
                END,
                id DESC
            LIMIT 50
            """,
            params,
        ).fetchall()
    return [_serialize_sos_row(r) for r in rows]


@app.post("/sos")
def trigger_sos_alert(
    req: SosCreateRequest,
    user: dict = Depends(get_current_user),
):
    category = (req.category.strip() or "Security")[:40]
    note = req.note.strip()[:240]
    stamp = _now_stamp()

    with db_session() as conn:
        cur = conn.execute(
            """
            INSERT INTO sos_alerts
                (society_id, houseno, familyname, category, note, status, created_at)
            VALUES (?, ?, ?, ?, ?, 'Active', ?)
            """,
            (
                user["society_id"],
                user["houseno"],
                user["familyname"],
                category,
                note,
                stamp,
            ),
        )
        alert_id = cur.lastrowid
        conn.commit()
        row = conn.execute(
            "SELECT * FROM sos_alerts WHERE id = ?", (alert_id,)
        ).fetchone()
    return _serialize_sos_row(row)


@app.put("/sos/{alert_id}/acknowledge")
def acknowledge_sos_alert(
    alert_id: int,
    user: dict = Depends(require_guard_or_committee),
):
    stamp = _now_stamp()
    with db_session() as conn:
        row = conn.execute(
            "SELECT * FROM sos_alerts WHERE id = ? AND society_id = ?",
            (alert_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="SOS alert not found")
        if row["status"] == "Resolved":
            raise HTTPException(
                status_code=400, detail="Alert is already resolved."
            )
        conn.execute(
            """
            UPDATE sos_alerts
            SET status = 'Acknowledged',
                acknowledged_by = ?,
                acknowledged_at = ?
            WHERE id = ?
            """,
            (user["familyname"], stamp, alert_id),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM sos_alerts WHERE id = ?", (alert_id,)
        ).fetchone()
    return _serialize_sos_row(updated)


@app.put("/sos/{alert_id}/resolve")
def resolve_sos_alert(
    alert_id: int,
    user: dict = Depends(get_current_user),
):
    stamp = _now_stamp()
    with db_session() as conn:
        row = conn.execute(
            "SELECT * FROM sos_alerts WHERE id = ? AND society_id = ?",
            (alert_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="SOS alert not found")

        is_owner = row["houseno"].upper() == user["houseno"].upper()
        if user["role"] not in (COMMITTEE_ROLES | GUARD_ROLES) and not is_owner:
            raise HTTPException(
                status_code=403,
                detail="Only security, committee, or the raising household can resolve this alert.",
            )
        if row["status"] == "Resolved":
            return _serialize_sos_row(row)

        conn.execute(
            """
            UPDATE sos_alerts
            SET status = 'Resolved',
                resolved_by = ?,
                resolved_at = ?
            WHERE id = ?
            """,
            (user["familyname"], stamp, alert_id),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM sos_alerts WHERE id = ?", (alert_id,)
        ).fetchone()
    return _serialize_sos_row(updated)


# ── Society Document Vault / Bylaws Repository ────────────────────────────────


@app.get("/documents")
def list_society_documents(
    category: Optional[str] = None,
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        if category and category.strip():
            rows = conn.execute(
                """
                SELECT * FROM society_documents
                WHERE society_id = ? AND category = ?
                ORDER BY id DESC
                """,
                (user["society_id"], category.strip()),
            ).fetchall()
        else:
            rows = conn.execute(
                """
                SELECT * FROM society_documents
                WHERE society_id = ?
                ORDER BY id DESC
                """,
                (user["society_id"],),
            ).fetchall()
    return [dict(r) for r in rows]


@app.post("/documents")
async def upload_society_document(
    title: str = Form(...),
    category: str = Form("Bylaws"),
    description: str = Form(""),
    file: UploadFile = File(...),
    user: dict = Depends(require_committee),
):
    clean_category = (category.strip() or "Bylaws")[:40]
    if user["role"] not in GOVERNANCE_ROLES:
        if not (user["role"] in FINANCE_ROLES and clean_category == "Audit Reports"):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Treasurers can publish Audit Reports only; Bylaws and circulars require Secretary or Chairman.",
            )

    clean_title = title.strip()[:120]
    if not clean_title:
        raise HTTPException(status_code=400, detail="Document title is required.")

    orig_name = os.path.basename(file.filename or "") or "document.pdf"
    ext = os.path.splitext(orig_name)[1].lower()
    if ext not in ALLOWED_DOC_EXTS:
        raise HTTPException(
            status_code=400,
            detail="Unsupported file type. Allowed: PDF, PNG, JPG, WEBP, TXT, DOC, DOCX.",
        )

    data = await file.read()
    if not data or len(data) > MAX_DOC_BYTES:
        raise HTTPException(
            status_code=400,
            detail="Document file must be non-empty and under 10 MB.",
        )

    os.makedirs(UPLOAD_DIR, exist_ok=True)
    stored_name = f"doc_{uuid.uuid4().hex[:12]}{ext}"
    dest = os.path.join(UPLOAD_DIR, stored_name)
    with open(dest, "wb") as f:
        f.write(data)

    file_url = f"/uploads/{stored_name}"
    with db_session() as conn:
        cur = conn.execute(
            """
            INSERT INTO society_documents
                (society_id, title, category, description, file_name, file_url, file_size, uploaded_by, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                user["society_id"],
                clean_title,
                (category.strip() or "Bylaws")[:40],
                description.strip()[:400],
                orig_name,
                file_url,
                len(data),
                user["familyname"],
                _today_iso(),
            ),
        )
        doc_id = cur.lastrowid
        conn.commit()
        row = conn.execute(
            "SELECT * FROM society_documents WHERE id = ?", (doc_id,)
        ).fetchone()
    return dict(row)


@app.delete("/documents/{doc_id}")
def delete_society_document(
    doc_id: int,
    user: dict = Depends(require_committee),
):
    with db_session() as conn:
        row = conn.execute(
            "SELECT id, category, file_url FROM society_documents WHERE id = ? AND society_id = ?",
            (doc_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Document not found")
        if user["role"] not in GOVERNANCE_ROLES:
            if not (user["role"] in FINANCE_ROLES and row["category"] == "Audit Reports"):
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="Only Governance roles (or Treasurer for Audit Reports) can delete this document.",
                )
        conn.execute(
            "DELETE FROM society_documents WHERE id = ?", (doc_id,)
        )
        conn.commit()

    fname = os.path.basename(row["file_url"] or "")
    if fname:
        path = os.path.join(UPLOAD_DIR, fname)
        if os.path.isfile(path):
            os.remove(path)
    return {"response": "deleted"}


# ── Asset & AMC Renewal Tracker ───────────────────────────────────────────────


class AssetCreate(BaseModel):
    name: str = Field(min_length=2)
    category: str = "Lift"
    location: str = ""
    vendor_name: str = Field(min_length=2)
    vendor_phone: str = ""
    amc_start: str = ""
    amc_end: str
    annual_cost: float = Field(default=0, ge=0)
    last_service_on: str = ""
    next_service_on: str = ""
    notes: str = ""


class AssetUpdate(BaseModel):
    name: Optional[str] = None
    category: Optional[str] = None
    location: Optional[str] = None
    vendor_name: Optional[str] = None
    vendor_phone: Optional[str] = None
    amc_start: Optional[str] = None
    amc_end: Optional[str] = None
    annual_cost: Optional[float] = Field(default=None, ge=0)
    last_service_on: Optional[str] = None
    next_service_on: Optional[str] = None
    notes: Optional[str] = None


class AssetServiceLogRequest(BaseModel):
    service_date: Optional[str] = None
    next_service_on: Optional[str] = None
    notes: str = ""


def _parse_iso_date(value: str):
    cleaned = (value or "").strip()
    if not cleaned:
        return None
    try:
        return datetime.strptime(cleaned, "%Y-%m-%d").date()
    except ValueError as exc:
        raise HTTPException(
            status_code=400,
            detail=f"Invalid date '{cleaned}'. Expected YYYY-MM-DD.",
        ) from exc


def _serialize_asset_row(row: sqlite3.Row) -> dict:
    today = datetime.now().date()
    days_to_expiry: Optional[int] = None
    amc_status = "Active"
    try:
        end_dt = datetime.strptime((row["amc_end"] or "").strip(), "%Y-%m-%d").date()
        days_to_expiry = (end_dt - today).days
        if days_to_expiry < 0:
            amc_status = "Expired"
        elif days_to_expiry <= 30:
            amc_status = "Expiring Soon"
        else:
            amc_status = "Active"
    except ValueError:
        amc_status = "Active"

    service_due = False
    next_svc = (row["next_service_on"] or "").strip()
    if next_svc:
        try:
            svc_dt = datetime.strptime(next_svc, "%Y-%m-%d").date()
            service_due = svc_dt <= today
        except ValueError:
            service_due = False

    return {
        "id": row["id"],
        "society_id": row["society_id"],
        "name": row["name"],
        "category": row["category"],
        "location": row["location"] or "",
        "vendor_name": row["vendor_name"],
        "vendor_phone": row["vendor_phone"] or "",
        "amc_start": row["amc_start"] or "",
        "amc_end": row["amc_end"],
        "annual_cost": float(row["annual_cost"] or 0),
        "last_service_on": row["last_service_on"] or "",
        "next_service_on": next_svc,
        "notes": row["notes"] or "",
        "created_at": row["created_at"],
        "days_to_expiry": days_to_expiry,
        "amc_status": amc_status,
        "service_due": service_due,
    }


@app.get("/assets")
def list_assets(
    category: Optional[str] = None,
    status_filter: Optional[str] = Query(default=None, alias="status"),
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        if category and category.strip():
            rows = conn.execute(
                """
                SELECT * FROM society_assets
                WHERE society_id = ? AND category = ?
                ORDER BY amc_end ASC, name ASC
                """,
                (user["society_id"], category.strip()),
            ).fetchall()
        else:
            rows = conn.execute(
                """
                SELECT * FROM society_assets
                WHERE society_id = ?
                ORDER BY amc_end ASC, name ASC
                """,
                (user["society_id"],),
            ).fetchall()

    serialized = [_serialize_asset_row(r) for r in rows]
    if status_filter and status_filter.strip():
        want = status_filter.strip()
        if want == "Attention":
            serialized = [
                a
                for a in serialized
                if a["amc_status"] in ("Expired", "Expiring Soon") or a["service_due"]
            ]
        else:
            serialized = [a for a in serialized if a["amc_status"] == want]
    return serialized


@app.post("/assets")
def create_asset(
    a: AssetCreate,
    user: dict = Depends(require_assets_manager),
):
    _parse_iso_date(a.amc_end)
    if a.amc_start.strip():
        _parse_iso_date(a.amc_start)
    if a.last_service_on.strip():
        _parse_iso_date(a.last_service_on)
    if a.next_service_on.strip():
        _parse_iso_date(a.next_service_on)

    with db_session() as conn:
        cur = conn.execute(
            """
            INSERT INTO society_assets
                (society_id, name, category, location, vendor_name, vendor_phone,
                 amc_start, amc_end, annual_cost, last_service_on, next_service_on, notes, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                user["society_id"],
                a.name.strip()[:100],
                (a.category.strip() or "Lift")[:40],
                a.location.strip()[:80],
                a.vendor_name.strip()[:100],
                a.vendor_phone.strip()[:30],
                a.amc_start.strip(),
                a.amc_end.strip(),
                float(a.annual_cost),
                a.last_service_on.strip(),
                a.next_service_on.strip(),
                a.notes.strip()[:300],
                _today_iso(),
            ),
        )
        asset_id = cur.lastrowid
        conn.commit()
        row = conn.execute(
            "SELECT * FROM society_assets WHERE id = ?", (asset_id,)
        ).fetchone()
    return _serialize_asset_row(row)


@app.put("/assets/{asset_id}")
def update_asset(
    asset_id: int,
    u: AssetUpdate,
    user: dict = Depends(require_assets_manager),
):
    fields = u.model_fields_set
    updates = []
    params = []

    str_cols = {
        "name": 100,
        "category": 40,
        "location": 80,
        "vendor_name": 100,
        "vendor_phone": 30,
        "notes": 300,
    }
    for col, max_len in str_cols.items():
        if col in fields and getattr(u, col) is not None:
            val = getattr(u, col).strip()[:max_len]
            if col in ("name", "vendor_name") and not val:
                raise HTTPException(status_code=400, detail=f"{col} cannot be empty.")
            updates.append(f"{col} = ?")
            params.append(val)

    for date_col in ("amc_start", "amc_end", "last_service_on", "next_service_on"):
        if date_col in fields and getattr(u, date_col) is not None:
            raw = getattr(u, date_col).strip()
            if date_col == "amc_end" or raw:
                _parse_iso_date(raw)
            updates.append(f"{date_col} = ?")
            params.append(raw)

    if "annual_cost" in fields and u.annual_cost is not None:
        updates.append("annual_cost = ?")
        params.append(float(u.annual_cost))

    if not updates:
        raise HTTPException(status_code=400, detail="No fields provided to update")

    with db_session() as conn:
        row = conn.execute(
            "SELECT id FROM society_assets WHERE id = ? AND society_id = ?",
            (asset_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Asset not found")
        params.append(asset_id)
        conn.execute(
            f"UPDATE society_assets SET {', '.join(updates)} WHERE id = ?",
            params,
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM society_assets WHERE id = ?", (asset_id,)
        ).fetchone()
    return _serialize_asset_row(updated)


@app.post("/assets/{asset_id}/service")
def log_asset_service(
    asset_id: int,
    req: AssetServiceLogRequest,
    user: dict = Depends(require_assets_manager),
):
    svc_date = (req.service_date or "").strip() or _today_iso()
    _parse_iso_date(svc_date)
    next_svc = (req.next_service_on or "").strip()
    if next_svc:
        _parse_iso_date(next_svc)

    with db_session() as conn:
        row = conn.execute(
            "SELECT * FROM society_assets WHERE id = ? AND society_id = ?",
            (asset_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Asset not found")
        updated_notes = (req.notes or "").strip()[:300] or (row["notes"] or "")
        conn.execute(
            """
            UPDATE society_assets
            SET last_service_on = ?,
                next_service_on = ?,
                notes = ?
            WHERE id = ?
            """,
            (svc_date, next_svc, updated_notes, asset_id),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM society_assets WHERE id = ?", (asset_id,)
        ).fetchone()
    return _serialize_asset_row(updated)


@app.delete("/assets/{asset_id}")
def delete_asset(
    asset_id: int,
    user: dict = Depends(require_assets_manager),
):
    with db_session() as conn:
        cur = conn.execute(
            "DELETE FROM society_assets WHERE id = ? AND society_id = ?",
            (asset_id, user["society_id"]),
        )
        conn.commit()
        if cur.rowcount == 0:
            raise HTTPException(status_code=404, detail="Asset not found")
    return {"response": "deleted"}


# ── Resident Marketplace / Classifieds & Lost-and-Found ──────────────────────


class MarketplaceCreate(BaseModel):
    listing_type: str = "For Sale"
    title: str = Field(min_length=2)
    description: str = ""
    price: float = Field(default=0, ge=0)
    contact_phone: str = ""


class MarketplaceStatusUpdate(BaseModel):
    status: str


ALLOWED_LISTING_TYPES = {"For Sale", "Giveaway", "Lost & Found", "Carpool", "Services"}
ALLOWED_LISTING_STATUSES = {"Open", "Claimed", "Closed"}


@app.get("/marketplace")
def list_marketplace_posts(
    listing_type: Optional[str] = None,
    status_filter: Optional[str] = Query(default=None, alias="status"),
    user: dict = Depends(get_current_user),
):
    clauses = ["society_id = ?"]
    params: list = [user["society_id"]]
    if listing_type and listing_type.strip():
        clauses.append("listing_type = ?")
        params.append(listing_type.strip())
    if status_filter and status_filter.strip():
        clauses.append("status = ?")
        params.append(status_filter.strip())

    where_sql = " AND ".join(clauses)
    with db_session() as conn:
        rows = conn.execute(
            f"""
            SELECT * FROM marketplace_posts
            WHERE {where_sql}
            ORDER BY CASE status WHEN 'Open' THEN 0 ELSE 1 END, id DESC
            """,
            params,
        ).fetchall()
    return [dict(r) for r in rows]


@app.post("/marketplace")
def create_marketplace_post(
    p: MarketplaceCreate,
    user: dict = Depends(get_current_user),
):
    ltype = p.listing_type.strip()
    if ltype not in ALLOWED_LISTING_TYPES:
        raise HTTPException(
            status_code=400,
            detail="Unsupported listing type.",
        )

    with db_session() as conn:
        cur = conn.execute(
            """
            INSERT INTO marketplace_posts
                (society_id, houseno, familyname, listing_type, title, description, price, contact_phone, status, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'Open', ?)
            """,
            (
                user["society_id"],
                user["houseno"],
                user["familyname"],
                ltype,
                p.title.strip()[:100],
                p.description.strip()[:400],
                float(p.price or 0),
                p.contact_phone.strip()[:30],
                _today_iso(),
            ),
        )
        post_id = cur.lastrowid
        conn.commit()
        row = conn.execute(
            "SELECT * FROM marketplace_posts WHERE id = ?", (post_id,)
        ).fetchone()
    return dict(row)


@app.put("/marketplace/{post_id}/status")
def update_marketplace_post_status(
    post_id: int,
    u: MarketplaceStatusUpdate,
    user: dict = Depends(get_current_user),
):
    new_status = u.status.strip().title()
    if new_status not in ALLOWED_LISTING_STATUSES:
        raise HTTPException(status_code=400, detail="Invalid listing status")

    with db_session() as conn:
        row = conn.execute(
            "SELECT * FROM marketplace_posts WHERE id = ? AND society_id = ?",
            (post_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Listing not found")
        if (
            user["role"] not in OPERATIONS_ROLES
            and row["houseno"].upper() != user["houseno"].upper()
        ):
            raise HTTPException(
                status_code=403,
                detail="Only the listing owner or operations committee can update this post.",
            )
        conn.execute(
            "UPDATE marketplace_posts SET status = ? WHERE id = ?",
            (new_status, post_id),
        )
        conn.commit()
        updated = conn.execute(
            "SELECT * FROM marketplace_posts WHERE id = ?", (post_id,)
        ).fetchone()
    return dict(updated)


@app.delete("/marketplace/{post_id}")
def delete_marketplace_post(
    post_id: int,
    user: dict = Depends(get_current_user),
):
    with db_session() as conn:
        row = conn.execute(
            "SELECT id, houseno FROM marketplace_posts WHERE id = ? AND society_id = ?",
            (post_id, user["society_id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Listing not found")
        if (
            user["role"] not in OPERATIONS_ROLES
            and row["houseno"].upper() != user["houseno"].upper()
        ):
            raise HTTPException(
                status_code=403,
                detail="Only the listing owner or operations committee can delete this post.",
            )
        conn.execute("DELETE FROM marketplace_posts WHERE id = ?", (post_id,))
        conn.commit()
    return {"response": "deleted"}
