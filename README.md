# Griha — Housing Society Management Platform

> Simplifying society management for committees, residents, and gate security — from a single app.

**Griha** is a full-stack housing-society platform. A Flutter app talks to a Python **FastAPI** backend secured with JWT authentication and role-based access control. It runs day-to-day society operations end to end: residents and their families, notices, complaints (with photo proof), maintenance billing and UPI collection, society finances, gate/visitor management, vehicles, amenity bookings, community polls, and more.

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

Griha ships four roles, each with a purpose-built experience and server-enforced permissions:

| Role | Access |
|------|--------|
| **Committee** — Chairman · Secretary · Treasurer | Full admin panel: members, complaints, notices, maintenance, finances, gate, polls, amenities, settings, backups |
| **Member** (resident) | Household-focused view: notices, file/track complaints, dues & UPI payment, family profile, community hub |
| **Guard** (gate security) | Gate directory, visitor check-in/out, guest-pass verification |

Access is enforced on the backend — residents can only touch their own household's data; committee-only and guard-only endpoints are protected by role dependencies.

---

## Features

### Member
| Area | What it does |
|------|--------------|
| **Notices** | Read society announcements (cached for offline viewing) |
| **Complaints** | File a complaint, attach a photo, track status, read committee action & feedback |
| **Dues** | View maintenance bills; submit UPI payment with transaction ID for committee verification |
| **Profile** | House number, family name, and family member details |
| **Community Hub** | Vote in society polls, book amenities, view emergency contacts, register vehicles & guest passes |

### Committee
| Area | What it does |
|------|--------------|
| **Dashboard** | Live stats — total members, pending complaints, pending fees, notices |
| **Members** | Manage households and their family details (add / edit / delete) |
| **Complaints** | Update status (Pending → In Progress → Resolved), record action taken & feedback |
| **Notices** | Post, edit, and remove society-wide announcements |
| **Maintenance** | Bill individual houses or bulk-bill the whole society; verify UPI payments; export the ledger to CSV |
| **Finances** | Billed vs. collected vs. pending, expenses by category, and net balance |
| **Settings** | Society name, UPI ID, bank details, default monthly fee |
| **Gate & Registry** | Visitor logs, guest passes, vehicle/parking registry, emergency & vendor contacts |
| **Community** | Create and close polls, manage amenities & bookings |
| **Ops** | One-click encrypted SQLite backup; multi-society management |

### Guard
| Area | What it does |
|------|--------------|
| **Gate Directory** | Look up units, log walk-in visitors, verify guest-pass codes, check visitors out |

---

## Tech Stack

| Layer | Technology |
|-------|------------|
| Mobile / Web App | Flutter · Dart · Material 3 · Google Fonts |
| State / Networking | `http`, `shared_preferences` (session + offline cache), `url_launcher`, `intl` |
| Backend | Python · FastAPI · Uvicorn |
| Auth | JWT (HS256, PyJWT) · bcrypt password hashing |
| Database | SQLite (with Alembic migrations) |
| Testing | `pytest` + `httpx` (backend) · `flutter_test` (frontend) |

---

## Security & Architecture Highlights

- **JWT authentication** with bcrypt-hashed passwords; legacy plaintext passwords are auto-upgraded to hashes on login.
- **Role-based access control** — committee / guard / member dependencies guard every sensitive endpoint; residents are scoped to their own household.
- **Forced password change** — seeded accounts carry a `must_change_password` flag on first login.
- **Multi-society tenancy** — records are partitioned by `society_id`, so one backend can serve multiple societies.
- **Offline resilience** — the app persists the session and caches notices/contacts so residents aren't locked out when the server is unreachable.
- **Maintenance workflow** — resident submits UPI proof → status `Verifying` → committee confirms → `Paid`; duplicate billing is blocked by a unique (house, month, year) index.
- **Configurable** via environment variables and a `.env` file (JWT secret, CORS origins, token lifetime, default seed passwords).
- **Automatic schema migrations** in `init_db()` keep older databases compatible, alongside Alembic.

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
