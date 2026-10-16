# BarangayFlow — Resident Requests and Document Tracking

Student startup MVP: residents submit barangay document requests and track status;
staff review and update them. Flutter (mobile + web) + FastAPI REST API + PostgreSQL.

Scope for v0.1: single-barangay, fictional sample data only.
Full plan: `docs/development-phases.md`.

## Project Structure

- `lib/` — Flutter shared codebase (resident mobile + staff web separated by routing)
- `backend/` — FastAPI (`app.py`, `config.py`, `routes/`, `models/`, `services/`, `tests/`)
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
uvicorn app:app --port 5000 --reload
```

Health check: `GET http://localhost:5000/api/health` → `{"success": true, "message": "ok"}`
Interactive docs: `http://localhost:5000/docs`

### 3. Auth + RBAC (Phase 4 — complete)

- `POST /api/auth/register` — resident self-registration (email, password ≥8, full name, address)
- `POST /api/auth/login` — resident/staff/admin sign-in, returns JWT (`Authorization: Bearer <token>`)
- `GET /api/auth/me`, `PUT /api/auth/me` — own profile
- `POST /api/admin/staff`, `GET /api/admin/staff` — admin-only provisioning/listing (residents get 403)
- Passwords hashed with scrypt (Werkzeug); JWT expiry 12h via `JWT_EXPIRES_HOURS`
- Demo accounts from `python -m seed` (local dev only): `maria.santos@example.com` / `Resident123!`, `alex.rivera@example.com` / `Staff123!`, `admin@example.com` / `Admin123!`

### 4. Request workflow (Phase 5 — complete)

- `GET /api/document-types`, `GET /api/document-types/:id` — catalog + requirements
- `POST /api/requests` — resident submit, returns `BF-YYYY-NNNNNN` reference number
- `GET /api/requests?status=&document_type_id=&search=&page=&per_page=` — own requests (resident) or full queue (staff), paginated
- `GET /api/requests/:id`, `GET /api/requests/:id/history` — detail + timeline
- `PATCH /api/requests/:id/status` — staff review, transition-map guarded, mandatory remarks where required
- `POST /api/requests/:id/resubmit` — owner resubmit from Needs Correction
- `POST /api/requests/:id/cancel` — owner/staff cancellation rules
- Attachments: `POST /:id/attachments` (JPG/PNG/PDF, cap from `MAX_UPLOAD_MB`, default 5), `GET /:id/attachments`, `GET /:id/attachments/:aid/download` — bytes in `backend/uploads/` (gitignored), auth-only download. Residents can view/download their own files and add files while a request is Submitted / Under Review / Needs Correction.

### 5. Staff support API (Phase 7 — complete)

- `GET /api/staff/residents`, `GET /api/staff/residents/:id` — staff/admin resident lookup, permitted fields only (residents get 403, never data)
- `GET /api/admin/audit-logs` — admin-only audit trail of staff decisions + admin changes (staff get 403)
- `POST /api/document-types`, `PATCH /api/document-types/:id` — admin-only catalog management (create/edit/deactivate); staff are read-only
- `PATCH /api/admin/staff/:id` — admin-only role change / activate / deactivate (self-lockout guarded, audit-logged)
- `GET /api/admin/settings` — admin-only readout of effective non-secret knobs (never secrets)
- `GET /api/reports/summary?days=30` (or `from`/`to`) — staff/admin aggregates only (no resident PII): received per day, by status/type, completed/rejected/outstanding, avg Submitted→Completed hours

### 6. Database (Phase 3 — complete)

PostgreSQL is authoritative (`backend/docker-compose.yml` pins `postgres:18`).
Reproducible setup from `backend/`:

```bash
cd backend
pip install -r requirements.txt
docker compose up -d db
$env:DATABASE_URL = "postgresql://postgres:postgres@localhost:5432/barangayflow"
alembic upgrade head
python -m seed
python -m pytest tests/ -q
```

Reversibility proof: `alembic downgrade base` then `alembic upgrade head` re-applies
migration `ac7763002e07` cleanly. Without `DATABASE_URL`, the API uses SQLite
(`backend/barangayflow_dev.db`, gitignored, dev only). All 10 tables compile to PostgreSQL
DDL (verified via SQLAlchemy `postgresql` dialect).

### 7. Integration (Phase 8 — complete)

- One database drives both UIs: resident mobile + staff web talk only to this FastAPI (CORS origins via `CORS_ORIGINS`, base URL via `--dart-define=API_BASE_URL=...`).
- In-app notifications are authoritative (`backend/services/notifications.py`); push/email providers are a pluggable seam — register with `register_provider`, nothing paid is wired by default.
- Joint demo on a single DB: seed once, then (1) resident registers/submits with a file → (2) staff signs in, finds it in the queue, downloads the file, moves it to Processing → (3) resident sees the timeline + notification + staff remarks.

### 8. Staging checklist (before any pilot)

- `DATABASE_URL` → managed PostgreSQL; run `alembic upgrade head` + `python -m seed` once.
- `SECRET_KEY` + `JWT_SECRET_KEY` → random ≥32-char strings (dev defaults reject nothing — replace them).
- `CORS_ORIGINS` → exact app origins (no `*`); serve the API over HTTPS with HSTS at the proxy; keep `backend/uploads/` outside the web root with backups.
- Confirm Data Privacy Act of 2012 obligations with the adviser/participating barangay before real resident data enters the system.

### 9. Hardening, backups, retention, privacy (Phase 9)

- Auth endpoints are rate-limited (`RATELIMIT_AUTH_PER_MINUTE`, in-memory per instance; terminate stricter limits at the proxy). Request bodies are capped (`MAX_UPLOAD_MB` + headroom, JSON 413s). Responses carry `nosniff` / `DENY` / `no-referrer` headers.
- Backups (run outside the app): `pg_dump barangayflow > bf-$(date +%F).sql` nightly + copy `backend/uploads/` alongside it; test-restore on a scratch DB monthly.
- Retention: undecided until the barangay confirms — current default keeps records while the account exists. Purge procedure (per-account export + delete) is a v0.2 item; do not hand-delete rows (history/audit must stay consistent).
- Privacy: fictional sample data only until sign-off; staff see permitted fields only; residents are isolated to their own data (404, never 403-leak); audit logs record staff/admin decisions without passwords, tokens, or file bytes.

## Git Workflow (stop at every phase)

- Branches: `main` (stable), `dev` (integration), `feature/phase-0-...`
- Commit after each phase and push to GitHub for review before starting the next.
