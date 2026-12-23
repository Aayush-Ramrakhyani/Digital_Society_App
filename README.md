# Griha — Housing Society Management Platform

> One app for everything a housing society runs on — for committees, residents, and gate security.

**Griha** is a full-stack society-management platform. A Flutter app (Android, iOS, Web, desktop) talks to a Python **FastAPI** backend secured with JWT authentication and role-based access control. It handles the complete life of a society: residents and their families, notices, complaints, maintenance billing and UPI collection, society finances, gate and visitor management, domestic staff, emergency SOS, documents, shared assets, a resident marketplace, polls, and amenity bookings.

Originally built for **TOPS Technologies** as part of an internship contract (May 2024), and since expanded into a multi-module, multi-society platform.

---

## Real-World Impact

This app was not just built — it was deployed and actively used across Ahmedabad.

| | |
|--|--|
| 🏘️ Societies onboarded | **~15 housing societies** |
| 🏠 Households using the app | **500+** |
| 📍 Region | Ahmedabad, Gujarat, India |

Deployment involved visiting societies in person, demonstrating the app to committee members, onboarding residents, and setting up the backend for each property.

---

## Roles

Four roles, each with a purpose-built experience and server-enforced permissions:

| Role | Home tabs |
|------|-----------|
| **Committee** — Chairman · Secretary · Treasurer | Dashboard · Members · Complaints · Notices · Fees (plus finances, settings, gate, staff, assets, documents, polls & backups) |
| **Member** (resident) | Notices · Complaints · Dues · Gate · Profile (plus Community Hub & SOS) |
| **Guard** (gate security) | Gate Desk · Daily Help · Vehicles · Contacts |

Permissions are enforced on the backend: residents can only touch their own household's data; committee-only and guard-or-committee endpoints are protected by role dependencies.

---

## Features

### Residents & Directory
- Manage households and family members (name, contact, age, gender); `totalmembers` is kept in sync automatically.
- Profile view of house number, family name, and members.

### Notices
- Committee posts, edits, and removes society-wide announcements.
- Cached on-device so residents can still read them when offline.

### Complaints
- File a complaint, **attach a photo** as proof, and track status (Pending → In Progress → Resolved).
- Committee records the action taken and feedback.
- **Escalation** — residents can escalate an unresolved complaint with a note.
- **Satisfaction rating** — once resolved, the raising household can rate and review the resolution.

