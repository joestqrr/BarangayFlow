# Implementation Prompt — BarangayFlow Phase D

Paste the block below into the coding AI. It is deliberately scoped to
**Phase D — Identity verification** so the model does not drift into Phase E.

---

You are a senior full-stack engineer working on **BarangayFlow**, a barangay
document-request system built with Flutter and FastAPI.

## Mission

Implement **Phase D — Identity verification** from
`docs/multi-barangay-and-verification-plan.md` for the **Cabadbaran City pilot**.

Read the plan first. It is the source of truth. Implement Phase D only. Do not
start Phase E until the user explicitly approves.

**Phases A, B and C are done.** Tenant isolation, roles/permissions, the public
directory and the Cabadbaran seed landed in Phase A (`c838c80`, migration
`c3f1a7b90d24`). Versioned document services, validated schemas, immutable
snapshots and the `requirements_incomplete` gate landed in Phase B (migration
`b4e7c1a90f26`). The single workflow authority (`services/workflow.py`),
per-barangay labels, the cancellation flag, required remarks, the stranding
gate and `workflow.published` auditing landed in Phase C (`33b2a11`, no
migration). Current state: **123 backend tests, 157 Flutter tests, both green**;
`tools/check_phase_c_postgres.py` passes 21 checks on a disposable PostgreSQL
cluster; `flutter analyze` shows 10 pre-existing info lints. Migration head is
**`b4e7c1a90f26`**.

This is an implementation task, not a planning task. Make the code changes, add
the migration, update the seed, add tests, run them, and report the results.

## Before you start: decisions that are not yours to invent

Plan §17 items 2–6 must be answered by the project owner and the participating
barangay before this feature touches a real resident. Do not guess them into
production:

1. **Verification mode for Cabadbaran** — `none`, `selected`, or `all`?
   (Plan §8.1 proposes `all` for the pilot; that is a proposal, not a decision.)
2. **Evidence set** — ID front only, plus back, plus selfie, plus proof of
   residency?
3. **Who reviews** — `staff` or `admin`? `verifications.review` is an explicit
   permission, not a role.
4. **Address strictness** — municipality-level plus proof of residency, or
   barangay-level when the ID shows one?
5. **Retention** — how long for rejected/unused evidence, and for decision
   metadata?

If they are unanswered when you start: implement the **capability** with the
plan's documented defaults, make the policy data (never code), and say plainly
in your report that no real evidence may be collected until they are confirmed.
Use fictional data only.

**Current decision (recorded):** the team is building Phase D against **mock
data** for now. That unblocks the capability, the migration, the state machine,
the seed and the UI. It does **not** make the seeds authoritative: the two pilot
policies stay provisional, no real ID is uploaded, and the seeding rules below
still fail loudly if a policy is invalid. Revisit the five questions above
before the first real submission.

## Repository and stack — verify, do not assume

- Flutter app in `lib/` (resident mobile and staff web in one codebase).
- Backend in `backend/`: **FastAPI + SQLAlchemy + Alembic**. Do **not** rewrite
  to Flask; stale docs say Flask.
- PostgreSQL is authoritative; SQLite is the local fallback when `DATABASE_URL`
  is unset. Both dialects must work. Use `sqlalchemy.JSON`, not `JSONB`; use
  `batch_alter_table` where SQLite needs a rebuild.
- Envelope: `{"success": bool, "message": str, "data": ...}`; field-level
  validation adds `"errors": {field: message}`; machine refusals add
  `"code": "..."`.
- Auth is JWT, but role/barangay/permissions are **always re-derived from the
  database user row** via `backend/services/tenancy.py` (`tenant_of`,
  `tenant_query`, `require_permission`, `assert_user_barangay`). Never trust JWT
  claims or client ids. Cross-tenant access returns **404, never 403**.
- **Phase D needs a migration** — the first since `b4e7c1a90f26`. Never edit or
  delete an existing migration. Follow the naming pattern
  (`<rev>_phase_d_identity_verification.py`).
