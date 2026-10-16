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
```

### 2. Backend API (from `backend/` folder)

```bash
cd backend
pip install -r requirements.txt
copy ..\.env.example .env
python app.py
```

Health check: `GET http://localhost:5000/api/health` → `{"success": true, "message": "ok"}`

### 3. Database (Phase 3 onwards)

PostgreSQL is authoritative. Set `DATABASE_URL` in `.env`:
`postgresql://user:password@localhost:5432/barangayflow`
Migrations land in Phase 3.

## Git Workflow (stop at every phase)

- Branches: `main` (stable), `dev` (integration), `feature/phase-0-...`
- Commit after each phase and push to GitHub for review before starting the next.
