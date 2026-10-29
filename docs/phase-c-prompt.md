# Implementation Prompt — BarangayFlow Phase C

Paste the block below into the coding AI. It is deliberately scoped to
**Phase C — Workflow and staff configuration** so the model does not drift into
Phases D or E. Phases A and B are already implemented and verified; their
records live in §20 and §21 of the plan.

---

You are a senior full-stack engineer working on **BarangayFlow**, a barangay
document-request system built with Flutter and FastAPI.

## Mission

Implement **Phase C — Workflow and staff configuration** from
`docs/multi-barangay-and-verification-plan.md` for the **Cabadbaran City pilot**.

Read the plan first. It is the source of truth. Implement Phase C only. Do not
start Phase D or E until the user explicitly approves.

**Phases A and B are done.** Multi-tenancy, roles/permissions, tenant scoping,
the public directory, barangay-aware registration, and the Cabadbaran seed
landed in Phase A (migration `c3f1a7b90d24`). Versioned document types with a
validated JSON schema, draft → preview → publish, server-side form and
attachment validation, a frozen terms snapshot per request, and the
`requirements_incomplete` gate landed in Phase B (migration `b4e7c1a90f26`).
Current state: **89 backend tests, 145 Flutter tests, both green**; the
PostgreSQL round-trip check `tools/check_phase_b_postgres.py` passes 40 checks.
Read §20.4 and §21.4 "Known gaps" before coding — Phase C is expected to close
two of them.

This is an implementation task, not a planning task. Make the code changes,
update the seed, add tests, run them, and report the results.

## Repository and stack — verify, do not assume

- Flutter app in `lib/` with resident mobile and staff web flows in one codebase.
- Backend in `backend/`: **FastAPI + SQLAlchemy + Alembic**.
- PostgreSQL is authoritative. SQLite is a local-dev fallback when
  `DATABASE_URL` is unset. Code must work on **both** dialects.
- The planning docs may say "Flask." The actual backend is FastAPI. **Do not
  rewrite to Flask.**
- Existing JSON envelope: `{"success": bool, "message": str, "data": ...}`.
  Field-level validation errors add `"errors": {field: message}`; machine
  refusals add `"code": "..."`.
- Auth is JWT, but role/barangay/permissions are always **re-derived from the
  database user row** via `backend/services/tenancy.py` (`require_permission`,
  `tenant_of`, `tenant_query`, `assert_user_barangay`). Never trust JWT claims
  or client-supplied ids. Cross-tenant access returns **404, never 403**.
- Migration head is `b4e7c1a90f26`. Never edit or delete existing migrations.
- The working tree may contain unrelated user changes. Inspect `git status` and
  diffs first. Do not revert or overwrite files you did not intend to change.
- Do not commit or push unless explicitly asked.

## Read before coding

- `docs/multi-barangay-and-verification-plan.md` — especially §5.1 (`barangays`),
  §7 (shared workflow, configuration rules, transition authorization), §9 (API),
  §10 (staff UI), §11.3 (audit), §13 Phase C, §15 "Workflow", and the §20/§21
  implementation records.
- `backend/models/__init__.py` — `STATUSES`, `VALID_TRANSITIONS`,
  `Barangay.workflow_config`, `RequestStatusHistory`, `AuditLog`, `Notification`.
- `backend/services/requests.py` — `transition`, `cancel_request`,
  `REMARKS_REQUIRED`, `RESIDENT_ATTACHABLE`, `NOTIFICATION_COPY`, `request_json`.
- `backend/routes/requests.py` (`PATCH /{id}/status`, `POST /{id}/cancel`,
  `POST /{id}/resubmit`, `_error_response`) and `backend/routes/admin.py`
  (`GET /settings`, audit listing, `require_permission` usage).
- `backend/services/catalog.py` and `backend/services/tenancy.py` for house
  style: pure functions, error tuples, no ORM leakage into routes.