- Uploads today are **flat and unaudited**: `Config.UPLOAD_DIR` (default
  `backend/uploads`), `ALLOWED_MIME` keyed off the client-declared
  `file.content_type`, no magic-byte check, no EXIF stripping, and
  `GET /api/requests/{id}/attachments/{aid}/download` authorizes by tenant
  visibility but writes no audit row. Plan §11.2 requires the missing pieces for
  identity evidence; do **not** weaken the existing attachment behaviour while
  adding them.
- `verifications.review` already exists in `models.PERMISSIONS`; it is granted
  to `admin` by role default and **not** to `staff`. `Barangay.verification_policy`
  is a JSON column from Phase A that nothing reads or validates today.
- Confirmed absent from the schema (this is your migration): `users.verification_status`,
  `users.consent_version`, `users.consent_at`, `resident_profiles.birthdate`,
  `resident_profiles.purok`, `document_requests.verification_policy_version`, and
  any `identity_verifications` table. Profile table is `resident_profiles`.
- The working tree may contain unrelated user changes. Inspect `git status` and
  diffs first. Do not revert or overwrite files you did not intend to change.
- Do not commit or push unless explicitly asked.

## Read before coding

- `docs/multi-barangay-and-verification-plan.md` — §5.2, §5.5, §5.6 (schema),
  §8 (policy, states, flow, matching, minimization, OCR seam, gating), §9
  (routes), §10 (UI), §11 (privacy, storage, audit, retention, HMAC), §12
  steps 10–11, §13 Phase D, §15 (verification and privacy tests), §17 items 2–6,
  and **§22.1 / §22.4** (what Phase C actually built, and the two things Phase D
  must close).
- `backend/services/workflow.py` — the house pattern to imitate: pure functions,
  `DEFAULT_*`, a read path that never raises, `validate_*(raw, db, tenant)` →
  `(config, errors)` with field-level keys, a stranding/consistency gate, and a
  `settings_json` payload. `services/verification.py` should feel like its
  sibling.
- `backend/services/requests.py` — `transition` (the gate goes beside the
  `requirements_incomplete` check), `upload_dir`, `ALLOWED_MIME`,
  `request_json`, `NOTIFICATION_COPY`.
- `backend/routes/requests.py` — `create_request`, `upload_attachment`,
  `download_attachment`, `_error_response`. `backend/routes/admin.py` — the
  Phase C `GET`/`PATCH /api/admin/barangay` you will extend.
- `backend/routes/auth.py` — registration and profile update, for `birthdate`,
  `purok`, consent. `backend/routes/staff.py` — queue conventions and
  `require_permission` usage.
- `backend/models/__init__.py` — `User`, `ResidentProfile`, `Barangay`,
  `DocumentRequest`, `AuditLog`, `Notification`, `PERMISSIONS`,
  `ROLE_PERMISSIONS`.
- `backend/seed.py` — `WORKFLOW_CONFIGS` / `_seed_workflow_configs`, the
  idempotent, validate-at-seed-time pattern to copy for policies.
- `backend/tests/conftest.py`, `factories.py`, `test_dynamic_requests.py` (the
  `files={"file": (...)}` upload idiom) and `test_workflow.py` (the Phase C test
  shape worth matching).
- Flutter: `lib/api/document_schema.dart` and `lib/api/workflow.dart` (payload
  parsing style), `lib/api/auth_session.dart` (`can(permission)`),
  `lib/screens/resident/resident_flow.dart` (submit path, home banner),
  `lib/offline/request_draft.dart` + `offline_sync.dart` (must not queue a draft
  the server will refuse), `lib/screens/staff/staff_manage.dart`
  (`StaffSettings`) and `staff_app.dart` (queue + review conventions).

## Phase D scope — implement only this

### 1. Baseline inspection (report before changing anything)

- Confirm which verification columns and tables exist today (expected: none of
  the list above). State it explicitly rather than assuming.
- Where `verification_policy` is defined and where it is read (expected:
  defined Phase A, read nowhere).
- Every place a resident can create a request, and every place a request moves
  `Submitted → Under Review`. The gate needs both.
- How attachments are stored, served, and authorized; whether any file is
  reachable without authentication. This decides where evidence may live.
- What the offline outbox does today on "New request", and what it would do if
  the server would refuse with `verification_required`.
- What `_error_response` and the Flutter `ApiException` carry (`errors`, `code`).

Then implement the rest.

### 2. Migration on top of `b4e7c1a90f26`

