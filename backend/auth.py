"""Authentication, password hashing, and JWT utilities for Griha API."""

from datetime import datetime, timedelta, timezone
import hmac
import logging
import os
from typing import Any, Dict

import bcrypt
from dotenv import load_dotenv
from fastapi import HTTPException, status
import jwt

load_dotenv(os.path.join(os.path.dirname(__file__), ".env"))

logger = logging.getLogger("griha.auth")

COMMITTEE_ROLES = frozenset({
    "chairman",
    "secretary",
    "treasurer",
    "joint_secretary",
    "facility",
})
CHAIRMAN_ROLES = frozenset({"chairman"})
ADMIN_ROLES = frozenset({"chairman", "secretary"})
FINANCE_ROLES = frozenset({"chairman", "treasurer"})
GOVERNANCE_ROLES = frozenset({"chairman", "secretary", "joint_secretary"})
OPERATIONS_ROLES = frozenset({"chairman", "secretary", "joint_secretary", "facility"})
ASSET_ROLES = frozenset({"chairman", "secretary", "treasurer", "facility"})
CONTACTS_ROLES = frozenset({"chairman", "secretary", "facility"})
GUARD_ROLES = frozenset({"guard"})
ALL_ROLES = COMMITTEE_ROLES | GUARD_ROLES | {"member"}
JWT_ALGORITHM = "HS256"
TOKEN_EXPIRE_MINUTES = int(os.getenv("GRIHA_TOKEN_EXPIRE_MINUTES", "1440"))

_DEV_FALLBACK_SECRET = "griha-local-dev-secret-change-in-production-32b"
_configured_secret = os.getenv("GRIHA_JWT_SECRET", "").strip()
if not _configured_secret:
    logger.warning(
        "GRIHA_JWT_SECRET is not set; using development fallback secret."
    )
JWT_SECRET = _configured_secret or _DEV_FALLBACK_SECRET


def is_bcrypt_hash(value: str) -> bool:
    """Return True if [value] already looks like a standard bcrypt hash."""
    return value.startswith(("$2a$", "$2b$", "$2y$")) and len(value) >= 59


def hash_password(plain: str) -> str:
    """Hash a plaintext password using bcrypt."""
    return bcrypt.hashpw(plain.encode("utf-8"), bcrypt.gensalt()).decode("utf-8")


def verify_password(plain: str, stored: str) -> bool:
    """Verify a plaintext password against a stored bcrypt hash (or legacy value)."""
    if not plain or not stored:
        return False
    if is_bcrypt_hash(stored):
        try:
            return bcrypt.checkpw(plain.encode("utf-8"), stored.encode("utf-8"))
        except ValueError:
            return False
    return hmac.compare_digest(plain, stored)


def create_access_token(
    *,
    houseno: str,
    role: str,
    familyname: str,
    society_id: str = "DEFAULT",
    expires_minutes: int = TOKEN_EXPIRE_MINUTES,
) -> str:
    """Generate a signed HS256 JWT for an authenticated society user."""
    now = datetime.now(timezone.utc)
    payload: Dict[str, Any] = {
        "sub": houseno,
        "role": role,
        "familyname": familyname,
        "society_id": society_id,
        "iat": now,
        "exp": now + timedelta(minutes=expires_minutes),
    }
    return jwt.encode(payload, JWT_SECRET, algorithm=JWT_ALGORITHM)


def decode_access_token(token: str) -> Dict[str, Any]:
    """Validate and decode a Bearer JWT, raising HTTP 401 on failure."""
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALGORITHM])
    except jwt.ExpiredSignatureError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Session expired. Please sign in again.",
        ) from exc
    except jwt.InvalidTokenError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authentication token.",
        ) from exc

    if not payload.get("sub"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid authentication token.",
        )
    return payload
