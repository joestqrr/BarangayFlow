# Implementation Prompt — BarangayFlow Phase A

Paste the block below into the coding AI. It is deliberately scoped to **Phase A**
so the model does not try to build all five phases in one pass. To continue later,
replace the phase line and the scope block with the next phase from
`docs/multi-barangay-and-verification-plan.md`.

---

You are a senior full-stack engineer working on **BarangayFlow**, a barangay
document-request system built with Flutter and FastAPI.

## Mission

Implement **Phase A — Multi-barangay foundation** from
`docs/multi-barangay-and-verification-plan.md` for the **Cabadbaran City pilot**.

Read the plan first. It is the source of truth. Implement Phase A only. Do not
start Phase B, C, D, or E until the user explicitly approves.

This is an implementation task, not a planning task. Make the code changes, add
the migration, update the seed, add tests, run them, and report the results.

## Repository and stack — verify, do not assume

- Flutter app in `lib/` with resident mobile and staff web flows in one codebase.
- Backend in `backend/`: **FastAPI + SQLAlchemy + Alembic**.
- PostgreSQL is authoritative. SQLite is a local-dev fallback when
  `DATABASE_URL` is unset.
- The planning docs may say "Flask." The actual backend is FastAPI. **Do not
  rewrite to Flask.**
- Existing JSON envelope: `{"success": bool, "message": str, "data": ...}`.
- Existing auth: JWT with `sub` and `role`; see `backend/services/auth.py`.
- The working tree may contain unrelated user changes. Inspect `git status` and
  diffs first. Do not revert or overwrite files you did not intend to change.
- Do not commit or push unless explicitly asked.

## Read before coding

- `docs/multi-barangay-and-verification-plan.md` — especially sections 2, 4, 5,
  9, 12, 13, and 15.
- `docs/requirements.md`
- `README.md`
- `backend/models/__init__.py`
- `backend/routes/*.py`
- `backend/services/*.py`
- `backend/seed.py`
- `backend/migrations/`
- `backend/tests/`
- `lib/screens/resident/auth_screens.dart`
- `lib/api/auth_session.dart`
- `lib/screens/staff/staff_app.dart` (only to ensure `super_admin` does not crash
  the staff UI)

## Phase A scope — implement only this

### 1. Baseline inspection

Before changing code, inspect the current schema, migrations, auth, route
patterns, and tests. Note anything that differs from the plan. Adapt safely and
record the difference in your final report.

### 2. Barangay table

Create a `barangays` table with at least:

- `id`
- `name`
- `slug` (unique)
- `psgc_code` (unique, nullable)
- `city_municipality`
- `province`
- `region`
- `address` (nullable)
- `public_contact` (nullable)
- `logo_url` (nullable)
- `office_hours` (nullable)
- `is_active` (default true)
- `accepting_registrations` (default false)
- `reference_prefix` (default `"BF"`)
- `verification_policy` (JSON, nullable)
- `workflow_config` (JSON, nullable)
- `created_at`, `updated_at`

Use the existing SQLAlchemy `Column` style, not a different ORM style.

### 3. Seed Cabadbaran City

Seed **Cabadbaran City, Agusan del Norte, Caraga (Region XIII)**, city PSGC
`160203000`, and all **31 barangays** below.

Only these five are open for registration in the pilot:

- Poblacion 9
- Poblacion 4
- La Union
- Sanghan
- Bay-ang

All other barangays: `is_active = true`, `accepting_registrations = false`.
Use the exact PSGC codes below. Use fictional demo users only.

```
160203002  Antonio Luna
160203005  Bay-ang
160203006  Bayabas
160203007  Caasinan
160203009  Cabinet
160203010  Calamba
160203011  Calibunan
160203012  Comagascas
160203013  Concepcion
160203014  Del Pilar
160203016  Katugasan
160203017  Kauswagan
160203018  La Union
160203019  Mabini
160203021  Poblacion 1
160203025  Poblacion 2
160203026  Poblacion 3
160203027  Poblacion 4
160203028  Poblacion 5
160203029  Poblacion 6
160203030  Poblacion 7
160203031  Poblacion 8
160203032  Poblacion 9
160203022  Poblacion 10
160203023  Poblacion 11
160203024  Poblacion 12
160203033  Puting Bato
160203037  Sanghan
160203038  Soriano
160203040  Tolosa
160203041  Mahaba
```

Seed at least:

- one verified resident in Poblacion 9;
- one staff account in Poblacion 9;
- one barangay admin in Poblacion 9;
- one resident and one staff in La Union (to prove tenant isolation);
- one platform `super_admin` with no barangay.

### 4. Tenant columns and backfill

Add nullable `barangay_id` to tenant-owned rows:

- `users`
- `document_types`
- `document_requests`
- `notifications`
- `audit_logs`

Then:

- Backfill existing rows to the first pilot barangay (Poblacion 9) or a clearly
  named default.
- Verify the mapping before adding non-null constraints.
- Add foreign keys and indexes.
- `document_types` must change from a global unique `name` to a unique
  `(barangay_id, name)`.
- `users.barangay_id` stays **nullable only for `super_admin`**.
- Add service-level validation and tests that every non-`super_admin` user has a
  barangay.
- Do not delete or rewrite existing migrations; add a new one.

### 5. Roles and permissions

- Keep `resident`, `staff`, `admin`.
- Add `super_admin`.
- Existing seeded `admin@example.com` may become `super_admin`, but also add a
  separate barangay admin demo account.