Smallest safe schema per plan §5.2 and §5.6:

- `users.verification_status` (String(30), NOT NULL, default `not_required`,
  indexed), `users.consent_version` (String(20), nullable), `users.consent_at`
  (nullable timestamp).
- `resident_profiles.birthdate` (Date, nullable), `resident_profiles.purok`
  (String(120), nullable).
- `identity_verifications` exactly as §5.6 — including `policy_version`,
  `id_number_hmac` (indexed), `id_number_last4`, `extracted_fields`,
  `match_score`, `match_details`, `reviewer_user_id`, `reviewed_at`,
  `decision_reason`, `submitted_at`, `created_at`, and
  `Index("ix_verifications_barangay_status", "barangay_id", "status")`.
- `document_requests.verification_policy_version` (Integer, nullable).

Rules:

- **No evidence backfill.** Existing users get `not_required` from the column
  default; the §8.7 policy reconciliation is a runtime action, not a migration
  guess. Say this in the migration docstring.
- Downgrade must drop every addition cleanly, including the Composite index and
  the table, in dependency order.
- Extend `tests/test_migration.py`: fresh upgrade, downgrade, legacy rows
  (users, requests, attachments), re-upgrade — on SQLite, and mirrored in the
  PostgreSQL script.
- If you conclude a column is unnecessary, list it and why — smallest safe
  implementation wins.

### 3. `backend/services/verification.py` (new) — policy and state authority

One module owns the policy and the state machine, the way `workflow.py` owns
the lifecycle:

- `DEFAULT_POLICY` and `load_policy(barangay, warnings=None)` — merge stored
  JSON over defaults; **never raise on the read path**; a malformed blob
  degrades to defaults plus a recorded warning, because a bad policy must not
  brick a barangay's signup.
- `validate_policy(raw, db, barangay_id)` → `(policy, errors)` with field-level
  keys (`mode`, `accepted_id_types`, `retention_days`, …). Unknown top-level
  keys are rejected, not ignored. Policy is data, never code: no expressions,
  templates, scripts, or stored HTML.
- Mode is `none` | `selected` | `all`. `required_document_type_ids` must be
  published document types belonging to **that** barangay. `mode=selected` with
  an empty list is refused. Booleans must be booleans. `retention_days` is a
  positive integer or null. `policy_version` increments on a successful publish;
  the client never supplies it.
- `required_for(policy, document_type_id)` → bool, the single gating predicate.
- The state machine: `not_required`, `not_submitted`, `pending_review`,
  `needs_resubmission`, `verified`, `rejected`, `expired`, with exactly the
  transitions in plan §8.2 (`not_submitted → pending_review`;
  `pending_review → verified | needs_resubmission | rejected`;
  `needs_resubmission → pending_review`; `rejected → pending_review`;
  `verified → rejected`; `verified → expired` only if policy defines expiry).
  Anything else is refused with code `invalid_verification_transition`.
- `evidence_slots(policy)` — which uploads the current policy asks for, so the
  API and the UI agree without duplication.
- `status_json(user, verification, policy)` — status, reason, next action, and
  the policy summary a resident is allowed to see.
- No auto-approval, no auto-rejection, no score-based decision, anywhere.
- Deliver no OCR: keep the provider seam (`manual` default) only if it stays a
  stub; never send identity documents to a third party.

### 4. The gate — the one thing Phase D must not get wrong

- **Primary gate:** `POST /api/requests` returns **403**
  `{"code": "verification_required"}` when the barangay policy requires
  verification for that document type and the resident is not `verified`.
- **Defense in depth:** the same predicate inside `services/requests.transition`
  for `Submitted → Under Review`, as one check beside the existing
  `requirements_incomplete` gate (plan §22.4 asks for exactly this). A
  workflow configuration must **not** be able to disable it — add a test that
  proves it.
- `mode=none` never gates and never collects evidence. `mode=selected` gates only
  the listed document types.
- Never retroactive: requests submitted before a policy change are not blocked;
  `resubmit` and `cancel` on existing requests still work. Sign-in, catalog
  browsing, profile edits, notifications, and status reads are never gated.
