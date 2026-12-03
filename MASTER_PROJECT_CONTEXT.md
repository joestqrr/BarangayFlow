# BarangayFlow — Master Project Context

> **Purpose:** one file that tells a new contributor, adviser, or AI session what
> this startup is, what is actually built, what is verified, what is still
> missing, and where the next work starts.
>
> **Last updated:** 2026-11-08
> **Repository:** `C:\Users\Asus\Desktop\RADJ SCHOOL\barangay_flow`
> **Stable branch:** `main` at `9b925a6` (2026-10-31)
> **Stage:** working product, pilot-ready with fictional data, **pre-revenue**
>
> This file is the reconciled truth when other documents disagree. Several
> older docs are stale; see [§22](#22-document-index-and-doc-drift).

---

## 0. TL;DR

| Question | Answer |
|---|---|
| What is it? | A resident requests and document-tracking platform for Philippine barangays. |
| Who is it for? | Residents filing clearances and certificates; barangay staff and admins processing them. |
| What is built? | Flutter resident app + Flutter staff web console + FastAPI/PostgreSQL backend, multi-barangay, identity verification, offline outbox, reports, audit. |
| Is it real? | Yes, not a mockup. Every screen talks to the live API. All pilot data is fictional. |
| Is it deployed? | Not in production. A temporary Cloudflare quick tunnel is the staging URL. |
| What is proven? | Two barangays configured by data alone, 88-check pilot walkthrough, 171 backend tests, 207 Flutter tests, 123 PostgreSQL checks. |
| What is not proven? | Demand, willingness to pay, real-data compliance sign-off, city-wide scale. |
| What is the next gate? | 3 resident + 2 staff think-aloud sessions, 5 willingness-to-pay interviews, signed identity-verification decisions, then a 90-day mock-data pilot. |
| Beachhead | Cabadbaran City, Agusan del Norte — 3–5 of its 31 barangays. |
| Business model | Free 90-day pilot → ₱1,000/barangay/month → ₱1,500/barangay/month city tier. |

---

## 1. What BarangayFlow Is

**One sentence:** BarangayFlow lets residents file barangay document requests
from a phone, track every status change, and know exactly when a document is
ready — while giving barangay staff a queue, a review workflow, and an audit
trail that paper and spreadsheets cannot provide.

**Elevator pitch:** Barangay offices still run clearances and certificates on
paper forms, walk-ins, and follow-up calls. Residents do not know whether their
request was received, is being reviewed, needs a correction, or is ready. Staff
lose requests and cannot report on volume. BarangayFlow replaces that with a
purpose-built workflow: a resident app, a staff web console, and a backend that
enforces permissions, keeps history, and configures each barangay as data rather
than code.

**What it is not:** it does not issue legally valid certificates, replace
signatures or fees, or perform full eKYC. It tracks and coordinates the process
the barangay already owns.

---

## 2. The Problem

- Requests are made on paper forms and in person, often during weekday office
  hours that working residents cannot attend.
- Residents have no reliable status. They call or walk back to the hall to ask.
- Staff track requests in notebooks, chat threads, or spreadsheets. Handoffs
  lose context and duplicate work.
- There is no audit trail of who changed what, when, or why.
- There is no reporting: how many requests, which types, how long they take,
  how many are outstanding.
- Barangays differ. A hardcoded process forces every barangay into one office's
  habits and breaks historical records when requirements change.

---

## 3. The Product

### 3.1 Two surfaces, one codebase

| Surface | Platform | Who uses it | What it does |
|---|---|---|---|
| Resident app | Flutter mobile (Android/iOS) | Residents | Register, verify identity, browse services, submit requests with attachments, track status and timeline, receive notifications, work offline. |
| Staff console | Flutter web | Staff, barangay admin | Sign in, triage queue, review requests, change status with remarks, inspect attachments, look up residents, manage catalog and workflow, review identity evidence, run reports, read audit logs. |
| Platform shell | Flutter web | `super_admin` | Placeholder route only. No city-wide platform endpoints exist yet. |

One login. The server-side role decides which shell opens. There is no client
persona toggle, and hiding a button is never treated as security.

### 3.2 The resident journey

```
Pick barangay → Register + consent → (Verify identity if required)
   → Browse published services → Fill dynamic form → Submit
   → Receive per-barangay reference (e.g. POB9-2026-000001)
   → Track timeline / notifications → Respond to correction → Pick up
```

### 3.3 The staff journey

```
Sign in → See counts and queue → Open request → Check form + required files
   → Start review → Request correction / approve for processing / reject
   → Update status with remarks and pickup instructions → Complete
```

Every decision writes `request_status_history`. Every sensitive action writes
`audit_logs`.

---

## 4. Users, Roles, and Permissions

### 4.1 Roles

| Role | Scope | Default capabilities |
|---|---|---|
| `resident` | One barangay | Own profile, own requests, own verification. |
| `staff` | One barangay | Review queue (`requests.review`), decide status (`requests.decide`). |
| `admin` | One barangay | Staff defaults + catalog edit/publish, verification review, staff management, settings, audit view. |
| `super_admin` | Platform | No barangay membership. No resident-data access by default. Platform endpoints are not built yet. |

`users.barangay_id` is nullable at the database level only because
`super_admin` has no barangay. Every other account must have one; the service
layer and tests enforce it.

### 4.2 Permission keys

```
requests.review
requests.decide
catalog.edit
catalog.publish
verifications.review
staff.manage
settings.edit
audit.view
```

Roles provide defaults. `users.permissions` (a JSON list) overrides them when
set. The API checks permissions, not role names. There is **no per-permission
editor in the UI yet** — granting `verifications.review` to one staff member
requires the `PATCH /api/admin/staff/{id}` call documented in
`docs/pilot-operations.md` §5.0.

### 4.3 Tenant rules

- Tenant = barangay. City and province are grouping fields, not tenancy levels.
- Role and barangay come from the **database user row**, never from JWT claims.
- Every tenant-owned query is scoped through `services/tenancy.py`.
- Cross-tenant access returns **404**, not 403, so IDs cannot be probed.
- `super_admin` on a barangay route returns 403; it is a role mismatch.
- A resident belongs to exactly one barangay for now. Transfers are an admin
  action, not self-service.

---

## 5. Current Status

### 5.1 Snapshot

| Item | State |
|---|---|
| Product version | v0.2 pilot build (unreleased); `pubspec.yaml` still says `1.0.0+1` |
| Git branch / tip | `main` / `9b925a6` — "Merge UI phase 10 (P3 cleanup) into main" |
| Working tree | Clean except untracked pitch assets and `.commandcode/` |
| Backend | FastAPI 0.143.3, SQLAlchemy 2.0.36, Alembic 1.20.0, Python 3.14.7 |
| Frontend | Flutter 3.47.7 / Dart 3.13.5 |
| Database | PostgreSQL 18 authoritative; SQLite fallback for local dev |
| Schema head | `d7b4e2c91a38` (Phase D); five revisions total, including offline idempotency `d91c4f2a7b10` |
| Flutter tests | **207 passing** (verified 2026-11-08) |
| Flutter analyze | **10 info-level issues**, 0 errors, 0 warnings (all pre-existing) |
| Backend tests | **171 passing** on SQLite; same suite passes on PostgreSQL 18.6 |
| Pilot walkthrough | **88 checks, 0 failed** (`tools/pilot_walkthrough.py`) |
| PostgreSQL phase checks | **123 checks, 0 failed** (A 33, B 40, C 21, D 29) |

### 5.2 Readiness verdict

| Scenario | Verdict | Why |
|---|---|---|
| Demo / mock-data pilot | **GO** | Full workflow, two configurations, isolation, audit, privacy, PostgreSQL all pass. |
| Real identity verification at Poblacion 9 | **NO-GO today** | Governance and operations are incomplete, not application code. |
| City-wide expansion | **NO-GO** | No 90-day pilot data, only two configurations proven, no platform oversight, retention/backup numbers unsigned. |

The real-verification blockers are the six unanswered decisions plus these
operational items: no scheduled purge job, `VERIFICATION_HMAC_SECRET` unset, no
named reviewer holding `verifications.review`, no staging restore with pilot
data, open evidence-backup decision, weak dev JWT secret, and no agreed
access/correction/appeal owner. See [§12](#12-identity-verification-and-privacy)
and [§18](#18-open-decisions-and-blockers).

### 5.3 What is shipped

- Phases 0–9 of the original MVP plan complete; Phase 10 is tagged `v0.1-mvp`,
  though its human UAT loop has not been run (see §15.3).
- Phase 11: offline outbox with idempotent submission.
- v0.2 Phases A–E complete: multi-barangay tenancy, dynamic document services,
  configurable workflow, identity verification, pilot validation.
- UI/UX campaign Phases 1–10 complete: type scale, contrast, touch targets,
  pull-to-refresh, screen-reader semantics, colorblind-safe statuses, empty
  states, navigation safety, dark mode, and P3 cleanup.
- Ignite Venture Milestone deck (Modules 5–7) built: revenue/pricing, market
  sizing, competitors, and a 90-day plan.

### 5.4 What is deliberately not built

- Payment processing, appointment scheduling, SMS/email delivery.
- Full eKYC, OCR, liveness, facial recognition, PhilSys eVerify.
- City/provincial dashboards and cross-barangay platform endpoints.
- Real-time websockets; polling on navigate is sufficient at barangay scale.
- Per-account export/delete and a production CI pipeline.
- Multi-barangay membership for one resident.

---

## 6. Feature Inventory

### 6.1 Resident app

| Feature | Status | Notes |
|---|---|---|
| Register with barangay picker + consent | Shipped | 31 seeded barangays; only 5 accept registrations. Consent version recorded. |
| Login / JWT session | Shipped | 12-hour token, stored on device. No refresh token or password reset. |
| Home dashboard | Shipped | Outstanding request, recent requests, service tiles, verification banner. Fixed-height layout with no scroll. |
| Published service catalog | Shipped | Dynamic schema, fee/processing notes, requirement checklist. |
| Dynamic request form | Shipped | Renders the published schema. Field-level server errors. |
| Attachments | Shipped | JPG/PNG/PDF, per-slot validation, 5 MB global cap, auth-only download. |
| My Requests + filters + pagination | Shipped | Search, status filter, page size 10. |
| Request detail + timeline | Shipped | Canonical status keys, configured labels, remarks, pickup instructions. |
| Notifications | Shipped | In-app bell, unread dot, mark read / mark all. No push or email. |
| Resubmit from Needs Correction | Shipped | Returns to `Under Review` with history. |
| Cancel request | Shipped | Per-barangay policy. |
| Identity verification | Shipped | Policy-driven; upload ID front, optional back/selfie/proof of residency. |
| Offline drafts | Shipped | Local outbox, `DRAFT-` label, 15-second retry, resume sync, "Send now". |
| Profile + settings | Shipped | Edit profile, text size, light/dark/system theme, server address override. |
| Help / support | Shipped | Contact and office guidance. |

### 6.2 Staff console

| Feature | Status | Notes |
|---|---|---|
| Role-routed sign-in | Shipped | Resident accounts blocked client-side and denied server-side. |
| Overview counts | Shipped | Outstanding / incoming queue summary. |
| Request queue | Shipped | Server-side search, status filter, doc-type filter, pagination, recovery states. |
| Review + status transitions | Shipped | Buttons come from `allowed_transitions`; remarks floors enforced server-side. |
| Attachment download | Shipped | Authenticated, tenant-scoped, audited. |
| Resident lookup | Shipped | Permitted fields only; residents get 403. |
| Document service editor | Shipped | Draft → preview → publish → version history. No revert action yet. |
| Workflow settings | Shipped | Labels, cancellation, disabled transitions, required remarks, warnings before save. |
| Identity verification queue | Shipped | Permission-gated, tenant-scoped, evidence view audited, decisions with reasons. |
| Staff & role management | Shipped | Provision, promote, activate/deactivate, self-lockout guard. No permission checkbox editor. |
| Reports | Shipped | Received/day, by status/type, completed/rejected/outstanding, average hours. Canonical labels only. |
| Audit log | Shipped | Admin-only; filterable. |
| Barangay settings | Shipped | Branding/contact fields, workflow config, verification policy. |
| City / platform oversight | **Missing** | `super_admin` only reaches a placeholder screen. |

### 6.3 Cross-cutting

| Capability | Status | Notes |
|---|---|---|
| Multi-tenant isolation | Shipped | `barangay_id` on every tenant-owned row; centralized `tenant_query()`. |
| Dynamic service versions | Shipped | Immutable published versions; every request stores a full terms snapshot. |
| Configurable workflow | Shipped | One canonical lifecycle; labels/options only, no arbitrary state machines. |
| Identity verification policy | Shipped | `none` / `selected` / `all`; manual review only. |
| Evidence privacy | Shipped | Private storage outside web root, magic-byte sniffing, EXIF strip, auth-only endpoints. |
| Retention purge | Shipped tool, **not scheduled** | `tools/purge_verification_evidence.py`, dry-run by default. |
| Offline idempotency | Shipped | `client_token` unique per resident; replay returns the original request. |
| Audit trail | Shipped | Staff decisions, config publication, verification views/decisions, staff changes. |
| Rate limiting | Partial | In-memory per instance on auth routes; proxy limits still required. |
| Backups | Documented and rehearsed | `pg_dump` / `pg_restore` on a disposable cluster; not scheduled. |
| CI | **Missing** | Tests run locally. PostgreSQL coverage is opt-in via `TEST_DATABASE_URL`. |

---

## 7. Architecture

### 7.1 Shape

```
┌───────────────────────┐        ┌───────────────────────┐
│  Resident mobile app  │        │  Staff web console    │
│  Flutter (Android/iOS)│        │  Flutter Web          │
└───────────┬───────────┘        └───────────┬───────────┘
            │        REST / JSON over HTTPS  │
            └───────────────┬────────────────┘
                            │
                 ┌──────────▼───────────┐
                 │  FastAPI backend     │
                 │  routes → services   │
                 │  → SQLAlchemy models │
                 └──────────┬───────────┘
                            │
              ┌─────────────┴─────────────┐
              │                           │
     ┌────────▼────────┐        ┌─────────▼──────────┐
     │ PostgreSQL 18   │        │ Local file storage │
     │ authoritative   │        │ uploads / private  │
     └─────────────────┘        └────────────────────┘
```

One Flutter codebase, two surfaces. One API. One database. No direct database
access from the client, ever.

### 7.2 Stack

| Layer | Choice | Notes |
|---|---|---|
| Resident UI | Flutter | Material 3, custom design tokens, Google Fonts, Lottie splash, SVG logo. |
| Staff UI | Flutter Web | Same codebase, desktop-first shell. |
| API | FastAPI | Modular `routes/`, `services/`, `models/`, `schemas/`. |
| ORM | SQLAlchemy 2.x | Declarative models in one module. |
| Migrations | Alembic | Five revisions; upgrade/downgrade rehearsed. |
| Database | PostgreSQL 18 | Authoritative. SQLite is a dev-only fallback. |
| Auth | JWT + scrypt | Werkzeug password hashing; 12-hour expiry. |
| Files | Local filesystem | `backend/uploads/` and `backend/uploads/private/`. Metadata in PostgreSQL. |
| Hosting | Not production | `uvicorn` locally; temporary Cloudflare quick tunnel for release builds. |

### 7.3 Backend module map

```
backend/
  app.py                 FastAPI app, CORS, headers, error handling
  config.py              Environment-driven settings
  database.py            Engine + session
  models/__init__.py     All tables, statuses, transitions, permissions
  routes/                auth, barangays, document_types, requests, staff,
                         reports, admin, catalog_admin, verification,
                         notifications, health
  services/              auth, requests, catalog, workflow, verification,
                         evidence, tenancy, notifications, rate_limit
  migrations/versions/   Alembic revisions
  seed.py                Idempotent fictional seed
  tests/                 171 tests
```

### 7.4 Frontend module map

```
lib/
  main.dart              Role routing, splash handoff, theme scope
  api/                   HTTP client, session, config, workflow, verification,
                         document schema, offline cache, prefetch, downloads
  offline/               Draft outbox, persistence, sync loop
  screens/resident/      Auth, home, request flow, lists, detail, settings
  screens/staff/         Shell, queue, review, catalog, manage, reports, audit
  screens/platform/      super_admin placeholder
  theme/                 Tokens, colors, settings, reveal animation
  widgets/               Shared cards, chips, timeline, empty states, shell
```

### 7.5 API surface (summary)

| Group | Representative routes |
|---|---|
| Health | `GET /api/health` |
| Auth | `POST /api/auth/register`, `POST /api/auth/login`, `GET/PUT /api/auth/me` |
| Barangays (public) | `GET /api/barangays`, `GET /api/barangays/{id}/document-types` |
| Catalog (resident) | `GET /api/document-types`, `GET /api/document-types/{id}` |
| Requests | `POST /api/requests`, `GET /api/requests`, `GET /api/requests/{id}`, `GET /{id}/history` |
| Workflow | `PATCH /api/requests/{id}/status`, `POST /{id}/resubmit`, `POST /{id}/cancel` |
| Attachments | `POST /{id}/attachments`, `GET /{id}/attachments`, `GET /{id}/attachments/{aid}/download` |
| Verification | `GET /api/verification/me`, `POST /api/verification/submissions`, `POST /api/verification/resubmissions` |
| Staff | `GET /api/staff/verifications`, `GET/PATCH /api/staff/verifications/{id}`, `GET /api/staff/residents` |
| Reports | `GET /api/reports/summary` |
| Admin | `POST/GET/PATCH /api/admin/staff`, `GET/PATCH /api/admin/barangay`, `GET /api/admin/audit-logs`, `GET /api/admin/settings` |
| Catalog admin | `GET/PUT /api/admin/document-types/{id}/draft`, `POST /{id}/publish`, `GET /{id}/versions` |
| Notifications | `GET /api/notifications`, `PATCH /{id}/read`, `POST /read-all` |

Error codes that callers rely on: `verification_required`,
`requirements_incomplete`, `invalid_transition`, `remarks_required`,
`schema_invalid`, `permission_denied`.

### 7.6 Configuration

Environment variables live in `.env.example`:

```
DATABASE_URL              PostgreSQL URL; blank = SQLite dev fallback
SECRET_KEY                app secret, replace in production
JWT_SECRET_KEY            32+ random characters in production
JWT_EXPIRES_HOURS         default 12
CORS_ORIGINS              exact origins, never "*" in production
UPLOAD_DIR                attachment storage root
MAX_UPLOAD_MB             default 5
VERIFICATION_UPLOAD_DIR   private evidence root
VERIFICATION_HMAC_SECRET  keyed HMAC for duplicate-ID detection
RATELIMIT_AUTH_PER_MINUTE default 30
```

---

## 8. Data Model

Thirteen tables:

| Table | Purpose |
|---|---|
| `barangays` | Tenant. 31 Cabadbaran seeds; slug, PSGC, city/province, prefix, policy JSON, workflow JSON. |
| `roles` | Role definitions (`resident`, `staff`, `admin`, `super_admin`). |
| `users` | Login, role FK, tenant, verification status, permission overrides, consent. |
| `resident_profiles` | Address, contact, birthdate, purok. |
| `document_types` | Stable admin-facing service shell, unique name per barangay. |
| `document_type_versions` | Immutable published content: schema, notes, instructions, publisher. |
| `document_requirements` | Legacy flat checklist. Kept but unused; remove after old DBs age out. |
| `document_requests` | Reference number, tenant, resident, version, form data, terms snapshot, requirements flag. |
| `request_status_history` | Append-only transition log: actor, previous, new, remarks, timestamp. |
| `request_attachments` | File metadata, optional `requirement_key`, storage path. |
| `identity_verifications` | Evidence paths, status, reviewer, decision, last-four digits, keyed hash. |
| `notifications` | In-app messages, tenant-scoped, read state. |
| `audit_logs` | Actor, action, target, detail, timestamp. |

Key invariants:

- `document_requests.terms_snapshot` is the contract the resident saw. It is
  never updated by a later catalog edit.
- `request_status_history` is append-only.
- Published document versions are immutable; editing creates a new draft.
- Identity evidence lives outside the database and outside any static web root.
- Reference numbers are `{BARANGAY_PREFIX}-{YYYY}-{id:06d}` and never change.

---

## 9. Request Workflow

Canonical statuses (keys never change):

```
Submitted → Under Review → Needs Correction → Under Review → Processing
   → Ready for Pickup → Completed
   ↘ Rejected
   ↘ Cancelled (where enabled)
```

| From → To | Actor | Rule |
|---|---|---|
| Submitted → Under Review | Staff | Blocked while required attachments are missing or verification is required. |
| Under Review → Needs Correction | Staff | Remarks mandatory. |
| Under Review → Processing | Staff | Approval for processing, not completion. |
| Under Review → Rejected | Staff | Reason mandatory. |
| Needs Correction → Under Review | Resident | Resubmit. |
| Needs Correction → Cancelled | Resident (own) | Policy-dependent. |
| Processing → Ready for Pickup | Staff | Pickup instructions. |
| Processing → Needs Correction | Staff | Deficiency found mid-processing. |
| Ready for Pickup → Completed | Staff | Only after the barangay's completion procedure. |
| Ready for Pickup → Needs Correction | Staff | Rare, with instructions. |
| Submitted → Cancelled | Resident (own) / Staff | Before review, where enabled. |

Terminal: `Completed`, `Rejected`, `Cancelled`. No transition out of them.
Configuration can rename labels and disable transitions, but it cannot create
new statuses, make correction/rejection remarks optional, or strand an active
request.

---

## 10. Dynamic Document Services

A `DocumentType` is the logical service. What residents see lives in an
immutable `DocumentTypeVersion`.

```
draft ──validate──▶ published ──superseded──▶ retired
  ▲                     │
  └── edit creates a new draft
```

- Supported field types: `text`, `textarea`, `number`, `date`, `select`,
  `checkbox`. Attachment slots are structured separately.
- `show_if` is rejected at validation rather than silently ignored.
- Unknown form keys, invalid select values, missing required fields, wrong file
  types, and oversized files are rejected server-side.
- A request stores the full published schema, terms, fee/processing notes, and
  document name at submission.
- Staff cannot move `Submitted → Under Review` while a required slot is empty
  (`422 requirements_incomplete`).
- Attachment slots inherit and can only tighten the global 5 MB cap.
- Publishing is audited (`catalog.published`); version history is read-only in
  the UI today.

The proof that configuration is data, not code: **Poblacion 9 and La Union
serve the same three service names with different fields, different required
files, different status labels, and different cancellation policy — with zero
per-barangay branches.**

---

## 11. Offline Mode

Requirement: a resident with no connection can still file a request and trust it
will be sent exactly once.

- Local outbox persisted in `SharedPreferences`; drafts survive restart and
  sign-out.
- Client-only states: `Waiting for internet`, `Not sent`.
- Drafts show a `DRAFT-XXXXXX` label, never a `BF-` / barangay reference.
- Every attempt carries a per-draft `client_token`. `POST /api/requests` is
  idempotent on `(resident_user_id, client_token)`; a replay returns the
  original request with 200 instead of creating a duplicate.
- Sync triggers: queuing a draft, a 15-second retry, app resume, "Send now".
- Server validation rejects the draft with a visible message; a 401 pauses the
  queue and keeps every draft.
- Attachments are not queued; the resident attaches after the request syncs.
- The document catalog is snapshotted to disk. Request statuses are never served
  from disk because a stale status would be worse than an honest offline state.

---

## 12. Identity Verification and Privacy

### 12.1 Policy is data

Each barangay chooses:

- `none` — no evidence collected.
- `selected` — only named document types are gated.
- `all` — every resident must be verified before filing.

Policy fields include accepted ID types, whether ID back / selfie / proof of
residency are required, address-match strictness, retention days, and a
server-owned `policy_version`. `precheck_enabled` and match-score fields exist
but are inert: **nothing auto-approves or auto-rejects during the pilot.**

### 12.2 States

```
not_required
not_submitted → pending_review → verified
                       ├── needs_resubmission → pending_review
                       └── rejected → pending_review (appeal)
verified → rejected (revocation, audited)
verified → expired (only if policy defines expiry)
```

Account creation is never blocked. A resident can sign in, browse, and read
notifications while verification is pending. Gated services are blocked at the
server, and the client mirrors the gate for UX.

### 12.3 Evidence handling

- Private directory outside the uploads tree and outside any static root.
- Magic-byte sniffing; a renamed file is refused.
- JPEG `APP1` and PNG `eXIf` metadata stripped. PDF metadata is **not** rewritten
  (documented limitation).
- Server-derived filenames, path-traversal guard.
- Only the last four digits of an ID number are stored; optional duplicate
  detection uses a keyed HMAC with a secret outside the database.
- Every evidence view/download writes `verification.evidence_viewed` **before**
  bytes leave.
- Decisions write `verification.decided` with reviewer, reason, and timestamp.
- Retention purge deletes files at the policy cutoff but keeps the row,
  decision, reason, reviewer, dates, and last four digits.

### 12.4 The six decisions the barangay must sign

These are unanswered. The seeded policies are **provisional demo values**.

1. Who must be verified: `none`, `selected`, or `all`?
2. What evidence is required: ID front only, ID back, selfie, proof of
   residency? Which ID types are accepted?
3. Who reviews evidence: admin only, named staff, or a named desk? Who covers
   absences?
4. How strict is address matching: none, municipality, barangay, or purok?
5. How long is evidence retained? (Must be signed together with the backup
   window, because deletion does not rewrite backups.)
6. What consent wording does the resident agree to?

Decision sheet: `docs/verification-decisions-sheet.md`.

---

## 13. Design System and UI State

The product is a civic app used by residents of all ages, including elderly
users. Legibility and touch targets are product requirements, not polish.

### 13.1 Tokens

- Brand primary: `#4338CA` (indigo). Dark: `#312E81`. Soft: `#EEECFF`.
- Accent orange: `#F97316`. Success green: `#15803D`. Danger red: `#BE123C`.
- Canvas: `#F6F5F1`. Ink: `#1E293B`. Muted: `#475569` (WCAG AA corrected from
  the Figma value).
- Type scale: 10 / 11 / 12 / 13 for recurring text; display headings stay
  contextual.
- Minimum tap target: 44 px.
- Radii: 14 / 20 / 28. Motion ease: cubic-bezier(.16, 1, .3, 1).
- Full light and dark palettes in `lib/theme/app_colors.dart`.

The original Phase 2 spec called for blue/white. The owner explicitly approved
the purple soft-minimalist Figma direction on 2026-10-16; that decision stands.

### 13.2 Accessibility and UX rules

- Every status chip has a distinct icon, not color alone.
- Icon-only buttons require a semantic label; `_IconBtn` enforces it at compile
  time.
- Every tappable clears 44×44.
- Text scaling is a root-level `TextScaler`, persisted per device.
- Home is intentionally non-scrolling on phones; layout tests assert no
  overflow at 320×640, 390×844, and 1280×800.
- Empty states: a filtered miss always offers a way out of the filter; a
  genuinely empty screen offers the action that starts the task.
- Dark mode has explicit tests for chips, timeline connectors, form footers,
  success halos, and verification filters.

### 13.3 UI campaign status

Phases 1–10 are complete. Phase 10 was the final P3 cleanup: contact-number
normalization, tap-target audit, one sentence per empty situation, and raw-color
/ unlabeled-icon audits. There is no active UI phase.

---

## 14. Business Model and Market

> Source: `tools/build_ignite_deck.py` and the generated
> `barangay-flow-ignite-milestone.pptx` (Ignite Venture Milestone, Modules 5–7).
> Figures are planning estimates, not audited results.

### 14.1 Stage and customer

- **Stage:** student venture, pre-revenue, pilot-ready product.
- **Buyer:** the barangay (captain / admin), not the resident.
- **User:** residents filing clearances, residency, and indigency certificates.
- **Economic buyer for expansion:** the city LGU.
- **Beachhead:** Cabadbaran City, Agusan del Norte. 31 barangays, 3–5 in the
  first pilot: Poblacion 9, Poblacion 4, La Union, Sanghan, Bay-ang.

### 14.2 Pricing

| Tier | Price | Includes |
|---|---|---|
| Pilot | ₱0 for 90 days | 1 barangay, core workflow, 2 staff seats, feedback commitment |
| Barangay | ₱1,000 / month | Unlimited staff, identity verification + audit, reports, 10 GB storage, email support |
| City | ₱1,500 / barangay / month | Multi-barangay oversight, priority support, custom retention, quarterly review |
| Setup | ₱5,000 one-time | Waived for the pilot |
| Add-ons | SMS at cost + 30%; exports ₱200/month | Optional |

Marginal cost per barangay is estimated at **₱200–250/month** (hosting,
PostgreSQL, attachment storage, support, onboarding).

### 14.3 Market sizing (bottoms-up)

| Metric | Estimate | Basis |
|---|---|---|
| TAM | ₱250M–750M / year | 42,000 barangays × ₱500–1,500/month |
| SAM | ₱60M–200M / year | 10,000–12,000 digitally ready barangays |
| SOM | ₱0.2M–1M ARR by year 4 | 30–50 barangays in one province cluster |

The SOM is deliberately under 0.4% of SAM to survive scrutiny. The plan is
land-and-expand inside one city, one hall at a time, then one province.

### 14.4 Competitive landscape

| Alternative | Cost to barangay | Fit | Where it breaks |
|---|---|---|---|
| Pen and paper + walk-in | ₱0 software | Low | No status, no queue, paper loss |
| Facebook page + Excel | ₱0–500/mo | Low | DMs are not requests; no audit trail |
| Google Forms + Sheets | ₱0–600/mo | Low–Med | No roles, timeline, or attachment control |
| National government platforms | Free | Med | National scope; not a barangay queue |
| Generic ticketing SaaS | ₱1,500+/agent/mo | Med | No document types, fees, pickup, residency |
| Commercial barangay SaaS | ₱5k–15k/mo | High | Price and rigid templates |
| Custom LGU contractor | ₱150k–500k build | High | Slow, costly, no product updates |

**Wedge:** purpose-built barangay workflow at a price a single barangay can
approve, with data-only configuration and an audit trail.

### 14.5 Go-to-market

1. Pilot barangay as the reference account.
2. Hall posters, announcements, and Facebook community groups.
3. City LGU referral and city league demos.
4. Staff training as onboarding.
5. Land-and-expand: one city relationship unlocks many barangays; support is
   geographically dense; referrals travel through the city league.

### 14.6 Moat (current and intended)

- Workflow fit: document types, fees, pickup, residency, and corrections are
  first-class, not generic form fields.
- Data-only configuration: two materially different barangays, zero code
  branches.
- Immutable snapshots and auditability: a published change never rewrites a
  filed request.
- Identity verification with private evidence and audited review.
- Density: one city relationship creates reference selling and low support cost.

The moat is not technical lock-in. It is workflow specificity plus trust.

---

## 15. Traction and Evidence

### 15.1 Executed evidence

| Evidence | Result |
|---|---|
| Backend suite | 171 tests passing on SQLite and on PostgreSQL 18.6 |
| Flutter suite | 207 tests passing |
| Flutter analyze | 10 info-level lints, 0 errors, 0 warnings |
| Pilot walkthrough | 88 checks, 0 failed, two complete barangay journeys |
| PostgreSQL phase checks | 123 checks, 0 failed |
| Migration round trip | upgrade → downgrade → upgrade clean |
| Seed idempotency | identical counts across repeated runs |
| `alembic check` on PostgreSQL | no schema drift |
| Backup → restore | seed counts, request snapshot, verification record, schema head intact |
| Purge rehearsal | dry run → apply → rerun is a genuine no-op; decision row kept |
| Privacy scan | notifications, audit, errors, and logs contain no ID number, path, JWT, password, or token |

### 15.2 What the pilot proved

- Two barangays can behave differently through data configuration alone.
- Tenant isolation holds across requests, attachments, evidence, reports, and
  audit.
- Permission boundaries hold: staff without `verifications.review` see nothing.
- Both a gated and an ungated resident lifecycle work end to end.
- Snapshot immutability survives a catalog publish.
- The app runs on PostgreSQL, not only the SQLite fallback.

### 15.3 What the pilot did not prove

- Demand, activation, or retention with real residents.
- Willingness to pay.
- That the consent wording and verification policy are acceptable to a barangay.
- That onboarding scales beyond two configurations.
- That the operational controls (purge, backups, incidents) run in production.

No human feedback session has been run. `docs/pilot-feedback-templates.md`
contains the scripts; they are templates, not results.

---

## 16. Roadmap

### 16.1 Now — close the pilot blockers

1. Run 3 resident and 2 staff think-aloud sessions using the feedback templates.
2. Run 5 willingness-to-pay interviews.
3. Get the six identity-verification decisions signed.
4. Publish a real policy version, grant `verifications.review` to a named
   reviewer, and schedule the purge job.
5. Set real `JWT_SECRET_KEY` and `VERIFICATION_HMAC_SECRET` (32+ bytes).
6. Rehearse backup/restore on staging with pilot data and decide whether the
   evidence directory is included.
7. Write the reviewer rubric for address matching and the DSAR/appeal owner.

### 16.2 Next 90 days

- Run the 90-day mock-data pilot in the two configurations.
- Measure six metrics: submissions/day, time to first review, time to
  completion, rejection reasons, correction rate, reviewer minutes/submission.
- Use the numbers to decide whether to expand to 3–5 barangays in Cabadbaran.
- Only then consider city-wide onboarding.

### 16.3 v0.2 backlog

- Refresh tokens and session management.
- Password reset flow.
- Resident-initiated account deletion and per-account export/delete.
- Multiple attachments in one picker action.
- Mobile share-sheet / gallery save for downloads.
- Report exports (CSV/PDF).
- Reverse-proxy rate limits and HSTS.
- Scheduled nightly `pg_dump` and restore drills.
- In-app evidence viewer (reviewers currently download files).
- Per-permission editor in the admin UI.
- Revert to a previous document-type version; draft concurrency token.
- PostgreSQL coverage in CI.
- Platform (`super_admin`) endpoints and a city oversight view.
- Server-configurable consent text.
- OCR only after 90 days of real data and a privacy/security/cost review.
- Cebuano resident copy if the pilot asks for it.

### 16.4 Later (not v0.2)

- Appointment scheduling, online payments, SMS notifications.
- Full eKYC, liveness, facial recognition, PhilSys eVerify.
- Multi-barangay resident membership.
- Provincial or national dashboards.
- Billing/subscriptions.

---

## 17. Unit Economics (planning)

| Item | Estimate |
|---|---|
| Price per barangay | ₱1,000/month (standard), ₱1,500/month (city tier) |
| Marginal cost per barangay | ₱200–250/month |
| Gross margin | ~75–80% before support labor |
| Setup fee | ₱5,000 one-time, waived for pilot |
| Break-even | ~3–5 paying barangays cover hosting and tooling; labor is the real cost |

These are assumptions for the venture milestone, not measured results.

---

## 18. Open Decisions and Blockers

### 18.1 Blocking a real-data pilot

| # | Blocker | Closes when |
|---|---|---|
| 1 | Six verification decisions unsigned | Signed decision sheet per barangay |
| 2 | Purge job not scheduled or observed | Scheduler entry + dry run + first `--apply` + audit row |
| 3 | `VERIFICATION_HMAC_SECRET` unset | Real 32+ byte secret in the environment |
| 4 | No named reviewer holds `verifications.review` | Decision 3 answered + API grant |
| 5 | Backup/restore only rehearsed on a disposable cluster | Staging restore with pilot data |
| 6 | Evidence-backup decision open | Written include/exclude decision |
| 7 | Consent wording is a client constant | Decision 6 recorded; release if changed |
| 8 | No agreed access/correction/appeal owner | Named process and owner |
| 9 | Dev JWT secret is 18 bytes | 32+ byte secret before go-live |
| 10 | No CI PostgreSQL job | Disposable PG service + `alembic check` |

### 18.2 Decisions for the city / barangay

1. Which 3–5 Cabadbaran barangays are the pilot? Who signs the MOU/DPA?
2. Verification policy: `none`, `selected`, or `all`?
3. Evidence set and accepted ID types.
4. Who reviews evidence, and who covers absences?
5. Address-match strictness.
6. Retention period, signed with the backup window.
7. Contracting: city MOU, per-barangay MOA, or both?
8. Document services, fields, fees, and pickup rules per barangay.
9. Is cancellation supported? Which transitions are disabled?
10. Is a city dashboard required for the pilot?
11. English/Filipino only, or Cebuano at launch?
12. OCR: defer, or fund after the pilot?

---

## 19. Risks

| Risk | Severity | Mitigation |
|---|---|---|
| Real ID collected under a provisional policy | Critical | Hard rule: mock data only until the decision sheet is signed. |
| Evidence accumulates because the purge job never runs | Critical | Schedule + observe the first run before real data. |
| Weak or shared secrets in deployment | Critical | 32+ byte secrets, rotate, never commit. |
| Cross-tenant leak | High | Central tenant helper, 404 on mismatch, negative test matrix. |
| Reviewer downloads create copies outside audit | High | In-app viewer or a written no-download/no-forward rule. |
| No named reviewer stalls every new resident | High (operational) | Decision 3 + grant + cover. |
| Retention + backups over-retain | High (legal) | Sign both numbers; state the maximum in the privacy notice. |
| One developer / bus factor | High | This document, runbooks, and tests are the handoff. |
| Doc drift: Flask references, stale phase status | Medium | This file is authoritative; fix stale sections when touched. |
| No CI PostgreSQL coverage | Medium | Add a CI service; run `alembic check`. |
| Temporary quick-tunnel staging URL rotates | Medium | Named tunnel or real domain before a release. |
| City-wide expansion before metrics | Medium | No-go until 90-day pilot numbers exist. |
| Scope creep into full eKYC | Medium | Manual-first; OCR off by default. |
| Election-cycle politics | Medium | Written MOU; avoid dependence on one official. |

---

## 20. Repository Map and Commands

### 20.1 Top level

```
barangay_flow/
  lib/                    Flutter app (resident + staff + platform)
  test/                   Flutter tests (207)
  backend/                FastAPI API, models, services, migrations, tests
  docs/                   Requirements, phases, pilot evidence, runbooks
  tools/                  Pilot harness, PG checks, purge tool, deck builders
  assets/                 Lottie splash, branding SVG
  android/ ios/ web/ ...  Flutter platform shells
  .env.example            Environment template
  MASTER_PROJECT_CONTEXT.md  This file
```

### 20.2 Run the app

```bash
# Flutter
flutter pub get
flutter analyze
flutter test
flutter run                      # resident mobile (device/emulator)
flutter run -d chrome            # staff web console

# Point at a LAN backend from a phone
flutter run --dart-define=API_BASE_URL=http://192.168.1.5:5000

# Release build falls back to the temporary staging tunnel; override it:
flutter build apk --release --dart-define=API_BASE_URL=https://api.example
```

### 20.3 Run the backend

```bash
cd backend
pip install -r requirements.txt
copy ..\.env.example .env

# PostgreSQL (recommended)
docker compose up -d db
$env:DATABASE_URL = "postgresql://postgres:postgres@localhost:5432/barangayflow"
python -m alembic upgrade head
python -m seed
python -m pytest tests/ -q

# Start the API
uvicorn app:app --port 5000 --reload
```

Health: `GET http://localhost:5000/api/health` → `{"success": true, "message": "ok"}`
Interactive docs: `http://localhost:5000/docs`

Without `DATABASE_URL`, the API and tests use `backend/barangayflow_dev.db`
(gitignored, dev only).

### 20.4 Demo accounts (fictional, seed only)

| Email | Password | Role | Barangay |
|---|---|---|---|
| `maria.santos@example.com` | `Resident123!` | Resident | Poblacion 9 |
| `alex.rivera@example.com` | `Staff123!` | Staff | Poblacion 9 |
| `p9.admin@example.com` | `Admin123!` | Admin | Poblacion 9 |
| `launion.resident@example.com` | `Resident123!` | Resident | La Union |
| `launion.staff@example.com` | `Staff123!` | Staff | La Union |
| `admin@example.com` | `Admin123!` | Super admin | None |

### 20.5 Tools

| Command (from repo root) | Purpose |
|---|---|
| `python tools/pilot_walkthrough.py` | Two-barangay end-to-end harness; writes the transcript. |
| `python tools/purge_verification_evidence.py` | Retention dry run; add `--apply` to delete. |
| `python tools/check_phase_a_postgres.py` | Phase A migration/isolation checks on PostgreSQL. |
| `python tools/check_phase_b_postgres.py` | Phase B catalog/version checks. |
| `python tools/check_phase_c_postgres.py` | Phase C workflow checks. |
| `python tools/check_phase_d_postgres.py` | Phase D verification checks. |
| `python tools/build_ignite_deck.py` | Regenerate the venture milestone deck. |
| `python tools/build_lean_canvas_pptx.py` | Regenerate the lean canvas deck. |

PostgreSQL suite (opt-in):

```bash
cd backend
DATABASE_URL=postgresql://postgres@127.0.0.1:55437/bf_pytest \
TEST_DATABASE_URL=postgresql://postgres@127.0.0.1:55437/bf_pytest \
  python -m pytest tests/ -q
```

`TEST_DATABASE_URL` is deliberately separate from `DATABASE_URL` so a test run
can never truncate a developer's database.

---

## 21. Conventions and Guardrails

### 21.1 Working rules

1. **One phase at a time.** Branch, implement, verify, commit, stop for review.
2. **Never claim unverified work.** If a route, migration, or screen is not in
   the tree and tested, it does not exist in the docs either.
3. **Mock data only** until the barangay signs the decision sheet and the
   operational checklist.
4. **The backend is authoritative.** Client validation is UX. Hiding a button is
   not security.
5. **Update the phase record** when implementation deviates from a plan.
6. **Do not delete user work.** Inspect unfamiliar files before overwriting.

### 21.2 Backend rules

- Tenant from the database user row, never from JWT claims.
- Scope every tenant-owned query through `services/tenancy.py`.
- Cross-tenant reads return 404.
- Published versions are immutable; never rewrite a request snapshot.
- Append-only history and audit; no hand-deleting rows that history depends on.
- Validate file bytes, cap size, strip metadata where supported.
- No PII, passwords, tokens, or file bytes in logs or audit detail.

### 21.3 Frontend rules

- Font sizes use `AppTokens`; headings are the documented exception.
- Every icon-only control has a semantic label.
- Every tap target is at least 44×44.
- Status chips keep distinct icons; `stageIcons` in `status_timeline.dart` must
  stay in sync.
- Home must not scroll on phones; layout tests enforce the height budget.
- Loud reload for user action, quiet poll for background refresh.
- Home pull-to-refresh uses the custom `_PullRefresher`, not `RefreshIndicator`.
- Do not change chip (`fsMeta` + `w800`) or timeline (`fsSmall`) text styles
  without updating the tests that locate widgets by style.

### 21.4 Windows / test gotchas

- PowerShell does not recurse with `Select-String lib\**\*.dart`; use
  `Get-ChildItem lib -Recurse -Filter *.dart | Select-String ...`.
- Prefer `[System.IO.File]::ReadAllText/WriteAllText` for bulk text edits to
  preserve encoding.
- Screens that poll with `LiveRefresh` hang under `pumpAndSettle`; pump in fixed
  steps instead.
- `Eyebrow` uppercases text, so `find.text('1 unread')` fails while
  `find.text('1 UNREAD')` passes.

### 21.5 Stack naming

The backend is **FastAPI**, not Flask. `docs/development-phases.md` still says
Flask in its locked-stack line and should be corrected when next touched. Do not
rewrite the backend to Flask.

---

## 22. Document Index and Doc Drift

### 22.1 Authoritative sources

| Topic | File |
|---|---|
| Current state, strategy, business context | `MASTER_PROJECT_CONTEXT.md` (this file) |
| Original MVP phases and workflow | `docs/development-phases.md` |
| Requirements and status table | `docs/requirements.md` |
| Multi-barangay / verification plan and implementation records | `docs/multi-barangay-and-verification-plan.md` |
| Pilot validation evidence | `docs/pilot-validation-report.md` |
| Pilot operations, retention, backup, incidents | `docs/pilot-operations.md` |
| Decision sheet to sign | `docs/verification-decisions-sheet.md` |
| Feedback scripts | `docs/pilot-feedback-templates.md` |
| Demo script | `docs/demo-script.md` |
| Interface design spec (historical) | `docs/design.md` |
| UI campaign history and gotchas | `docs/ui-ux-continuation-prompt.md` |
| v0.2 deferred backlog | `docs/v02-backlog.md` |
| Setup and API summary | `README.md` |

### 22.2 Known doc drift

- `README.md` predates Phases A–E. It still describes a single-barangay v0.1 and
  does not mention multi-barangay, verification, offline, or the Cabadbaran
  pilot.
- `docs/development-phases.md` says the stack is Flask and still ends with
  "Next actionable task: Phase 0 only." Both are stale.
- `docs/ui-ux-continuation-prompt.md` says all 8 UI phases are complete and the
  tip is `4b26f48`. Phases 9 and 10 have since shipped; the tip is `9b925a6`.
- `docs/design.md` describes the original blue/white palette. The approved UI is
  the purple token set in `lib/theme/app_tokens.dart`.
- `pubspec.yaml` still carries the template description and `1.0.0+1`; release
  naming has not been set.
- The README says PostgreSQL pins `postgres:18`; the validated runtime is 18.6.

Fix these when touching the files. Do not treat them as current truth.

---

## 23. Glossary

| Term | Meaning |
|---|---|
| Barangay | Smallest Philippine local government unit; the tenant and data owner. |
| Cabadbaran | City in Agusan del Norte, Caraga; the pilot city. |
| PSGC | Philippine Standard Geographic Code; stable identifier for a barangay. |
| Clearance | Barangay clearance; a common requested document. |
| Residency certificate | Proof that a person lives in the barangay. |
| Indigency certificate | Proof of low income for benefits or assistance. |
| Purok | Sub-village cluster inside a barangay. |
| DPA | Data Privacy Act of 2012 (Philippines). |
| DSAR | Data subject access/correction request. |
| eKYC | Electronic know-your-customer; out of scope. |
| OCR | Optical character recognition; assessed and deferred. |
| HMAC | Keyed hash used for optional duplicate-ID detection. |
| Terms snapshot | The exact service terms a resident saw when filing. |
| Canonical status | Stable internal status key; display label may differ per barangay. |
| Tenant | A barangay; the isolation boundary. |
| Super admin | Platform-level role with no barangay membership. |

---

## 24. How to Update This File

Update it when any of these change:

- the stable branch tip, test counts, or schema head;
- a phase ships or a new phase starts;
- pricing, market assumptions, or pilot geography change;
- a blocker is closed or a new one appears;
- a document becomes authoritative or stale.

Keep the "Last updated" date honest. If a number is a planning estimate, say so.
If something is not verified, say that too. This file is only useful if it
stays more accurate than the deck.
