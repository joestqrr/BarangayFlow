# BarangayFlow — Full System Development Phases

**Stack (locked):** Flutter (Dart) mobile for residents + Flutter Web for staff, Flask (Python) REST API with JSON, PostgreSQL, Git/GitHub, Figma.
**Method:** Agile — small increments: requirements gathering → interface design → core feature implementation → integration → testing → evaluation, with resident/staff feedback each iteration.
**Source:** MASTER PROJECT CONTEXT §14 (recommended order 1-10) and §16 (MVP definition).

MVP is done when a resident can register/sign in, submit a request, get a reference number, and track status; staff can review, request corrections / approve / reject, update status with remarks; backend enforces permissions, persists to PostgreSQL with history; both UIs talk only via Flask API. Use fictional sample data only.

---

## Phase 0 — Project Initiation / Sprint 0
**Goal:** Repo is runnable by a student team.

Tasks:
1. `git init`, initial commit, GitHub remote, branches `main / dev / feature-*`.
2. Monorepo structure:
   - `lib/` — shared Flutter codebase (resident + staff routing separated)
   - `backend/` — Flask modular app (routes, services, models, schemas, config)
   - `docs/` — requirements, design notes, API contract
   - `.env.example` — DB URL, JWT secret placeholders (no real secrets)
3. Update `README.md` with setup for Flutter + Flask + PostgreSQL.
4. Confirm scope: single-barangay MVP first; multi-barangay deferred.

Exit: `flutter run` and `flask run` both boot from README instructions.

## Phase 1 — Requirements Gathering
**Goal:** Validate problem statement before coding.

Tasks:
1. Interview 2–3 prospective residents + 1–2 staff about actual docs, requirements, fees, pickup flow.
2. Lock for MVP:
   - Roles: Resident, Staff, Admin (configurable staffing, §4)
   - Document types (configurable): Barangay Clearance, Certificate of Residency, Certificate of Indigency, Other
   - Statuses: Submitted, Under Review, Needs Correction, Processing, Ready for Pickup, Completed, Rejected, Cancelled (if supported)
   - Transition map (e.g., correction resubmit → Under Review; approval ≠ Completed)
3. Declare non-goals for v0.1: payments, SMS, scheduling, multi-barangay (§13).

Deliverable: `docs/requirements.md` + status transition table.
Exit: Workflow §6 steps 1–11 agreed with a participating barangay or test users.

## Phase 2 — Interface Design (Figma)
**Goal:** Clickable prototype before implementation.

Resident mobile (§7): Welcome/Login, Registration, Home Dashboard, New Document Request, Document Type + Requirements, My Requests, Request Details + Tracking Timeline, Notifications, Profile + Settings, Help/Support.

Staff web dashboard (§7): Staff Login, Overview Dashboard, Request Management (table + search/filter), Request Details + Review, Resident Lookup (permitted fields only), Document Type Management (authorized), Staff + Role Management (admin), Reports + Summaries, Audit Logs (authorized), Settings.

Design rules (§8): blue/white theme, Blue=submitted/info, Orange=review/processing, Green=ready/completed, Red=rejected/attention; readable type, rounded cards, one-hand mobile use; tables + filters + action buttons on web; loading/empty/error/success/confirm states; responsive layouts.

Exit: Figma prototype approved; no backend code yet.

## Phase 3 — Database + Backend Foundation
**Goal:** Authoritative PostgreSQL + modular Flask skeleton.

Tables (normalize, no duplication — §9):
- `users` (auth, hashed password, role FK)
- `roles` / role assignments
- `resident_profiles` (linked to users)
- `document_types` + `document_requirements`
- `document_requests` (FK resident + doc type, UNIQUE reference number)
- `request_status_history` (actor, prev_status, new_status, remarks, timestamp)
- `request_attachments` (metadata only; files in secured storage, not large DB columns)
- `notifications`
- `audit_logs`

Conventions: PKs, FKs, unique constraints, indexes, timestamps, deletion rules; migrations + reproducible seed with fictional data; credentials via env vars only.

Flask structure: `routes/ services/ models/ schemas/ config/`, consistent JSON + HTTP codes, centralized error handling, logging without PII.

Exit: Migrations up/down work cleanly on a fresh DB.

## Phase 4 — Authentication + Authorization
Endpoints:
- `POST /auth/register` (resident self-register)
- `POST /auth/login` (resident + staff)
- `GET /me`, `PUT /me`
- Admin-only staff provisioning: `POST /admin/staff`