- Reconciliation (§8.7): `not_required` is valid only while the policy is
  `none`. When the policy becomes `selected`/`all`, affected residents move to
  `not_submitted` and are gated for **new** submissions only. Implement this as
  an explicit, testable function and say who may trigger it.
- Stamp `document_requests.verification_policy_version` from the policy in force
  at submission time, and document what it is for.

### 5. Resident API and evidence storage

Routes per plan §9, all authenticated, all tenant-scoped from the user row:

| Method | Path | Notes |
|---|---|---|
| `GET` | `/api/verification/me` | Status, reason, next action, policy summary |
| `POST` | `/api/verification/submissions` | Multipart, slots from `evidence_slots(policy)` |
| `POST` | `/api/verification/resubmissions` | After `needs_resubmission` or `rejected` |

Storage and access (plan §11.2 — treat as hard requirements):

- `backend/uploads/private/{barangay_id}/verifications/{verification_id}/`,
  **outside any static root**, never served by a `StaticFiles` mount, never by a
  guessable-URL shortcut.
- Validate bytes, not only the declared MIME type; cap size with the existing
  `MAX_UPLOAD_MB`; strip EXIF before writing. If you skip EXIF stripping, say so
  in the report and explain why it is safe to defer.
- ID number is **optional** in the policy. When collected, store only
  `id_number_last4` plus a **keyed HMAC** with a secret from config (never in the
  database). Never store or log the plaintext number; never duplicate evidence
  into audit rows, error messages, or notifications.
- Every evidence read or download goes through an authenticated,
  permission-checked, **audited** endpoint.

### 6. Staff review API

| Method | Path | Permission | Notes |
|---|---|---|---|
| `GET` | `/api/staff/verifications?status=` | `verifications.review` | Own barangay only |
| `PATCH` | `/api/staff/verifications/{id}` | `verifications.review` | `{decision, reason}` |
| `GET` | `/api/staff/verifications/{id}/evidence/{slot}` | `verifications.review` | Audited on every view |

- Decisions: `approve`, `needs_resubmission`, `reject`. A reason is required for
  the last two; trim and reject whitespace-only.
- One transaction per decision: append-only audit row (`verification.decided`)
  with actor, timestamp, decision, reason, and policy version; update
  `users.verification_status`; write the resident notification. Evidence views
  write their own append-only audit row (`verification.evidence_viewed`).
- `verified → rejected` (revocation) is allowed but must be audited like any
  other decision.
- Never lock, delete, or block sign-in for an unreadable upload — that is
  `needs_resubmission`.
- Cross-tenant verification ids are **404**. A missing `verifications.review` is
  **403**. Decide whether `staff` should receive `verifications.review` by
  default and state the decision; Phase A grants it to `admin` only.

### 7. Admin policy endpoint

Extend the Phase C `GET`/`PATCH /api/admin/barangay` (`settings.edit`) with
`verification_policy`, or add a dedicated route if that keeps the merge rules
clear — justify the choice. Same discipline as Phase C:

- tenant from `tenant_of(user)`, never from the body;
- unsupported fields 422, not ignored; `super_admin` 403, cross-tenant 404;
- validation runs before any write, so a 422 persists nothing;
- one append-only `verification.policy.published` audit row with a compact
  before/after diff;
- Phase C deliberately refused to touch `verification_policy`; Phase D now owns
  it. Explain the interaction in your report.

### 8. Notifications

Copy for `submitted`, `verified`, `needs_resubmission`, `rejected`, and
`expired`, label-driven like Phase C. Never include an ID number, image, or
reason text that exposes evidence content beyond the decision summary the
resident may see in-app.

### 9. Seed

Give the two pilot tenants **materially different but valid** policies, seeded
idempotently (never overwrite an existing policy — same rule as
`_seed_workflow_configs`), and validated at seed time so a bad seed fails loudly:

- **Poblacion 9** — `mode: "all"`, ID + proof of residency, selfie off, manual
  review, retention per the plan's proposal.
- **La Union** — `mode: "none"`, proving the bypass path with zero code changes.

Mark both as **provisional** pending §17 decision 2 in the seed comment. Seed no
evidence rows; fictional residents only.

### 10. Flutter