- `backend/seed.py` — how per-barangay data is seeded idempotently.
- `lib/widgets/status_timeline.dart` (`statusPipeline`, `stageIcons`,
  `buildTimelineNodes`), `lib/screens/staff/staff_pages.dart`
  (`StaffReviewPage`, its status actions, `_queueFilters`),
  `lib/screens/staff/staff_manage.dart` (`StaffSettings`, `AuditPage`),
  `lib/screens/resident/resident_lists.dart`, `lib/api/auth_session.dart`
  (`can(permission)`), `lib/api/api_client.dart` (`ApiException.errors`/`code`).

## Phase C scope — implement only this

### 1. Baseline inspection

Before changing anything, run the suites and report:

- the current status set and transition map, and every place a transition is
  enforced (there may be more than one; `cancel` and `resubmit` bypass the
  `PATCH /status` route today);
- where `workflow_config` is defined and where it is read (expected answer:
  defined in Phase A, validated nowhere, read nowhere);
- every hardcoded status string in Flutter that a barangay would want relabelled
  (nav titles, chips, filter lists, timeline, snackbars, notifications copy);
- whether Phase C needs a schema migration at all. `barangays.workflow_config`
  already exists as JSON. **Prefer zero migrations.** If you conclude one is
  needed (e.g. a `workflow_config_updated_at` or a config-history row), justify
  it in the report and add it on top of `b4e7c1a90f26`.

Then implement the rest.

### 2. `backend/services/workflow.py` (new) — one authority for the lifecycle

Canonical statuses stay fixed and stable as **keys**:

```
Submitted, Under Review, Needs Correction, Processing,
Ready for Pickup, Completed, Rejected, Cancelled
```

Terminal: `Completed`, `Rejected`, `Cancelled`. Everything else is active.

The module must provide:

- `DEFAULT_CONFIG` — the effective config when a barangay has none:
  identity labels, `cancellation_enabled: true`, `disabled_transitions: []`,
  `required_remarks: {"Needs Correction": true, "Rejected": true}`.
- `load_config(barangay)` — merge stored JSON over the defaults. It must never
  raise on the read path: a malformed or hand-edited blob degrades to defaults
  plus a recorded warning, because a bad config must not brick a barangay's
  queue.
- `validate_config(raw, db, barangay_id)` → `(config, errors)` where `errors` is
  the field-level map the JSON envelope uses (`status_labels.Under Review`,
  `disabled_transitions`, …). Return 422 from the route and **save nothing**.
- `effective_transitions(config)` — the canonical map from
  `models.VALID_TRANSITIONS` minus `disabled_transitions`, minus `Cancelled`
  targets when cancellation is off.
- `label_for(config, status)` and `label_fallback(status)`.
- `stranding_errors(db, barangay_id, config)` — the safety gate.
- `settings_json(config)` — the payload the admin route returns.

Validation rules (all 422, all with a field-level message):

- Unknown top-level keys rejected (same "schema is data, never code" stance as
  Phase B). No expressions, no templates, no scripts — labels are plain text.
- `status_labels` keys must be canonical statuses; values trimmed, 1–40 chars,
  and **unique** (two statuses sharing a label makes the timeline unusable).
- `disabled_transitions` must be `[from, to]` pairs of canonical statuses that
  exist in the canonical map. An unknown pair is an error, not a no-op.
- `cancellation_enabled` must be a bool.
- `required_remarks` may only **raise** the floor. `Needs Correction` and
  `Rejected` are always required; attempting to set them false is 422. A
  barangay can require remarks on `Processing` too; it cannot make a rejection
  silent.
- Terminal statuses have no outgoing transitions; configuring one is an error.

Stranding rules (the exit criterion — test these directly):

1. Any status that **currently holds at least one active request** must keep at
   least one enabled outgoing transition.
2. From every status reachable from `Submitted` under the *effective* map,
   there must exist a path through enabled transitions to `Completed`,
   `Rejected`, or `Cancelled`. Reachability, not just immediate successors: a
   config that disables `Submitted → Under Review` while nothing is `Submitted`
   would still strand the next submission and must be refused.
3. With cancellation off, `Submitted` and `Needs Correction` must still reach a
   terminal status through review — check it rather than assuming.
4. Config changes **never rewrite existing requests**: no status change, no
   history row, no notification. Assert this in a test.
5. The refusal message must say which status would be stranded, so an admin can
   act on it.

