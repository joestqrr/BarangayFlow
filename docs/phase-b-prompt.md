# Implementation Prompt — BarangayFlow Phase B

Paste the block below into the coding AI. It is deliberately scoped to
**Phase B — Dynamic document services** so the model does not drift into
Phases C, D, or E. Phase A is already implemented and verified; its record
lives in §20 of the plan.

---

You are a senior full-stack engineer working on **BarangayFlow**, a barangay
document-request system built with Flutter and FastAPI.

## Mission

Implement **Phase B — Dynamic document services** from
`docs/multi-barangay-and-verification-plan.md` for the **Cabadbaran City pilot**.

Read the plan first. It is the source of truth. Implement Phase B only. Do not
start Phase C, D, or E until the user explicitly approves.

**Phase A is done.** Multi-tenancy, roles/permissions, tenant scoping, the
public barangay directory, barangay-aware registration, and the Cabadbaran seed
are implemented and tested (69 backend tests, 128 Flutter tests, migration
`c3f1a7b90d24` verified on PostgreSQL). Its implementation record is §20 of the
plan — read it, especially §20.4 "Known gaps", before coding.

This is an implementation task, not a planning task. Make the code changes, add
the migration, update the seed, add tests, run them, and report the results.

## Repository and stack — verify, do not assume

- Flutter app in `lib/` with resident mobile and staff web flows in one codebase.
- Backend in `backend/`: **FastAPI + SQLAlchemy + Alembic**.
- PostgreSQL is authoritative. SQLite is a local-dev fallback when
  `DATABASE_URL` is unset. Code must work on **both** dialects.
- The planning docs may say "Flask." The actual backend is FastAPI. **Do not
  rewrite to Flask.**
- Existing JSON envelope: `{"success": bool, "message": str, "data": ...}`.
  Field-level validation errors add `"errors": {field: message}`.
- Auth is JWT, but role/barangay/permissions are always re-derived from the
  database user row via `backend/services/tenancy.py` (`require_permission`,
  `tenant_of`). Never trust JWT claims or client-supplied ids.
- Migration head is `c3f1a7b90d24`. Never edit or delete existing migrations;
  add a new one on top.
- The working tree may contain unrelated user changes. Inspect `git status` and
  diffs first. Do not revert or overwrite files you did not intend to change.
- Do not commit or push unless explicitly asked.

## Read before coding

- `docs/multi-barangay-and-verification-plan.md` — especially §5.3–5.5 (models),
  §6 (dynamic services), §9 (API), §13 Phase B, §15 test plan, and §20 (Phase A
  record).
- `backend/models/__init__.py` — current `DocumentType`, `DocumentRequest`,
  `RequestAttachment`.
- `backend/routes/document_types.py`, `backend/routes/requests.py`,
  `backend/routes/admin.py`, `backend/services/requests.py`,
  `backend/services/tenancy.py`.
- `backend/seed.py` — how barangays and document types are seeded today.
- `backend/migrations/versions/c3f1a7b90d24_phase_a_multi_barangay.py` — the
  SQLite batch-rebuild patterns and PostgreSQL pitfalls already solved there.
- `tools/check_phase_a_postgres.py` — the PostgreSQL round-trip check pattern.
- `backend/tests/test_tenancy.py`, `backend/tests/test_migration.py`.
- `lib/screens/resident/` (request form + detail), `lib/screens/staff/`
  (document-type management), `lib/api/auth_session.dart` (`can(permission)`),
  `lib/theme/app_colors.dart`.

## Phase B scope — implement only this

### 1. Baseline inspection

Before changing code, inspect the current document-type/request/attachment
models, routes, and tests. Note anything that differs from the plan. Adapt
safely and record the difference in your final report.

### 2. Document type versions (data model + migration)

Create `document_type_versions` per plan §5.3:

- `id`, `document_type_id` (FK, CASCADE), `version_number`
  (unique per type), `status` (`draft` | `published` | `retired`),
- resident-facing content: `name`, `description`, `fee_note`,
  `processing_time_note`, `eligibility_note`, `pickup_note`, `instructions`,
- `schema` (JSON, non-null),
- `created_by_user_id`, `published_by_user_id`, `created_at`, `published_at`.