1. **`lib/api/verification.dart` (new)** — `VerificationPolicy`,
   `VerificationStatus`, `evidenceSlots`, `isRequiredFor(documentTypeId)`,
   mirrored on the `document_schema.dart` / `workflow.dart` style. No status
   strings invented in widgets.
2. **Signup** — birthdate, purok, and a consent checkbox whose privacy text comes
   from the server policy, not a hardcoded promise. Account creation is never
   blocked by verification (plan §8.3).
3. **Verification screen** — state, what is collected, why, who reviews, how long
   it is held, how to challenge a decision; upload only the slots the policy
   asks for; show the reason on `needs_resubmission`/`rejected`; resubmit and
   appeal actions. It must never dead-end.
4. **Home** — a banner when verification is required and not complete.
5. **New request** — blocked client-side with the server's reason, while the
   server stays the only authority (§8.7).
6. **Offline** — cache verification status; never queue a draft the server will
   refuse; if the cached state is stale, say so instead of silently failing.
7. **Staff** — verification queue gated on `session.can('verifications.review')`,
   evidence viewer that does not persist images to disk or logs, and a decision
   dialog that enforces the required reason before sending.
8. **Staff settings** — a verification policy section next to the Phase C
   workflow section: mode, document-type selection when `selected`, ID types,
   slot switches, retention, server warnings before saving, and `ApiException.errors`
   mapped onto the offending field. Read-only without `settings.edit`.

### 11. Tests

Backend (`backend/tests/`):

- Policy validation matrix: unknown key, bad mode, `selected` with an empty or
  foreign document-type list, non-boolean flags, bad retention — each 422 with a
  field-level error and **no write**.
- Gate matrix for `none` / `selected` / `all` × documents inside and outside the
  selected set: allowed, or 403 `verification_required`, at submission.
- The `Submitted → Under Review` guard refuses an unverified resident even if the
  submission gate were bypassed, and **no workflow configuration can disable it**.
- Existing requests are unaffected by a later policy change; `resubmit`/`cancel`
  still work; sign-in, catalog, profile, and notifications stay open.
- State machine: every allowed transition succeeds, every other pair is
  `invalid_verification_transition`; `verified → expired` only with an expiry
  policy.
- No auto-approval: a submitted verification stays `pending_review` until a human
  acts, whatever the score.
- Evidence access: no `verifications.review` → 403; another barangay → 404; every
  successful view writes one audit row; no audit row leaks a path or ID number.
- Decisions: reason required for `needs_resubmission`/`reject`; actor and
  timestamp always recorded; account survives a rejection.
- Storage: private path not under any static root; oversized file refused; wrong
  bytes refused; (if implemented) EXIF removed.
- Migration: fresh upgrade, downgrade, legacy rows, re-upgrade; seed twice
  identical with two different policies.

Flutter (`test/`): banner for a required-and-missing status; blocked new request
with the server's message; each verification state renders its action;
queue hidden without `verifications.review`; required reason enforced in the
dialog; 422 errors land on the right settings field.

### 12. Explicitly out of scope for Phase D

Do **not** implement:

- OCR, eKYC, liveness, facial recognition, PhilSys/eVerify, or any paid KYC
  provider — reserve the seam, ship `manual`;
- any automatic decision, score threshold, or auto-expiry job that changes state
  without a human;
- platform (`super_admin`) endpoints, a city dashboard, cross-tenant support
  access to evidence;
- waitlist, payments, SMS, appointments;
- a rewrite to Flask;
- real resident data of any kind.

### 13. Optional, only if everything above is green

- `tools/purge_verification_evidence.py` — dry-run by default, refuses to run
  without an explicit confirmation flag, deletes only evidence past the policy's
  retention, never touches decision metadata or audit rows. Only if it stays
  small and tested.
- Consent version surfaced in the resident profile screen.

## Non-negotiable rules

- No automatic approval or rejection. A human decides; the score is a hint only.
- Evidence is private: authenticated, permission-checked, audited on every read.
- No plaintext ID numbers — last four digits plus a keyed HMAC, secret outside
  the database. No PII in logs, errors, analytics, or notification bodies.
- The server is the only gate. Hiding a button is not authorization, and no
  configuration may disable verification.