Do not build a general workflow engine. A barangay that needs a genuinely new
step waits for a later `workflow_steps` design (§7.1).

### 3. Enforce it in one place

Route every status change through `services/requests.transition`, and make it
the only place that decides:

- `PATCH /api/requests/{id}/status`, `POST /{id}/resubmit`, and
  `POST /{id}/cancel` must all consult the same helpers. Today `resubmit` and
  `cancel` reach the transition/history logic by their own paths; a config that
  disables `Needs Correction → Under Review` must also refuse a resubmit.
- Reject unknown statuses and non-canonical pairs with code
  `invalid_transition` (422).
- Reject config-disabled transitions with code `invalid_transition` (422) and a
  message using the configured labels, e.g. *"Cannot move from For Review to
  Processing in this barangay."*
- Reject `→ Cancelled` when cancellation is off (422), including resident
  self-cancel.
- Keep the Phase B gate: `Submitted → Under Review` stays blocked with
  `requirements_incomplete` while a required attachment slot is empty. Keep
  `verification_required` reserved for Phase D — do not invent it now.
- Remarks: required per config (plus the always-on floor). Trim, reject
  whitespace-only.
- Every accepted transition appends `request_status_history` (previous status,
  new status, actor, timestamp, remarks) and, where one already exists, a
  resident notification. **History stays append-only** — nothing in Phase C may
  update or delete a history row.
- Permission: viewing needs `requests.review`; changing a status needs
  `requests.decide` (§20.2 decision 11). Residents keep only their own
  resubmit/cancel paths on their own requests.
### 4. Admin configuration API

| Method | Path | Permission | Notes |
|---|---|---|---|
| `GET` | `/api/admin/barangay` | `settings.edit` | Own tenant only: name, slug, prefix, meeting flags, `workflow` (effective config), `warnings` |
| `PATCH` | `/api/admin/barangay` | `settings.edit` | Accepts `workflow_config` only in Phase C |

- The tenant is always `tenant_of(user)` — never an id from the body or URL.
  `super_admin` gets 403 (role mismatch, no barangay), cross-tenant probes get
  404.
- Validation happens before any write; on 422 nothing is persisted and the
  response carries `errors`.
- On success write **one** audit row `workflow.published` with the actor, and a
  compact before/after diff in `details` (labels changed, transitions disabled,
  flags flipped — not the whole blob twice). Audit rows are append-only.
- Do **not** touch `verification_policy` in this phase; return it unread or
  omitted, and say so in the report.
- Reject fields this phase does not support instead of silently ignoring them.

### 5. Status labels reach the clients

Keep keys stable on the wire; add a label and the allowed next steps so the
Flutter app does not re-implement the map:

- `request_json` gains `status_label` and `allowed_transitions` (list of
  `{status, label, requires_remarks}` computed from the request's own barangay
  config). Lists get `status_label` too, so chips and filters are consistent.
- Notifications use the configured label for the status they announce.
- No new public endpoint: labels are resident-facing data that arrives with the
  request payloads. If you decide a public label map is genuinely needed
  (e.g. signup copy), justify it in the report.

### 6. Seed: two barangays, two valid configurations

Give the two pilot tenants of Phase B **materially different but valid**
`workflow_config` values, seeded idempotently (never overwrite an existing
config, same discipline as `_seed_document_types`). For example:

- Poblacion 9 — `Under Review` → "For Review", `Ready for Pickup` →
  "Ready for Claim", cancellation enabled.
- La Union — canonical labels, cancellation **disabled**, remarks additionally
  required on `Processing` (or another valid variation you can defend).

Guard the seed: assert both configs pass `validate_config` and
`stranding_errors` at seed time, so a bad seed fails loudly instead of shipping.

### 7. Flutter

1. **`lib/api/workflow.dart` (new)** — parse the config once:
   `WorkflowConfig.fromJson`, `label(status)`, `canTransition(from, to)`,
   `requiresRemarks(status)`, `cancellationEnabled`. No status strings invented
   in widgets.
2. **Timeline** — `status_timeline.dart` renders configured labels while the
   canonical keys drive state, icons, and ordering. A relabelled status must not
   break the pipeline, the `stageIcons` lookup, or the done/current/todo states.
