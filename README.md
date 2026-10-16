# BarangayFlow — Resident Requests and Document Tracking

Student startup MVP: residents submit barangay document requests and track status;
staff review and update them. Flutter (mobile + web) + Flask REST API + PostgreSQL.

Scope for v0.1: single-barangay, fictional sample data only.
Full plan: `docs/development-phases.md`.

## Project Structure

- `lib/` — Flutter shared codebase (resident mobile + staff web separated by routing)
- `backend/` — Flask API (`app.py`, `config.py`, `routes/`, `models/`, `services/`, `schemas/`, `tests/`)
- `docs/` — phases, requirements, design notes
- `.env.example` — copy to `.env` / `backend/.env`, never commit real secrets

## Getting Started

### 1. Flutter app

```bash
flutter pub get
flutter analyze
flutter run
# point at a LAN backend when testing on a device:
flutter run --dart-define=API_BASE_URL=http://192.168.1.5:5000
```

Phase 6 (complete): resident mobile runs on live API — sign in/register,
real document catalog, submit with optional file, My Requests, timeline,
notifications, profile.
Phase 7 (complete): staff web dashboard runs on the same live API — staff
sign-in (role-routed; resident accounts are blocked client-side and denied
server-side), overview counts, server-side queue search/filter/pagination,
review with transition-guarded status updates + remarks/pickup instructions,
authenticated attachment download, resident lookup, reports aggregates.
Admin: doc-type create/edit/deactivate, staff provisioning, audit-log review.
No mock data remains in the app.

### 2. Backend API (from `backend/` folder)

```bash
cd backend
pip install -r requirements.txt
copy ..\.env.example .env
python app.py
```

Health check: `GET http://localhost:5000/api/health` → `{"success": true, "message": "ok"}`

### 3. Auth + RBAC (Phase 4 — complete)

- `POST /api/auth/register` — resident self-registration (email, password ≥8, full name, address)
- `POST /api/auth/login` — resident/staff/admin sign-in, returns JWT (`Authorization: Bearer <token>`)
- `GET /api/auth/me`, `PUT /api/auth/me` — own profile
- `POST /api/admin/staff`, `GET /api/admin/staff` — admin-only provisioning/listing (residents get 403)
- Passwords hashed with scrypt (Werkzeug); JWT expiry 12h via `JWT_EXPIRES_HOURS`
- Demo accounts from `flask seed` (local dev only): `maria.santos@example.com` / `Resident123!`, `alex.rivera@example.com` / `Staff123!`, `admin@example.com` / `Admin123!`

### 4. Request workflow (Phase 5 — complete)

- `GET /api/document-types`, `GET /api/document-types/:id` — catalog + requirements
- `POST /api/requests` — resident submit, returns `BF-YYYY-NNNNNN` reference number
- `GET /api/requests?status=&document_type_id=&search=&page=&per_page=` — own requests (resident) or full queue (staff), paginated
- `GET /api/requests/:id`, `GET /api/requests/:id/history` — detail + timeline
- `PATCH /api/requests/:id/status` — staff review, transition-map guarded, mandatory remarks where required
- `POST /api/requests/:id/resubmit` — owner resubmit from Needs Correction
- `POST /api/requests/:id/cancel` — owner/staff cancellation rules
- Attachments: `POST /:id/attachments` (JPG/PNG/PDF ≤5MB), `GET /:id/attachments`, `GET /:id/attachments/:aid/download` — bytes in `backend/uploads/` (gitignored), auth-only download

### 5. Staff support API (Phase 7 — complete)

- `GET /api/staff/residents`, `GET /api/staff/residents/:id` — staff/admin resident lookup, permitted fields only (residents get 403, never data)
- `GET /api/admin/audit-logs` — admin-only audit trail of staff decisions + admin changes (staff get 403)
- `POST /api/document-types`, `PATCH /api/document-types/:id` — admin-only catalog management (create/edit/deactivate); staff are read-only
- Reports are MVP client-side aggregates from `GET /api/requests` (server-side reports arrive in Phase 9)

### 6. Database (Phase 3 — complete)

PostgreSQL is authoritative (`backend/docker-compose.yml` pins `postgres:18`).
Reproducible setup from `backend/`:

```bash
cd backend
pip install -r requirements.txt
docker compose up -d db
$env:DATABASE_URL = "postgresql://postgres:postgres@localhost:5432/barangayflow"
flask --app app db upgrade
flask --app app seed
python -m pytest tests/ -q
```

Reversibility proof: `flask db downgrade base` then `flask db upgrade` re-applies
migration `ac7763002e07` cleanly. Without `DATABASE_URL`, the API uses SQLite
(`backend/instance/`, gitignored, dev only). All 10 tables compile to PostgreSQL
DDL (verified via SQLAlchemy `postgresql` dialect).

## Git Workflow (stop at every phase)

- Branches: `main` (stable), `dev` (integration), `feature/phase-0-...`
- Commit after each phase and push to GitHub for review before starting the next.