- Requests submitted before a policy change are never retroactively blocked.
- `request_status_history` and audit rows stay append-only.
- Canonical status keys never change; only labels are configurable.
- Preserve Phase A/B/C behaviour: tenant scoping, 404 on cross-tenant,
  `requirements_incomplete`, snapshot-based validation, the workflow authority,
  and `workflow.published` auditing.
- Both dialects must work: `sqlalchemy.JSON`, no `IS NOT` between columns,
  `batch_alter_table` where SQLite needs it.
- Match existing style: service functions returning error tuples, thin routes,
  `{success, message, data}` envelopes, `_error_response` for `errors`/`code`.
- Fictional data only. If a requirement is ambiguous, choose the smallest safe
  implementation and list the decision in your report.
- Do not revert unrelated user changes. Do not commit or push unless asked.

## Commands to run

From `backend/`:

```bash
python -m pytest tests/ -q
python -m alembic upgrade head
python -m alembic downgrade -1
python -m alembic upgrade head
python -m seed          # twice; results must be identical
python -m compileall -q .
```

Use a scratch database for the downgrade/upgrade cycle. If the local dev
`barangayflow_dev.db` is behind head, delete it and rebuild rather than editing
it by hand — it is gitignored local demo state.

Copy `tools/check_phase_c_postgres.py` to `tools/check_phase_d_postgres.py` and
adapt it: migrations from empty, the new columns and table, legacy backfill,
downgrade with data, re-upgrade, idempotent seed, both policies read back as
typed `json`, the gate honouring the stored policy, `verification_required`
refused/allowed correctly, evidence access audited, and no request rewritten by
a policy change. Run it against a **disposable** PostgreSQL cluster (binaries at
`C:\Program Files\PostgreSQL\18\bin`; `initdb` on a spare port — never the real
server). Note that `tests/conftest.py` builds SQLite unconditionally, so the
suite cannot be pointed at PostgreSQL.

From the repository root, if Dart files changed:

```bash
flutter analyze
flutter test
```

## Definition of done

Phase D is done only when:

- Verification can be required per barangay policy (`none`, `selected`, `all`),
  and an unverified resident is refused with `403 verification_required` only
  where the policy requires it.
- The gate exists at submission **and** beside `requirements_incomplete` in the
  transition authority, and no configuration can disable it.
- The seven verification states move only through the permitted transitions; no
  decision happens automatically; rejection never deletes or locks an account.
- Only `verifications.review` holders can list or open evidence, cross-tenant
  ids are 404, and every evidence view and decision is audited with actor and
  timestamp.
- Evidence lives in private storage, is validated by bytes, and no plaintext ID
  number exists anywhere in the database, logs, or notifications.
- A policy change rewrites no existing request and blocks no existing submission.
- Two pilot barangays run `all` and `none` with no code changes.
- Backend and Flutter suites pass, `flutter analyze` shows no new issues, the
  Phase B and C PostgreSQL checks still pass, and the migration round-trips on
  both dialects.
- The plan doc gains a **§23 "Phase D implementation record"** mirroring §20–§22
  (what exists, deviations, verification performed, known gaps), and updated
  §8/§9 wording where reality differs.

## Final report format

Stop after Phase D and return:

1. **Baseline findings** — which verification columns/tables existed, where the
   policy stood, where the gate had to go, and how evidence storage was
   authorized before your change.
2. **Files changed** — grouped by backend, Flutter, tests, docs, tools.
3. **Policy and state model** — the policy shape implemented, the validation
   rules, the state machine, the exact error codes and HTTP statuses.
4. **Gate proof** — which tests prove the gate cannot be bypassed or configured
   away, and that existing requests are never retroactively blocked.
5. **Privacy proof** — where evidence lives, how it is validated, what is
   audited, what is stored for an ID number, and what retention/deletion exists.
6. **Test results** — exact commands and pass/fail counts (backend, Flutter,
   analyze, PostgreSQL).
7. **Decisions and deviations** — the §17 items you had to assume, whether you
   granted `verifications.review` to `staff`, whether you took the optional §13
   items, and anything ambiguous you resolved.
8. **Open risks** — what Phase E must account for, including whether retention
   and deletion were actually exercised, and which policy decisions remain
   unconfirmed.

Do not claim a test passed unless you ran it. If blocked, stop and report the
exact file, line, command, and error.