Move `document_types` to its target shape (`id`, `barangay_id`, `name` as the
admin-facing stable label, `is_active`, `published_version_id`, timestamps).
The `document_type_versions.document_type_id` → `document_types.published_version_id`
pair is a circular FK: use `use_alter=True` or create the FK in a second
`op.create_foreign_key` after both tables exist. Alembic must create the tables
in the right order.

Migration and backfill (same discipline as Phase A):

1. Add nullable columns and the versions table.
2. For every existing `document_types` row, create **version 1** with
   `status='published'`, copying its current content, with an empty-but-valid
   default schema, and set `published_version_id`.
3. Backfill every existing `document_requests` row:
   `document_type_version_id` → its type's version 1; `terms_snapshot` → built
   from that version; `requirements_complete` → `true` (legacy requests had no
   requirement slots); `document_type_name_snapshot` → the type's name.
4. Verify the backfill (no request without a version or snapshot, every
   snapshot belongs to the request's own barangay), then add non-null
   constraints on `document_requests.document_type_version_id` and
   `document_requests.terms_snapshot`, and drop the now-superseded content
   columns from `document_types` (batch rebuild on SQLite).
5. Add `request_attachments.requirement_key` (nullable, indexed).

### 3. Request columns

Add to `document_requests` (plan §5.4): `document_type_version_id`,
`form_data` (JSON, nullable), `terms_snapshot` (JSON, non-null after backfill),
`document_type_name_snapshot` (nullable), `requirements_complete`
(Boolean, non-null, default False).

**Do not add `verification_policy_version`** — that is Phase D.

### 4. Schema format and validation service

Implement the plan §6.1 schema format in a backend service (e.g.
`backend/services/catalog.py`):

- `version: 1`; `fields[]` with `key`, `type`, `label`, `required`,
  type-specific options; `attachments[]` with `key`, `label`, `required`,
  `max_mb`, `accept[]`.
- Supported field types: `text`, `textarea`, `number`, `date`, `select`,
  `checkbox`. Reject anything else.
- `key` must be unique and snake_case across fields **and** attachment slots.
- `select` must have a non-empty `options` list.
- `show_if` (`{"key": ..., "equals": ...}`) is optional in Phase B. If you ship
  it, treat it as a display hint and make sure a conditionally hidden required
  field does not block submission when its controlling value hides it, and
  validate the referenced key exists. If you defer it, reject schemas containing
  `show_if` with a clear validation error. Record the decision.
- No arbitrary expressions, formulas, JavaScript, or server-side code — ever.
- Validate on draft create, draft update, and publish. Malformed schemas return
  `{"success": false, "message": ..., "errors": {...}}` and can never be
  published.

### 5. Draft / publish lifecycle

- One draft at a time per document type; at most one published version.
- `PUT /api/admin/document-types/:id/draft` (permission `catalog.edit`) creates
  or replaces the draft. Replacing an unpublished draft is allowed; a published
  version is immutable — editing always means a new draft.
- `POST /api/admin/document-types/:id/publish` (permission `catalog.publish`)
  validates the draft, retires the previous published version, promotes the
  draft to `published` with `published_at`/`published_by_user_id`, and sets
  `published_version_id` — **in one transaction**. Audit it
  (e.g. `catalog.published` with version number).
- `GET /api/admin/document-types/:id/draft` and `GET
  /api/admin/document-types/:id/versions` (version history: number, status,
  name, published_at/by).
- Editing/publishing only affects **new** requests. Old requests keep their
  snapshot — this is the core Phase B invariant; test it.
- All admin catalog routes are barangay-scoped: another barangay's document
  type is **404**. Reuse the Phase A tenancy helpers; do not write new auth
  checks.

### 6. Resident submission with validation

- `GET /api/document-types` returns the caller's barangay catalog with
  **published versions only** (plan §9 fields). `GET /api/document-types/:id`
  returns the published schema + terms. Add public
  `GET /api/barangays/:id/document-types` (published catalog, minimal fields,
  no draft/config leakage).
- `POST /api/requests` accepts `form_data`, validates it against the
  **published** schema (server is authoritative; client validation is UX only):
  unknown keys rejected, required fields present, select values in `options`,
  dates normalized to ISO `YYYY-MM-DD`, numbers numeric, max lengths enforced.
  Field-level errors use the envelope's `errors` map. The document type must
  belong to the resident's barangay (Phase A rule).
- On success, write `form_data`, `document_type_version_id`, and a complete
  `terms_snapshot` per plan §5.4 (name/description the resident saw, schema
  version and exact schema, attachment slots with keys/labels/required,
  fee/processing/pickup/eligibility/instructions, version number, publication
  timestamp, submission timestamp). Do not copy profile data into the snapshot.
- `POST /api/requests/:id/attachments` accepts `requirement_key`; validate the
  slot exists in the request's **snapshot**, and extension/size against the
  snapshot's `accept`/`max_mb` — not the live schema. Return the existing
  `requirements` array shape from `GET /api/requests/:id`:
  `{key, label, required, fulfilled, attachment_id}` per slot, computed from
  snapshot + uploaded attachments, and set `requirements_complete`.
- Staff cannot move a request forward while required slots are missing:
  return `422` with code `requirements_incomplete`. (Full transition
  configuration is Phase C — hard-code only this one gate.)
- Legacy requests (backfilled `requirements_complete = true`, no slots) must
  keep working exactly as before.

### 7. Seed: two barangays with materially different requirements

Update `python -m seed` (idempotent, as today) so:

- **Poblacion 9** publishes a "Barangay Clearance" with, e.g., purpose select +
  one required attachment slot, and a "Certificate of Residency".
- **La Union** publishes a "Barangay Clearance" with **different** fields
  (different required text fields, different attachment slots) — proving two
  barangays differ with zero code changes.
- Seeded versions are `published` (version 1) so residents can submit
  immediately; include one `draft` example so the admin UI has something to
  show. All data fictional.

### 8. Flutter: resident dynamic form + checklist

- The request form renders fields from the published schema (text, textarea,
  number, date, select, checkbox), shows field-level errors from the `errors`
  map, and shows the **requirements checklist before submission** — the
  resident must know files come after the request is created (plan §6.3).
- Request detail shows submitted `form_data`, the requirement checklist with
  fulfilled/missing slots, and the snapshot terms.
- Keep the existing app structure, `AppColors`/`AppTokens` theming, offline
  outbox behavior, and widget-test patterns.

### 9. Flutter: admin draft / preview / publish

- A document-type editor for admins: edit draft, preview (render like the
  resident form), see validation errors, publish with a confirm dialog warning
  that changes apply to new requests only, and view version history.
- Gate actions with `session.can('catalog.edit')` / `can('catalog.publish')`;
  the API enforces them regardless.
- A staff user without those permissions must not see the editor.

### 10. Tests

Backend (`backend/tests/`, follow existing fixtures):

- Two barangays publish different fields/attachments; each resident sees only
  their own catalog.
- Invalid schemas cannot be published: unknown field type, duplicate keys,
  empty options, malformed attachment slot, key collisions across fields and
  attachments.
- Submission validation: missing required, unknown key, bad select value, bad
  date format, wrong type; `errors` map has field-level messages.
- Snapshot invariance: publish v2 after a resident submits under v1; the old
  request's `terms_snapshot`, visible name, and requirement slots are
  unchanged; its attachments still validate against the old snapshot; new
  requests use v2.
- Attachments: wrong `requirement_key`, disallowed extension, oversized file →
  clear errors; `requirements_complete` flips only when all required slots are
  fulfilled; staff transition blocked with `requirements_incomplete` while
  slots are missing.
- Permissions: staff without `catalog.edit`/`catalog.publish` get 403;
  cross-tenant catalog access is 404; publication is audited.
- Migration: upgrade/downgrade round-trip on a scratch SQLite DB, legacy
  backfill correctness (every pre-existing request gets version 1 + snapshot +
  `requirements_complete = true`), and re-upgrade with data. Add a Phase B
  PostgreSQL round-trip check modeled on `tools/check_phase_a_postgres.py`.
- Seed test: both barangays' published catalogs differ; seed stays idempotent.
- All Phase A tests (tenancy, permissions, registration, migration, seed) still
  pass unchanged except where the plan legitimately changes behavior — if one
  must change, explain why in the report.

Flutter:

- Widget tests: dynamic form renders each field type from a fixture schema and
  surfaces server field errors; checklist shows fulfilled/missing; admin editor
  hidden without `catalog.edit`.
- `flutter analyze` clean apart from the 8 pre-existing info lints.

### 11. Explicitly out of scope for Phase B

Do **not** implement:

- per-barangay workflow configuration, custom labels, or status changes
  (Phase C) — only the single `requirements_incomplete` gate above;
- identity verification states, uploads, review queue, gating, or OCR
  (Phase D) — do not add `verification_policy_version`;
- platform (`super_admin`) endpoints, city dashboards, barangay onboarding;
- waitlist endpoint, payments, SMS, appointments;
- registration changes (birthdate/consent collection is Phase D);
- clone-from-another-barangay (nice-to-have; defer unless trivial);
- a rewrite to Flask; real resident PII.

## Non-negotiable rules

- Preserve existing v0.1/Phase A behavior unless the plan explicitly changes it.
- Use fictional data only. Never log passwords, tokens, ID numbers, or
  sensitive personal data.
- Validate all tenant access on the server. Hiding UI is not security.
- The backend is authoritative for schema validation; the client is UX only.
- Published versions are immutable. Never mutate a published row.
- Never execute arbitrary code or expressions supplied by staff.
- Use Alembic for schema changes; do not rely on `create_all` for production.
- Do not run destructive migrations on a real database. Verify on scratch DBs.
- Both SQLite and PostgreSQL must work: no `IS NOT` between columns, no
  duplicate index creation on rebuild paths, batch-alter on SQLite. The Phase A
  migration shows the working patterns.
- Match existing code style: SQLAlchemy `Column`, route/service separation,
  `{success, message, data}` envelopes, existing error handling.
- If a requirement is ambiguous, choose the smallest safe implementation and
  list the decision in your report.
- Do not invent barangay policy. Use the plan and the seed data.
- Do not revert unrelated user changes in the working tree.

## Commands to run

From `backend/`:

```bash
python -m pytest tests/ -q
alembic upgrade head
alembic downgrade -1
alembic upgrade head
python -m seed   # twice; results must be identical
python -m compileall -q .
```

Use a scratch database for the downgrade/upgrade check. Also run the Phase B
PostgreSQL round-trip check against a disposable PostgreSQL database (see
`tools/check_phase_a_postgres.py` for the pattern; PostgreSQL 18 binaries are at
`C:\Program Files\PostgreSQL\18\bin` — `initdb` a throwaway cluster on a spare
port, never touch the real server).

From the repository root, if Dart files changed:

```bash
flutter analyze
flutter test
```

## Definition of done

Phase B is done only when:

- The migration applies cleanly to a fresh database **and** to a populated
  copy; legacy requests keep working with version-1 snapshots.
- Each barangay publishes different requirements with **no code changes**.
- Invalid schemas cannot be published; valid drafts publish atomically and are
  audited.
- Submissions are validated server-side against the published schema with
  field-level errors.
- Old requests keep their original terms after any publish.
- Required-attachment gating blocks staff progression with
  `requirements_incomplete` until slots are fulfilled.
- The admin draft/preview/publish UI and resident dynamic form work, permission-
  gated, with tests.
- Backend and Flutter suites pass; `flutter analyze` has no new issues.
- The PostgreSQL round-trip check passes.
- The plan doc gains a §21 "Phase B implementation record" (deviations,
  verification, known gaps), mirroring §20.

## Final report format

Stop after Phase B and return:

1. **Baseline findings** — what existed, what differed from the plan.
2. **Files changed** — grouped by backend, Flutter, tests, docs, tools.
3. **Migration and backfill** — revision id, what it adds, how existing rows map.
4. **Dynamic-services proof** — which tests prove two barangays differ, invalid
   schemas cannot publish, and snapshots are immutable.
5. **Test results** — exact commands and pass/fail counts (backend, Flutter,
   analyze, PostgreSQL round-trip).
6. **Decisions and deviations** — anything ambiguous you resolved (e.g. the
   `show_if` decision).
7. **Open risks** — what Phase C must account for.
8. **Next step** — the exact Phase C task list, without implementing it.

Do not claim a test passed unless you ran it. If blocked, stop and report the
exact file, line, command, and error.