Rules (§11): hash passwords (bcrypt/argon2), JWT/session protection, backend RBAC on every sensitive route, residents isolated to own requests, staff actions audit-logged. Hiding buttons in Flutter is not security.

Exit: Permission tests pass — Resident A cannot read Resident B; resident cannot hit staff routes by URL tampering.

## Phase 5 — Core Workflow API
Endpoints:
- `GET /document-types`
- `POST /requests` → validates + generates reference number
- `GET /requests?status=&type=&search=&page=` (pagination/filter/search)
- `GET /requests/:id` + `GET /requests/:id/history`
- `PATCH /requests/:id/status` (valid-transition guard + remarks)
- `POST /requests/:id/attachments` (file type/size/permission validation)
- `POST /requests/:id/resubmit` (after Needs Correction)

Rules: system tracks requests; it does not auto-issue legal certificates (§6). Status changes traceable with actor + timestamps.

Exit: End-to-end via API tests: Submitted → Under Review → Needs Correction → Under Review → Processing → Ready for Pickup → Completed; Rejected with reason preserved.

## Phase 6 — Resident Flutter App
Build mobile-first UI from Phase 2, wired to Phase 5 via REST only (never direct DB):
- Auth, Home, New Request wizard, Doc Requirements view, My Requests, Details/Timeline, Notifications, Profile/Settings, Help
- Secure token storage, validation errors, empty states
- Reusable widgets, clear names, `flutter analyze` clean

Exit: On a phone: register → submit → receive ref_no → see timeline updates.

## Phase 7 — Staff Flutter Web Dashboard
Build desktop-prioritized UI, role-routed separately from resident:
- Staff login, Overview (outstanding/incoming counts), Request Management table, Details/Review (approve for processing / reject with reason / request correction), status update + pickup instructions, Resident Lookup, Doc-Type Management, Staff/Role Management, Reports, Audit Logs, Settings

Exit: Staff can triage full queue, search/filter, and leave remarks residents can see.

## Phase 8 — Integration
- Connect both Flutter interfaces to Flask (CORS, staging HTTPS, env-based base URL)
- Protected file download (no public URLs for private attachments)
- In-app notifications + history; push/email designed as pluggable service for later (§12), no paid service without cost/privacy check
- File contents in secured storage; metadata in PostgreSQL

Exit: Same database drives mobile + web in a joint demo.

## Phase 9 — Admin, Reports, Hardening
- Reports: received per period, by status/type, completed/rejected/outstanding, avg processing time when timestamps reliable
- Admin: doc-type config, staff roles, settings, audit review
- Security: rate limits, input/file validation, HTTPS in deploy, backup/retention notes, Data Privacy Act of 2012 compliance check with adviser/barangay
- Tests for critical workflows + permissions; no claim of “works” without test evidence

Exit: MVP §16 demonstrable with fictional data.

## Phase 10 — UAT, Deployment Prep, Evaluation
1. UAT with prospective residents/staff; collect feedback per Agile loop.
2. Bug backlog triage; retro on what to improve.
3. Tag `v0.1-mvp`, record demo script, file deferred ideas (appointments, payments, SMS, multi-barangay) as v0.2 backlog — do not build now.

Exit: Usable, secure, maintainable, demonstrable MVP + clear next iteration.

## Phase 11 — Offline outbox (hybrid mode)
**Goal:** a resident can file a request with no connection and trust it will be
sent exactly once.

- Local outbox (`lib/offline/`) persisted in SharedPreferences; per-account
  drafts survive sign-out and app restarts.
- Client-only statuses `Waiting for internet` / `Not sent`; drafts use a
  `DRAFT-` label and never claim a `BF-` reference.
- `client_token` idempotency: model column, unique `(resident_user_id,
  client_token)`, Alembic migration, replay returns the original request.
- Sync on queue, on a 15s timer, on app resume, and via "Send now".
- Server rejections park the draft with the message; `401` pauses the queue
  instead of discarding work.
- Document-type catalog snapshotted to disk for offline browsing; request
  statuses stay server-only.
- Tests: double-submit with one token creates one request (backend); queued
  submit reuses its token, rejection parks, 401 keeps drafts, drafts persist
  (Flutter).

Exit: airplane mode → submit → "Waiting for internet" → reconnect → the
request appears as `Submitted` once, with one reference number.

---

**Next actionable task (one at a time):** Phase 0 only — git init + structure + README + `.env.example`.