3. **One label helper** — replace hardcoded display strings in
   `resident_lists.dart`, the resident detail, the staff queue chips, the
   existing `_queueFilters`, and staff snackbars with a single helper that
   prefers `status_label` from the payload and falls back to the canonical name.
   Filter *values* sent to the API stay canonical keys.
4. **Review actions from the server** — the staff review page builds its action
   buttons from `allowed_transitions`, not a hardcoded list: configured labels,
   required-remarks dialog when the server says so, and no button for a
   transition the barangay disabled. Disabled/absent actions must match the
   server exactly; the client never decides.
5. **Workflow settings UI** — extend `StaffSettings` (permission
   `settings.edit`) with a Workflow section: a label input per canonical status,
   a cancellation switch, a transition grid with checkboxes, remarks toggles
   (locked on for `Needs Correction`/`Rejected`, shown as locked with a hint),
   server warnings rendered *before* saving, field errors mapped onto the
   offending rows via `ApiException.errors`, and a reload after save. A staff
   member without `settings.edit` sees a read-only view or nothing.
6. **Audit page** — `workflow.published` rows are readable with the existing
   audience; make sure the new action renders sensibly rather than raw JSON.

### 8. Tests

Backend (`backend/tests/`):

- A full allowed/refused transition matrix for a default barangay (every
  canonical pair), asserting 200 vs 422 `invalid_transition`.
- The same matrix after a config disables transitions — refusals now include the
  configured-label message.
- `cancellation_enabled: false` blocks resident **and** staff cancellation while
  leaving the rest of the pipeline intact.
- Remarks floor cannot be lowered (422) and can be raised (e.g. `Processing`).
- Config validation: unknown key, non-canonical status in labels, non-canonical
  transition pair, duplicate label, label too long, empty label, terminal status
  with an outgoing transition — each 422 with a field-level error and no write.
- Stranding: (a) disable a transition out of a status an active request
  occupies → 422; (b) disable `Submitted → Under Review` with no active request
  → still 422, because the next submission would strand; (c) a config that
  leaves only paths to `Completed`/`Rejected` with cancellation off → accepted;
  (d) the refusal names the stranded status.
- A config change rewrites **no** request: statuses, `terms_snapshot`,
  `form_data`, and history row count are byte-identical before and after.
- Audit: exactly one `workflow.published` row per successful PATCH, with the
  actor; no row on a refused PATCH.
- Tenancy/permissions: `GET`/`PATCH` 404 for another barangay, 403 without
  `settings.edit`, 403 for `super_admin`, 403 for a resident.
- Every transition still writes actor + timestamp; `resubmit`/`cancel` honour
  disabled transitions.
- Seed: the two pilot configs differ, both validate, and seeding twice is
  identical.
- Re-run the Phase B suites untouched — no regression in
  `requirements_incomplete`, snapshots, or the catalog.

Flutter (`test/`):

- Timeline and chips render configured labels but keep canonical ordering.
- A disabled transition produces no action button on the review page.
- Required remarks are enforced in the dialog before the request is sent.
- Server 422 `errors` land on the offending settings row.
- Read-only settings for a session without `settings.edit`.

### 9. Explicitly out of scope for Phase C

Do **not** implement:

- identity verification: states, evidence, review queue, gating, OCR, birthdate
  or consent collection (Phase D) — reserve `verification_required`, do not use
  it;
- new workflow statuses, per-document-type workflows, or a general workflow
  engine;
- platform (`super_admin`) endpoints: city dashboard, barangay onboarding,
  cross-tenant reporting;
- branding, logo, office-hours, or reference-prefix editing (the plan's
  `PATCH /api/admin/barangay` eventually covers them; Phase C ships
  `workflow_config` only and must reject the rest);
- waitlist, payments, SMS, appointments;
- a rewrite to Flask; real resident PII.

### 10. Optional, only if everything above is green

Two §21.4 gaps are adjacent to this phase. Implement them only after the
definition of done is met, and only if they stay small:

- **Revert to a previous document-type version** — publish an existing retired
  version as the new latest, reusing `publish_draft`'s retire logic.
