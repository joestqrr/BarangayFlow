# IT 107 — Secure Registration, Authentication and Monitoring

BarangayFlow's IT 107 layer. The stack is Flutter + FastAPI + PostgreSQL
(approved by the instructor as a different stack). The startup project and the
security layer share one codebase and one database, but they are graded
separately.

## Submission documents

| Handout item | File |
|---|---|
| Seed table (first page) | [`seed-table.md`](seed-table.md) |
| System Proposal (Appendix A) | [`proposal.md`](proposal.md) |
| Threat Model (Appendix B) | [`threat-model.md`](threat-model.md) |
| Design Decisions | [`design-decisions.md`](design-decisions.md) |
| Privacy Note (RA 10173) | [`privacy-note.md`](privacy-note.md) |
| Error Message Mapping | [`error-message-mapping.md`](error-message-mapping.md) |
| Development Journal (Appendix C) | [`journal.md`](journal.md) |
| Test accounts | [`test-accounts.md`](test-accounts.md) |
| Live demo script | [`demo-script.md`](demo-script.md) |
| SQL dump | [`schema.sql`](schema.sql) (SQLite) · [`schema.pg.sql`](schema.pg.sql) (PostgreSQL) |
| Phase 1 record — backend | [`phase-1-backend.md`](phase-1-backend.md) |
| Phase 2 record — Flutter auth UI | [`phase-2-flutter-auth.md`](phase-2-flutter-auth.md) |
| Phase 3 record — dashboard, script, docs | [`phase-3-dashboard-monitor-docs.md`](phase-3-dashboard-monitor-docs.md) |
| Live rehearsal report | [`rehearsal-report.md`](rehearsal-report.md) |
| Environment checklist | [`env-checklist.md`](env-checklist.md) |
| Demo-day setup (Gmail, reCAPTCHA, inboxes) | [`demo-day-setup.md`](demo-day-setup.md) |

## Quick start

```powershell
# From the repo root — starts the API and the web app, waits until ready
.\start-demo.ps1

# Backend only
cd backend
python -m pip install -r requirements.txt
copy ..\.env.example .env      # fill in real values; never commit .env
python -m alembic upgrade head
python -m seed
uvicorn app:app --host 0.0.0.0 --port 5000

# Flutter web (the demo surface) — no flags needed on localhost
flutter run -d chrome

# Monitoring script
cd backend
python scripts/monitor.py

# Tests
python -m pytest tests/ -q
flutter test
```

## Environment keys

| Key | Purpose |
|---|---|
| `IT107_ENFORCE` | `1` for the demo; `0` only for the original legacy test suite |
| `FIELD_ENCRYPTION_KEY` | 32 random bytes, base64, for AES-256-GCM |
| `SMTP_HOST` / `SMTP_PORT` / `SMTP_USERNAME` / `SMTP_PASSWORD` / `SMTP_FROM` | OTP and alert email |
| `MAIL_DEV_MODE` | `1` writes messages to `backend/logs/mail.log` and sends nothing |
| `MAIL_LOG_COPY` | `1` keeps a copy of every message in `mail.log`, even when SMTP delivers it |
| `MAIL_FALLBACK_ON_FAILURE` | outside production, `1` continues the OTP flow when SMTP fails (code is in the log) |
| `RECAPTCHA_SITE_KEY` / `RECAPTCHA_SECRET_KEY` | reCAPTCHA v2; the secret stays on the server |
| `DEMO_ALERT_INBOX` | optional fallback inbox for seeded demo accounts |

Never commit `.env`, `backend/logs/`, or a real key. `.env.example` contains
only placeholders.

## Current verification

| Check | Result |
|---|---|
| Backend tests | **230 passed** |
| Flutter tests | **236 passed** |
| `flutter analyze` | 0 errors, 0 warnings, 10 pre-existing info lints |
| `flutter build web --release` | succeeded |
| Alembic upgrade → downgrade → upgrade | clean on SQLite **and PostgreSQL 18.6** |
| Live rehearsal, SQLite | 43 checks, 0 failed |
| Live rehearsal, PostgreSQL 18.6 | 43 checks, 0 failed |
| Append-only trigger (PostgreSQL) | UPDATE and DELETE refused |
| Seed idempotency | identical counts on a second run |
| Real Gmail delivery | confirmed to the admin demo inbox |
| reCAPTCHA secret | validated by Google |
| Web build | reCAPTCHA iframe, OTP screens and dashboard compile |