- Add `users.permissions` JSON (or a small role-permission table if cleaner).
- Permission keys:
  - `requests.review`
  - `requests.decide`
  - `catalog.edit`
  - `catalog.publish`
  - `verifications.review`
  - `staff.manage`
  - `settings.edit`
  - `audit.view`
- Defaults:
  - staff: `requests.review`, `requests.decide`
  - admin: all barangay permissions
  - super_admin: platform endpoints only
- Add `require_permission`.
- Do not assume every staff member can verify IDs, publish configuration, or
  manage staff.

### 6. Tenant resolution and isolation

- Derive the caller's role and barangay from the **database user row** after
  authentication. Do not trust a client-supplied `barangay_id` or a stale JWT
  claim.
- Add a tenant query helper so filters are not forgotten.
- Scope every existing route by tenant:
  - document types
  - requests and attachments
  - staff resident lookup
  - reports
  - notifications
  - audit logs
  - admin staff provisioning
- Validate parent-child relationships: an attachment or status-history row must
  belong to a request the actor can access.
- Cross-tenant reads return **404**, not 403.
- `super_admin` may use explicit platform endpoints only. It must not bypass
  ordinary barangay-scoped routes.
- In `create_request`, verify the selected document type belongs to the
  resident's barangay.
- Preserve existing response shapes where possible.

### 7. Public barangay directory and registration

- Add a public `GET /api/barangays` endpoint (no auth) returning only:
  `id`, `name`, `slug`, `city_municipality`, `province`, `psgc_code`,
  `accepting_registrations`.
- Do not expose `verification_policy`, `workflow_config`, staff information, or
  private configuration.
- Update `POST /api/auth/register` to require `barangay_id`.
- Reject missing, inactive, or non-accepting barangays with a clear 422/409.
- Store `barangay_id` on the new user.
- Update `GET /api/auth/me` and login responses to include the barangay id/name
  if the Flutter app needs it.
- Update the Flutter signup screen to load the public barangay list and send
  `barangay_id`.
- Keep the signup UI minimal. Do not add ID verification yet.

### 8. `super_admin` UI guard

`super_admin` has no barangay. Ensure the staff web app does not crash or show an
empty barangay dashboard for this role.

- Acceptable Phase A behavior: a minimal "Platform administration is not yet
  available" screen, or a safe redirect/guard.
- Do not build the full platform onboarding UI in Phase A.

### 9. Tests and migration verification

Add or update tests for:

- A resident/staff/admin in Barangay A cannot list, view, edit, download, or
  mutate Barangay B records.
- Changing a request/attachment ID or `barangay_id` in the request does not
  bypass authorization.
- A non-`super_admin` user cannot be created without a barangay.
- `super_admin` cannot use ordinary barangay-scoped routes as a shortcut.
- Registration rejects inactive and non-accepting barangays.
- The selected document type must belong to the resident's barangay.
- Cross-tenant staff queue, resident lookup, reports, notifications, and audit
  queries return only the caller's barangay.
- The Cabadbaran seed creates 31 barangays and only 5 accepting.
- Migration up/down works on a scratch database.
- Existing Phase 4–9 tests still pass.

### 10. Explicitly out of scope for Phase A

Do **not** implement:

- dynamic form schemas;
- document-type draft/published versions;
- request terms snapshots;
- attachment requirement keys;
- workflow configuration UI;
- identity verification states, uploads, review queue, or OCR;
- city/province dashboards;
- payments, SMS, appointments;
- a rewrite to Flask;
- real resident PII.

Those are Phases B–E. Keep Phase A shippable and reviewable.

## Non-negotiable rules

- Preserve existing v0.1 behavior unless the plan explicitly changes it.
- Use fictional data only.
- Never log passwords, tokens, ID numbers, or sensitive personal data.
- Validate all tenant access on the server. Hiding UI is not security.
- Use Alembic for schema changes; do not rely on `init_db` for production.
- Do not run destructive migrations on a real database.
- Do not add paid services or external OCR providers.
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
python -m seed
python -m compileall .
```

Use a scratch database or a copy for the downgrade/upgrade check. If the test
suite uses a different command, inspect `README.md` and `backend/tests/` and use
the project's actual command.

From the repository root, if Dart files changed:

```bash
flutter analyze
flutter test
```

## Definition of done

Phase A is done only when:

- The new migration applies cleanly to a fresh database and to a populated copy.
- Existing records are backfilled to a valid barangay.
- Cabadbaran City and all 31 barangays are seeded; only the 5 pilot barangays
  accept registrations.
- Every tenant-owned route is scoped; cross-tenant tests pass.
- Non-super users cannot exist without a barangay.
- Registration works end-to-end with a selected barangay from Flutter.
- The existing test suite passes.
- `flutter analyze` passes if Dart was changed.
- The plan doc is updated if the implementation differs from it.

## Final report format

Stop after Phase A and return:

1. **Baseline findings** — what existed, what differed from the plan.
2. **Files changed** — grouped by backend, Flutter, tests, docs.
3. **Migration and backfill** — revision id, what it adds, how existing rows map.
4. **Tenant isolation proof** — which tests prove A cannot access B.
5. **Test results** — exact commands and pass/fail counts.
6. **Decisions and deviations** — anything ambiguous you resolved.
7. **Open risks** — what Phase B must account for.
8. **Next step** — the exact Phase B task list, without implementing it.

Do not claim a test passed unless you ran it. If blocked, stop and report the
exact file, line, command, and error.