### Maintenance & Payments
- Bill a single house or **bulk-bill** the whole society for a month.
- Residents **pay via their UPI app** (one-tap deep link using the society's UPI ID) and **submit the payment** proof (transaction ID) → status `Verifying` → committee confirms → `Paid`.
- **Digital receipts** — each paid bill flips to a shareable receipt with one-tap clipboard export; bills show the base amount plus any late fee separately.
- **Late-fee penalties** — configurable due day, grace period, and flat or percentage late fee; apply automatically or on demand, with per-bill **penalty waiver**.
- Duplicate billing blocked by a unique (house, month, year) index.
- **Export the ledger to CSV**.

### Finances
- Expense tracking by category, plus a finance summary: billed vs. collected vs. pending, total expenses, and net balance.
- Society settings: name, UPI ID, bank details, default monthly fee, and penalty rules.

### Gate, Visitors & Vehicles
- Unit directory for the gate desk.
- Log walk-in visitors, or residents can **pre-invite guests with a one-time pass code** that the guard verifies on arrival; visitor check-out.
- Vehicle & parking registry with unique number-plate enforcement.
- Emergency & vendor contact directory (cached offline).

### Domestic Staff / Daily Help
- Staff profiles (maid, cook, driver, etc.) with auto-generated badge codes.
- Assign staff to specific households; guard/committee **check-in / check-out** with a full attendance log.
- Residents **rate and review** the staff who serve their unit.

### Emergency SOS
- Any resident can trigger an in-app **panic/SOS alert** (categorised, with a note).
- Alert broadcasts to guard and committee, who **acknowledge** and **resolve** it; lifecycle timestamps are tracked.

### Community Hub
- **Polls & AGM voting** — committee creates/closes polls; one vote per household with live result bars.
- **Amenity bookings** — reserve shared spaces (clubhouse, lawn) with server-side date/slot conflict checks.
- **Document Vault** — committee uploads society bylaws and documents (PDF/image/doc, up to 10 MB) for residents to download.
- **Marketplace** — resident classifieds: For Sale, Giveaway, Lost & Found, Carpool, and Services, with Open/Claimed/Closed status.
- **Asset & AMC tracker** — shared assets (lifts, pumps, gensets) with vendor info, AMC expiry status (Active / Expiring Soon / Expired), service logs, and annual cost.

### Platform
- Live committee dashboard stats.
- **Multi-society tenancy** — one backend serves many societies, partitioned by `society_id`.
- One-click SQLite backup.
- Light/dark theme (persisted), 3D UI animations, shimmer loading states, and graceful offline/error states.

---

## Tech Stack

| Layer | Technology |
|-------|------------|
| App | Flutter · Dart · Material 3 · Google Fonts |
| Networking / State | `http`, `shared_preferences` (session + offline cache), `url_launcher`, `intl` |
| Backend | Python · FastAPI · Uvicorn |
| Auth | JWT (HS256, PyJWT) · bcrypt password hashing |
| Database | SQLite (with Alembic migrations) |
| Testing | `pytest` + `httpx` (backend) · `flutter_test` (frontend) |

---

## Security & Architecture Highlights

- **JWT authentication** with bcrypt-hashed passwords; any legacy plaintext passwords are transparently re-hashed on login.
- **Role-based access control** — committee / guard / member dependencies guard every sensitive endpoint; residents are scoped to their own household.
- **Forced password change** — seeded accounts carry a `must_change_password` flag on first login.
- **Multi-society tenancy** — records are partitioned by `society_id` across every module.
- **Offline resilience** — the app persists the session and caches notices/contacts so users aren't locked out when the server is unreachable; expired sessions redirect to login automatically.
- **File handling** — complaint photos (≤5 MB) and vault documents (≤10 MB) are validated by type and size and served from the backend.
- **Configurable** via environment variables / a `.env` file (JWT secret, CORS origins, token lifetime, default seed passwords).
- **Schema migrations** — Alembic plus defensive auto-migration in `init_db()` keep older databases compatible.

---

## Getting Started

### 1. Backend (FastAPI)

```bash
cd backend
pip install -r requirements.txt
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

On Windows you can simply run `backend\run_server.bat`.

- API runs at `http://localhost:8000`
- Interactive API docs at `http://localhost:8000/docs`

**Optional configuration** — create `backend/.env`:

```env
GRIHA_JWT_SECRET=replace-with-a-long-random-secret
GRIHA_TOKEN_EXPIRE_MINUTES=1440
GRIHA_CORS_ORIGINS=http://localhost:3000,http://localhost:8080
GRIHA_DEFAULT_CHAIRMAN_PW=chairman123
```

> If `GRIHA_JWT_SECRET` is unset, a development fallback secret is used (fine for local dev, **not** for production).

### 2. Flutter App

```bash
flutter pub get
flutter run
```

Point the app at your backend with a compile-time define (or change it in-app via the server-URL setting):

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
```

| Run target | Base URL |
|------------|----------|
| Flutter Web / Windows desktop | `http://localhost:8000` (default) |
| Android emulator | `http://10.0.2.2:8000` |
| Physical device | `http://<your-PC-LAN-IP>:8000` |

---

## Default Accounts

The backend seeds these accounts on first run (each flagged to change its password at first login):

| Role | House No. | Password |
|------|-----------|----------|
| Chairman | `C001` | `chairman123` |
| Secretary | `S001` | `secretary123` |
| Treasurer | `T001` | `treasurer123` |
| Guard | `G001` | `guard123` |

Resident/member households are created from the committee panel (**Add Member**), each with its own house number and password. Default passwords can be overridden via environment variables.

---

## Testing

```bash
# Backend
cd backend && pytest

# Frontend
flutter test
```

The Flutter `ApiService` accepts an injectable `http.Client`, so networking tests run fully offline.

---

## License

This project was built as part of an internship at **TOPS Technologies**. Released under the MIT License — see the `LICENSE` file.

> Want to use it, adapt it, or collaborate? Reach out:
> **aayushr7777@gmail.com**