- **Draft concurrency token** — a `draft_revision` on the draft so two admins
  cannot silently overwrite each other (409 on mismatch).

If you skip them, say so in the report under open risks.

## Non-negotiable rules

- Canonical status **keys** never change; only their display labels do. Any
  stored data, filter, or API parameter keeps the key.
- The server is the only authority on allowed transitions. Hiding a button is
  not authorization.
- Config is data, never code: no expressions, no templates, no scripts, no
  stored HTML.
- Refused configuration is never partially saved.
- Existing requests are never rewritten by a configuration change.
- `request_status_history` is append-only; audit rows are append-only.
- Preserve Phase A/B behavior unless the plan explicitly changes it: the
  `requirements_incomplete` gate, snapshot-based validation, and tenant scoping
  all stay.
- Both dialects must work: JSON columns via `sqlalchemy.JSON` (not `JSONB`), no
  `IS NOT` between columns, SQLite batch-alter where a rebuild is needed.
- Match existing code style: service functions that return error tuples, thin
  routes, `{success, message, data}` envelopes, `_error_response` for
  `errors`/`code`.
- Use fictional data only. Never log secrets, tokens, or personal data.
- If a requirement is ambiguous, choose the smallest safe implementation and
  list the decision in your report.
- Do not revert unrelated user changes.

## Commands to run

From `backend/`:

```bash
python -m pytest tests/ -q
alembic upgrade head          # only if you added a migration at all
alembic downgrade -1
alembic upgrade head
python -m seed                # twice; results must be identical
python -m compileall -q .
```

Use a scratch database for any downgrade/upgrade check. If Phase C adds a
migration, also copy `tools/check_phase_b_postgres.py` into
`tools/check_phase_c_postgres.py` and run it against a disposable PostgreSQL
cluster (binaries at `C:\Program Files\PostgreSQL\18\bin`; `initdb` a throwaway
cluster on a spare port, never touch the real server). If Phase C adds no
migration, say so and instead prove the config round-trips on PostgreSQL by
pointing `DATABASE_URL` at a scratch database and running the suite.

From the repository root, if Dart files changed:

```bash
flutter analyze
flutter test
```

## Definition of done

Phase C is done only when:

- Every status change (status PATCH, resubmit, cancel) is decided by one shared
  workflow authority, and invalid or unauthorized transitions fail with
  `invalid_transition`.
- Per-barangay labels, the cancellation flag, and required remarks work end to
  end: the API enforces them and the UI displays them.
- Unsafe configuration is refused (422, nothing saved): no status holding an
  active request loses its last exit, and no status reachable from `Submitted`
  loses its path to a terminal state.
- A configuration change leaves every existing request's status, terms, form
  data, and history untouched.
- Every decision is traceable: history rows carry actor + timestamp, and each
  successful configuration save writes one audited `workflow.published` row.
- Permissions are enforced server-side for review, decision, catalog, and
  settings; cross-tenant requests are 404.
- Two pilot barangays run visibly different workflows with no code changes.
- Backend and Flutter suites pass; `flutter analyze` shows no new issues; the
  Phase B PostgreSQL checks still pass.
- The plan doc gains a §22 "Phase C implementation record" (deviations,
  verification, known gaps), mirroring §20 and §21.

## Final report format

Stop after Phase C and return:

1. **Baseline findings** — where transitions were enforced, where
   `workflow_config` stood, whether a migration was needed and why.
2. **Files changed** — grouped by backend, Flutter, tests, docs, tools.
3. **Workflow model** — the config shape you implemented, the validation and
   stranding rules, and the exact error codes returned.
4. **Configuration proof** — which tests prove unsafe config is refused, config
   changes cannot strand or rewrite active requests, and two barangays differ
   with no code changes.
5. **Test results** — exact commands and pass/fail counts (backend, Flutter,
   analyze, PostgreSQL).
6. **Decisions and deviations** — anything ambiguous you resolved, plus whether
   you took the optional §10 items.
7. **Open risks** — what Phase D must account for (especially how
   `verification_required` will interact with the transition authority).
8. **Next step** — the exact Phase D task list, without implementing it.

Do not claim a test passed unless you ran it. If blocked, stop and report the
exact file, line, command, and error.