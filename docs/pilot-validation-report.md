# BarangayFlow — Phase E pilot validation report

**Scope:** Cabadbaran City pilot, two materially different barangay
configurations, fictional data only.
**Plan:** `docs/multi-barangay-and-verification-plan.md`, Phase E (§13) and the
test plan (§15).
**Status:** Phase E executed and green. No real identity document was
collected, no real PII was stored, and no seeded policy was flipped to "real".

Operating procedures live in `docs/pilot-operations.md`. The observed walkthrough
transcript is `docs/pilot-walkthrough-transcript.txt`. Feedback instruments are
in `docs/pilot-feedback-templates.md`.

**Environment used for every number below**

| Component | Version |
|---|---|
| OS / shell | Windows, Git Bash |
| Python | 3.14.7 |
| FastAPI / SQLAlchemy / Alembic | 0.143.3 / 2.0.36 / 1.20.0 |
| Flutter / Dart | 3.47.7 / 3.13.5 |
| PostgreSQL (disposable cluster) | 18.6, port 55437, `/tmp/bf_pe_pg` |

---

## 1. What was executed

### 1.1 Baseline (before any change)

| Command (directory) | Observed result |
|---|---|
| `python -m pytest tests/ -q` (`backend/`) | **163 passed**, 268 warnings, 225.21 s |
| `flutter test` (root) | **168 passed**, 00:33 |
| `flutter analyze` (root) | **10 info-level lints**, 0 errors, 0 warnings |
| `python -m compileall -q .` (`backend/`) | exit 0 |
| `python -m alembic heads` (`backend/`) | `d7b4e2c91a38 (head)` |
| `alembic upgrade head` → `downgrade -1` → `upgrade head` (scratch SQLite) | all three steps clean |
| `python -m seed` twice (scratch SQLite) | identical both runs: `{roles 4, barangays 31, accepting_barangays 5, users 6, workflow_configs 2, verification_policies 2, document_types 15, document_type_versions 16}` |

The records in §20–23 were checked against the working tree and the executed
suite, not taken on trust. Two discrepancies, both explained:

1. **157 vs 163 backend tests.** §23.3 recorded 157. The working tree has 163.
   The difference is `backend/tests/test_evidence_retention.py`, added with the
   retention tool in §23.6: **6 tests**, all passing. No test was removed.
2. **10 Flutter lints.** §22.5's corrected count is 10 and `flutter analyze`
   still reports exactly 10, all info-level, none in files this phase touched.

Everything else matched: head `d7b4e2c91a38`, 168 Flutter tests, the four
PostgreSQL check scripts' counts (33 / 40 / 21 / 29), the seeded counts, and the
two pilot policies (`all` + proof of residency in Poblacion 9; `none` in La
Union).

### 1.2 Two complete pilot walkthroughs (fictional data)

Command (repository root):

```bash
python tools/pilot_walkthrough.py
```

Observed: **88 checks, 0 failed**, transcript written to
`docs/pilot-walkthrough-transcript.txt`. The script builds a throwaway SQLite
database, runs the shipped `seed_all`, and drives the real FastAPI app through a
`TestClient`. It does not re-implement business rules: every answer comes from a
route.

**Poblacion 9 — `verification mode: all`, renamed statuses, cancellation on**

| Step | Observed result |
|---|---|
| Public directory | 31 barangays; Poblacion 9 open for registration; payload contains only public fields (no policy, no workflow) |
| Register with barangay picker + consent | 201; `consent_version = privacy-2026-01`; `verification_status = not_submitted` |
| Request before verification | 403 `verification_required` |
| `GET /api/verification/me` | `next_action = submit`; slots `id_front`, `proof_of_residency`; no file paths |
| Submit evidence (fictional PNG + PDF, fictional ID number) | 200; status `pending_review`; stored path `23/verifications/1/id_front-…png`; only last four digits stored (`hmac=None` with no secret configured) |
| Staff (`alex.rivera`, `request.*` but not `verifications.review`) | 403 on the queue; 403 on evidence |
| Admin queue + evidence | 1 row; detail shows filled slots; download 200 (`image/png`, 40 bytes); exactly one `verification.evidence_viewed` audit row |
| Approve | 200; resident `verified`; notification written |
| Incomplete form | 422 with field errors (`complete_address`, `birthdate`, `information_is_true`, `years_of_residency`) |
| Complete form | 201; reference `POB9-2026-000001`; `requirements_complete = false` |
| Review with empty required slot | 422 `requirements_incomplete` |
| Attach `valid_id` | 201; `requirements_complete = true` |
| Under Review | 200; label **For Review** |
| Processing | 200; label Processing |
| Ready for Pickup (with instructions) | 200; label **Ready for Claim** |
| Completed | 200 |
| Resident read-back | status `Completed`; snapshot name `Barangay Clearance`; 5 timeline rows; 6 notifications; a notification titled `Request ready for claim` |
| Cancel a second request | 200; `Cancelled` |
| Needs Correction without remarks | 422 `remarks_required` |
| Needs Correction with remarks → resubmit | 200 → `Under Review` |
| Rejected without remarks | 422 `remarks_required` |
| Rejected with remarks | 200 → `Rejected` |
| Publish a new catalog version | 200, version 2 |
| Completed request after publish | form data, terms snapshot, and document name unchanged; the old snapshot does **not** gain the new `purok` field |
| New submission after publish | 422 until `purok` is answered |

**La Union — `mode: none`, different requirements, cancellation off**

| Step | Observed result |
|---|---|
| Register | 201; `verification_status = not_required` |
| `GET /api/verification/me` | `required = false`; `slots = []` |
| Catalog | same three service names as Poblacion 9; different fields (`purpose` text, `contact_number`, `years_in_barangay`, `release_mode`) and slots (`barangay_id_photo`, `cedula_copy`) |
| Request immediately | 201, no gate; reference `LAU-2026-000004` |
| Invalid select value | 422 `release_mode` |
| Missing required field | 422 `contact_number` |
| Unknown field | 422 `not_a_field` |
| PDF in the JPG/PNG-only slot | 422 "Photo of your barangay ID accepts jpg, jpeg, png only." |
| Correct attachments | 201 + 201; `requirements_complete = true` |
| Under Review | 200; label remains canonical `Under Review` |
| Processing without remarks | 422 `remarks_required` (La Union asks; Poblacion 9 does not) |
| Processing with remarks → Ready for Pickup → Completed | 200 at each step |
| Cancel | 422 `invalid_transition`, message "Cancellation is not available in this barangay." |
| Reject with remarks | 200; `Rejected` |
| Upload identity evidence | 422 "This barangay does not collect identity evidence." |

**Plan §15 matrix, executed in the same run**

| Matrix item | Observed |
|---|---|
| Resident/staff cross-tenant request reads | La Union staff on a Poblacion 9 request → **404**; Poblacion 9 staff on a La Union request → 404 |
| Cross-tenant evidence | La Union admin on a Poblacion 9 verification → **404**; La Union queue → empty |
| Cross-tenant attachments | La Union staff listing Poblacion 9 attachments → 404 |
| Cross-tenant ordering | Poblacion 9 resident ordering a La Union document type → 404 |
| `super_admin` | 403 on `/api/admin/barangay` and on `/api/staff/verifications` |
| Permission absence | staff without `verifications.review` → 403 on queue, detail, evidence, and decision |
| Audit | `verification.decided` names `p9.admin@example.com`; `request.completed` names `alex.rivera@example.com`; each barangay's audit view contains only its own rows |
| Privacy scan (notifications + audit details + error messages + captured logs) | no full ID number, no formatted ID number, no `uploads/private`, no absolute scratch path, no JWT, no `password` field, no issued access token; the resident's own status carries no ID digits |

### 1.3 Automated matrix (repeatable half)

New file: `backend/tests/test_pilot_validation.py`, **8 tests**:

1. `test_two_pilot_configurations_differ_by_data_alone` — real seed; directory
   fields; different fields/slots; 403 vs 201 on the same endpoint; evidence
   refused in La Union; each barangay refuses the other's form.
2. `test_poblacion9_verified_lifecycle_and_mandatory_remarks` — evidence,
   permissioned review, completed lifecycle, configured labels, notification
   label, cancellation, correction/resubmission, rejection.
3. `test_la_union_lifecycle_without_verification_and_without_cancellation` —
   no gate, per-slot MIME rules, remark floor on `Processing`, cancellation off
   for residents **and** staff.
4. `test_request_snapshot_is_immutable_across_a_publish` — snapshot, form data,
   name, and version pinned after publishing v2; new submissions use v2.
5. `test_evidence_access_is_permissioned_tenant_scoped_and_audited` — staff 403,
   other tenant 404, owner 200, one audit row per view, keyed hash + last four,
   resident payload free of paths and digits.
6. `test_notifications_audit_errors_and_logs_never_carry_pii` — scans
   notifications, audit rows, a 422 body, and captured logs for the ID number,
   path, JWT, password, and a live token.
7. `test_public_catalog_serves_no_draft_and_no_configuration` — public catalog
   field set, seeded draft absent, authenticated detail required.
8. `test_phase_check_scripts_pin_their_own_revision` — regression guard for
   finding 3.1 below.

No Flutter test file was added. The client behaviours the matrix touches are
already covered by `test/verification_test.dart` (gated vs no-gate, banner,
payload free of paths) and `test/workflow_config_test.dart` (configured labels,
disabled transition, custom remarks, canonical order). Phase E changed no
Flutter code, so the suite's role here is regression, not new coverage.

### 1.4 PostgreSQL staging rehearsal

A disposable PostgreSQL 18.6 cluster was created and removed for this section.

```bash
# cluster
initdb -D /tmp/bf_pe_pg -U postgres -A trust --encoding=UTF8 --locale=C
pg_ctl -D /tmp/bf_pe_pg -o "-p 55437" -l /tmp/bf_pe_pg.log start
createdb -h 127.0.0.1 -p 55437 -U postgres bf_phase_a
# … bf_phase_b, bf_phase_c, bf_phase_d, bf_pytest, bf_backup_src
```

**Every phase check, on its own scratch database:**

| Script | Observed |
|---|---|
| `check_phase_a_postgres.py` | **33 PASS**, "ALL POSTGRES MIGRATION CHECKS PASSED" |
| `check_phase_b_postgres.py` | **40 PASS**, "ALL POSTGRES PHASE B CHECKS PASSED"; seed idempotent |
| `check_phase_c_postgres.py` | **21 checks passed, 0 failed** |
| `check_phase_d_postgres.py` | **29 checks passed, 0 failed** |

Total: **123 PostgreSQL checks, 0 failures**.

**Full backend suite against PostgreSQL** (new opt-in, see §3.3):

```bash
createdb -h 127.0.0.1 -p 55437 -U postgres bf_pytest
cd backend
DATABASE_URL=postgresql://postgres@127.0.0.1:55437/bf_pytest \
TEST_DATABASE_URL=postgresql://postgres@127.0.0.1:55437/bf_pytest \
  python -m pytest tests/ -q
```

Observed: **171 passed, 0 failed, 0 skipped, 191.73 s**. Proof that the suite
really used PostgreSQL, not the SQLite fallback:

```sql
select tup_inserted from pg_stat_database where datname='bf_pytest';
-- before: 4772
-- after a two-test re-run: 6249
```

**Migrated schema vs ORM:**

```bash
cd backend
DATABASE_URL=postgresql://postgres@127.0.0.1:55437/bf_backup_src \
  python -m alembic check
```

Observed: `No new upgrade operations detected.` — the migration-built schema and
`Base.metadata` agree on PostgreSQL. This matters because the pytest fixture
builds tables from the metadata: the shape it tests is the shape the migrations
produce.

**Seed idempotency on PostgreSQL** is asserted inside both
`check_phase_b` and `check_phase_d`: two `seed_all` calls returned identical
counts, including `verification_policies`.

### 1.5 Backup / restore rehearsal

Exact commands that worked:

```bash
# fixture data: migrate, seed, one request, one verification record
cd backend
DATABASE_URL=postgresql://postgres@127.0.0.1:55437/bf_backup_src \
  python -m alembic upgrade head
DATABASE_URL=postgresql://postgres@127.0.0.1:55437/bf_backup_src \
  python -m seed

# dump (custom format), restore into an empty database
pg_dump -h 127.0.0.1 -p 55437 -U postgres -Fc \
  -f /tmp/bf_pilot.dump bf_backup_src
createdb -h 127.0.0.1 -p 55437 -U postgres bf_backup_restore
pg_restore -h 127.0.0.1 -p 55437 -U postgres \
  -d bf_backup_restore /tmp/bf_pilot.dump

# forward-compatibility check, then verify
cd backend
DATABASE_URL=postgresql://postgres@127.0.0.1:55437/bf_backup_restore \
  python -m alembic upgrade head     # no-op: already d7b4e2c91a38
```

Observed after restore:

- seed counts identical: roles 4, barangays 31, accepting 5, users 6, workflow
  configs 2, verification policies 2, document types 15, versions 16;
- request `POB9-2026-000001` retained its `form_data`, its entire
  `terms_snapshot` (17 keys), and `document_type_name_snapshot`;
- verification record 1 retained status `verified`, ID type `PhilID`, the
  private path, the 64-character keyed hash, last four `4321`, and its owning
  account;
- `alembic_version = d7b4e2c91a38`; `alembic upgrade head` changed nothing.

The dump file was 63,554 bytes and is disposable; it is not committed.

### 1.6 Purge tool, against the PostgreSQL scratch database

The restored record was aged to 120 days (fictional).

| Command | Observed |
|---|---|
| `python tools/purge_verification_evidence.py` | `Poblacion 9: 1 submission(s), 1 file(s), 1 missing (retention 90 days)` then `dry run: 1 file(s) across 1 submission(s) would be deleted — re-run with --apply`; nothing deleted |
| `python tools/purge_verification_evidence.py --apply` | `Poblacion 9: 1 submission(s), 1 file(s), 1 missing (retention 90 days)` then `deleted 0 file(s) across 1 submission(s)`; the path was fictional, so 1 was already missing |
| `python tools/purge_verification_evidence.py` again | `dry run: 0 file(s) across 0 submission(s) would be deleted` — genuine no-op |
| SQL check | row still `verified`; `id_front_path` NULL; one audit row `verification.evidence_purged`, `actor_user_id` NULL, detail `retention 90 days: cleared 1 submission(s), 0 file(s) deleted, 1 already missing` |

Note: the phase prompt lists this command under `backend/`; in this repository
the tool lives at `tools/purge_verification_evidence.py` and is run from the
repository root. The tool changes into `backend/` itself. This is a prompt/layout
discrepancy, not a code defect.

### 1.7 Teardown

The scratch cluster was stopped with `pg_ctl -D /tmp/bf_pe_pg stop -m fast` and
its data directory and dump removed. No command in this report touched the
machine's PostgreSQL service or any non-scratch database.

---

## 2. Test evidence

| Suite | Before Phase E | After Phase E | Change |
|---|---|---|---|
| Backend `pytest` (SQLite, default) | 163 passed | **171 passed** | +8 (`tests/test_pilot_validation.py`) |
| Backend `pytest` (PostgreSQL 18.6, `TEST_DATABASE_URL`) | not runnable | **171 passed**, 0 skipped | new capability |
| Flutter `flutter test` | 168 passed | **168 passed** | none (no client change) |
| Flutter `flutter analyze` | 10 info lints | **10 info lints** | none |
| Walkthrough tool | did not exist | **88 checks, 0 failed** | new evidence |
| PostgreSQL phase checks | 123 checks (A 33, B 40, C 21, D 29) | **123 checks, 0 failed** | now all runnable together |

The six-test difference between the §23 record (157) and the baseline (163) is
the Phase D retention-tool test file. The eight new tests are listed in §1.3.
No existing test was deleted, skipped, or weakened.

Fresh-tree commands and their final results:

```bash
# backend, SQLite (no DATABASE_URL set)
cd backend && python -m pytest tests/ -q          # 171 passed in 244.24s
python -m compileall -q .                         # exit 0
python -m alembic heads                           # d7b4e2c91a38 (head)

# backend, PostgreSQL scratch cluster
DATABASE_URL=postgresql://postgres@127.0.0.1:55437/bf_pytest \
TEST_DATABASE_URL=postgresql://postgres@127.0.0.1:55437/bf_pytest \
  python -m pytest tests/ -q                      # 171 passed in 191.73s

# repository root
flutter test                                      # 168 passed
flutter analyze                                   # 10 info, 0 warnings, 0 errors
```

---

## 3. Findings and defects

No defect was found in the running product: the two walkthroughs, the matrix,
and the PostgreSQL suites passed without a code change to routes, services,
models, migrations, or the Flutter app. Two **rehearsal-tool defects** were
found and fixed, plus one test-infrastructure gap closed.

### 3.1 Fixed — Phase A and Phase B PostgreSQL checks validated the wrong phase

`tools/check_phase_a_postgres.py` called `upgrade(head)` and then asserted
"no Phase B tables". That was true when head *was* Phase A; with head at Phase D
the assertion fails. `check_phase_b_postgres.py` had the same shape: it asserted
"no Phase D column" after migrating with `head`.

Observed on the rehearsal cluster:

```
FAIL  no Phase B tables
```

Fix: each script now pins its own revision (`PHASE_A = c3f1a7b90d24`,
`PHASE_B = b4e7c1a90f26`). The Phase B script upgrades to `head` only before its
seed step, because the seed exercises Phase D's verification columns. Both
scripts then passed (33 and 40 checks).

Regression guard: `test_phase_check_scripts_pin_their_own_revision` fails if a
script goes back to `"head"`, drops its pin, or names a revision that no longer
exists.

### 3.2 Fixed — the Phase C check tripped Phase D's identity gate

Phase C adds no migration, so `check_phase_c_postgres.py` runs at head. On the
Phase D schema, its `Submitted → Under Review` transition now passes through
`verification.gate_allows`, and the seeded Poblacion 9 resident is
`not_submitted`, so the transition was refused. The check script, not the
product, was stale.

Fix: the script marks its fixture resident `verified` before the transition,
with a comment saying the identity gate is not what it tests. This preserves the
gate rather than disabling it. The script passed (21 checks).

Regression guard: the gate itself is covered by `tests/test_verification.py`
(both call sites) and by the Phase E matrix tests; the script is re-run in every
staging rehearsal.

### 3.3 Added — the backend suite can run on PostgreSQL

`tests/conftest.py` always built a per-test SQLite database, so setting
`DATABASE_URL` silently left the suite on SQLite (recorded as a Phase C gap,
§22.4). Phase E adds an explicit opt-in:

- `TEST_DATABASE_URL` (not `DATABASE_URL`) selects PostgreSQL. A test run must
  never be able to wipe a development database because someone exported
  `DATABASE_URL`.
- One throwaway schema (`bf_pytest`) is created before the first test, tables
  come from `Base.metadata`, each test starts with `TRUNCATE … RESTART IDENTITY
  CASCADE`, and the schema is dropped after the last test.
- With the variable unset, the fixture is byte-for-byte the old SQLite path.

The default run is unchanged: 171 passed on SQLite in 244.24 s.

### 3.4 Deferred findings (not Phase E fixes)

Each of these is a design change, a new surface, or an operational act. They
are recorded, not built.

| # | Finding | Why deferred | Recommended owner / phase |
|---|---|---|---|
| 1 | The consent text and version (`privacy-2026-01`) live in a Flutter constant (`lib/screens/resident/auth_screens.dart`). A barangay-specific wording needs an app release. | Making consent server-configurable is a new configuration surface; Phase E must not build one. | Phase F decision; until then, decision 6 implies a release |
| 2 | `address_match_level` and `precheck_enabled` are stored but inert: nothing computes a match score or auto-decides. Strictness has no automated effect today. | A matcher is explicitly outside Phase E, and auto-decision is outside the pilot's manual-first stance. | Written reviewer rubric for the pilot; matcher later if justified |
| 3 | There is no in-app evidence viewer; a reviewer downloads a file to inspect it, creating a local copy outside the audit trail. | A viewer is a UI feature; the audit row exists for the download. | Phase F UI, or a no-download rule during the pilot |
| 4 | Reports print canonical status names, so a relabelled barangay sees different wording in reports than in the queue. | Cosmetic; carried from §22.4; a reporting change. | Phase F |
| 5 | PostgreSQL coverage is opt-in, and CI still runs SQLite only. A PG-specific regression could pass CI. | Adding a CI service is deployment work, not application code. | CI job with a disposable PG service |
| 6 | The purge job is not scheduled by the repository. | Scheduling is an operator act on the deployment host (runbook §2.3). | Barangay/IT operator, checklist step 4 |
| 7 | Backup/restore was rehearsed on a disposable cluster, not staging with a copy of real data. | Phase E forbids real data; staging comes after the decisions. | Before production go-live |
| 8 | The evidence-directory backup decision (include vs exclude) is unanswered. | It is decision-sheet step 6; choosing it is the barangay's call. | Barangay captain + IT |
| 9 | No platform (`super_admin`) endpoints: no cross-barangay view for city oversight. | Out of scope since Phase A; city expansion is explicitly out of Phase E. | Phase F platform work |
| 10 | No email/SMS channel; residents must open the app to see a notification. | Notifications are explicitly out of scope. | Pilot communication plan |
| 11 | The dev JWT secret is 18 bytes; every suite run emits `InsecureKeyLengthWarning`. | Deployment configuration, not code. | Set a 32+ byte secret before any pilot |
| 12 | Data-subject access/correction/appeal is a manual process with placeholders. | An in-app DSAR flow is a new feature. | Agree the manual process with the barangay |
| 13 | Deleting evidence does not rewrite existing backups; with 90-day retention and a 30-day backup window, data can survive up to 120 days. | This is a policy arithmetic decision, documented rather than silently changed. | Sign the retention + backup numbers together |
| 14 | **No per-permission editor in the app.** The admin can promote a staff account to admin (all permissions) but cannot tick `verifications.review` alone; the API supports it, the UI does not. Least privilege therefore needs an API call. | A permission editor is a new admin surface, not a Phase E fix. | Phase F UI; until then the exact `PATCH` call is in the runbook (§5.0). |

---

## 4. Retention, backup, and incident procedures

All written procedures live in **`docs/pilot-operations.md`**, which is the
single home for:

1. the per-category retention schedule (evidence, request attachments, form
   data, terminal requests, audit records, backups, deactivated accounts), with
   provisional values marked;
2. the purge job's dry-run-first operation, Windows Task Scheduler and cron
   examples, the meaning of the `verification.evidence_purged` audit row, and
   three ways to verify a run;
3. the rehearsed `pg_dump` / `pg_restore` commands from §1.5, frequency and
   location, the evidence-directory decision, and how deletion propagates to
   backups;
4. the incident runbook (suspected evidence exposure, cross-tenant leak, wrong
   decision, data loss, credential exposure) with first actions and blank
   contact placeholders;
5. the seven-step go-live checklist with blank owner columns.

It is internally consistent with `docs/verification-decisions-sheet.md`: the
same six decisions, the same seven steps, and the same "mock data until signed"
rule. The decision sheet remains unanswered; no answer was invented.

---

## 5. Open decisions the barangay must make

These are plan §17 items 2–6 plus the consent wording, restated from
`docs/verification-decisions-sheet.md`. **None was answered here.** The seeded
values are provisional demo data, and the system stays on mock data until the
sheet is signed.

| Decision | Mock default today | Possible answers | Operational impact of each answer | Where it is changed |
|---|---|---|---|---|
| **1. Who must be verified?** (`mode`, §17 item 2) | Poblacion 9 = `all`; La Union = `none`. **Provisional.** | `none`, `selected` (name the services), `all` | `all`: every resident is blocked from filing until a reviewer decides — needs a staffed queue and a named reviewer, and is the easiest to explain. `selected`: only the named services are gated — less load, more explaining at the counter, and residents may file other services first. `none`: no evidence at all; La Union's current behaviour, and the rest of the sheet can be ignored for that barangay. | Settings → Identity check; publishing bumps the policy version. Existing requests keep the version they were filed under. |
| **2. What must a resident send?** (evidence set, §17 item 3) | ID front, plus proof of residency in Poblacion 9. No ID back, no selfie. Accepted IDs: PhilID, Driver's License, Postal ID, Barangay ID. | Add ID back, selfie, proof of residency; change the accepted-ID list | Every extra item lowers completion and raises counter support. ID back matters only when the ID carries data on the reverse. A selfie is harder to fake and harder for residents without a good camera or light. Proof of residency is the strongest "lives here" signal and the most disputed. Removing an accepted ID type makes some residents unable to verify. | Settings → Identity check (flags and the accepted-ID list). Only meaningful when `mode` is not `none`. |
| **3. Who reviews it?** (§17 item 4) | `admin` only. Staff accounts hold `requests.*` but **not** `verifications.review`. | Admin only; named staff; a named desk | That person can open identity documents, and every view is written to the audit log under their name. A single reviewer with no cover stalls the queue during leave. Admin-only keeps the circle small but concentrates the work. **There is no per-permission editor in the app**: a named reviewer is granted through `PATCH /api/admin/staff/{id}` with an explicit `permissions` list, which *replaces* the role defaults — include `requests.review` and `requests.decide` or the reviewer loses request work. Promoting them to admin also works but also grants settings, catalog, and staff management. | `PATCH /api/admin/staff/{id}` with the full list (report §3.4.14); the granting admin must hold `staff.manage`. |
| **4. How strict is the address match?** (`address_match_level`, §17 item 5) | `municipality`. **The setting is stored but inert** — no matcher runs; reviewers judge manually. | `none`, `municipality`, `barangay`, `purok` | Today: no automated effect, so the answer is reviewer guidance, not enforcement. If a matcher is added later, stricter matching rejects more impostors and more honest residents with stale IDs; `purok` will reject the most. Decide the rubric now even though the software does not enforce it. | Settings → Identity check. Until a matcher exists, write the intended rule into the reviewer instructions. |
| **5. How long are the files kept?** (`retention_days`, §17 item 6) | **90 days** for Poblacion 9; empty for La Union because nothing is collected. **Provisional.** | Any whole number of days from 1 to 3650; empty means "no deletion job matches" | The purge job deletes evidence files at the cutoff and keeps the decision, reason, reviewer, dates, and last four digits. Shorter means less exposure and more resubmissions; longer means more exposure. The number must be signed together with the backup window, because deletion does not rewrite backups (90 + 30 = up to 120 days of survival). | Settings → Identity check. The next purge run reads the new number; no code change. |
| **6. What does the resident agree to?** (consent wording) | Version `privacy-2026-01`, text hard-coded in the Flutter app. | Accept as is, or replace with barangay-approved wording | Replacing it needs a **new version string** so old agreements stay attributable to the text people actually saw. Today the text and version are a client constant, so a change ships with an app release (finding 3.4.1). Accepting as is costs nothing now. | Code change in `lib/screens/resident/auth_screens.dart` + release, unless a Phase F decision makes it server-configurable. |

**What this table deliberately does not do:** it does not recommend an answer,
does not publish a "real" policy version, and does not collect evidence under
any of the provisional values. Deciding is the barangay captain's call with the
privacy point person; the software can express any of the answers as data.

---

## 6. OCR assessment

The plan defers OCR (§16). Phase E added no OCR code, dependency, model, or
service, and this assessment is a recommendation, not a decision.

**What OCR would change.** It would read an uploaded ID or proof of residency
and pre-fill fields a reviewer copies by hand today: ID type, name, number,
address, birthdate. It could flag an obvious mismatch between the typed name and
the document, or a missing expiry. It would **not** decide anything: the
reviewer still approves or rejects, because a scan cannot establish that the
person holding the ID is the resident.

**Benefits are real but narrow.** Two barangays, small volumes, and a manual
review step that already works. The measurable win is reviewer minutes per
submission and fewer transcription errors, not a shorter queue.

**Privacy and security costs are not narrow.**

- An image already stays inside the barangay's server. OCR either adds a model
  to that server (a new dependency to patch, and a new place the image is
  processed) or sends the image to an external API — a disclosure to another
  processor that needs its own legal basis, data-processing agreement, retention
  terms, and a place in the privacy notice. For a pilot that has not yet signed
  its consent wording, that is the wrong order.
- A confidence score invites over-trust. "The OCR says it matches" is not a
  verification decision, and a rejected resident is entitled to a human reason.
- A model trained on other populations can misread names, address formats, and
  older IDs, producing false mismatches that fall hardest on the residents least
  able to correct them. That is a fairness problem before it is an accuracy
  problem.
- Any extracted text becomes new personal data: where is it stored, for how
  long, who can search it, and is it in the audit log? None of that is designed
  yet.
- The security surface grows: file parsing, model supply chain, a possible
  external network call from a machine that currently only talks to its own
  database.

**Rough cost.** Two to four developer-weeks to integrate a local open-source
engine (Tesseract or PaddleOCR), build a fictional test corpus, tune per-ID-type
fields, and add the review UI; plus a privacy/security review and a DPIA update.
An external API adds per-call cost and a vendor agreement instead of local
compute. The cost is not the blocker; the unanswered decisions and the missing
operational controls are.

**Recommendation: do not add OCR for this pilot.** Keep manual-first. Revisit
after about 90 days of real pilot data, when the barangay can answer with
numbers: submissions per day, reviewer minutes per submission, the top three
rejection reasons, and how often a mismatch was actually caused by a bad scan.
If OCR is then pursued, it must run on-server or under a signed processing
agreement, pre-fill only, never auto-reject, log every extraction, and keep the
human decision mandatory.

---

## 7. Unresolved risks before expansion

Ranked by what would hurt first. "Blocking" means blocking a *real* identity
pilot, not the fictional demonstration.

| # | Risk | Why it matters | What closes it | Blocking? |
|---|---|---|---|---|
| 1 | **The six decisions are unsigned.** | The software can express any answer, but nobody has chosen one. Collecting real IDs under a provisional demo policy is exactly what Phase E forbids. | Signed `verification-decisions-sheet.md`, one copy per barangay | **Yes** |
| 2 | **The purge job is not scheduled or observed.** | Retention exists as code and a runbook, not as a running control. Evidence would accumulate indefinitely while the policy claims 90 days. | Scheduler entry + first dry run + first `--apply` + audit row (runbook §2.4) | **Yes** |
| 3 | **`VERIFICATION_HMAC_SECRET` is unset.** | With no secret, submissions store last-four digits and no keyed fingerprint. Duplicate/forgery checks and the "same ID twice" signal are unavailable. | A real 32+ byte secret in the deployment environment, then verify a stored hash is 64 hex characters | **Yes** |
| 4 | **No named reviewer holds `verifications.review`.** | Poblacion 9's `all` mode blocks every resident until someone reviews. If nobody is granted the permission, the barangay stops issuing clearances to new residents. There is no UI toggle for it (finding 3.4.14). | Decision 3 answered; grant via `PATCH /api/admin/staff/{id}` (runbook §5.0); cover named | **Yes** (operational) |
| 5 | **Backups are rehearsed only on a disposable cluster; the evidence-directory decision is open.** | A restore may return decisions without images, or lose a day of requests. Nobody has chosen which outcome is acceptable. | Staging restore with a copy of pilot data; signed include/exclude decision | **Yes** before production |
| 6 | **No in-app evidence viewer; reviewers download files.** | Every download creates a copy outside the audit trail, on a desk PC, in a Downloads folder or a chat thread. The audit log records the download, not what happens next. | A viewer, or a written no-download/no-forwarding rule with spot checks | No, but high |
| 7 | **Consent wording is a client constant.** | If the barangay wants its own wording, the pilot waits for a release; if it accepts the current text, that acceptance must be recorded, not assumed. | Decision 6 recorded; a release if the text changes | No |
| 8 | **Address matching is manual and the strictness setting is inert.** | Two reviewers can decide the same case differently, and a rejected resident has no stated rule to appeal against. | A written reviewer rubric that states the rule the setting describes | No, but high |
| 9 | **PostgreSQL coverage is opt-in; CI runs SQLite.** | A migration/ORM drift or a PG-only constraint failure can pass CI and surface in staging. `alembic check` catches drift only when someone runs it. | A CI job with a disposable PostgreSQL service and `alembic check` | No |
| 10 | **Retention and backup arithmetic can over-retain.** | 90-day evidence plus a 30-day backup window means up to 120 days of survival, which may exceed what residents were told. | Sign both numbers together; write the maximum into the privacy notice | No, but legal |
| 11 | **No DSAR/correction/appeal process in the app.** | Access and correction requests will arrive by paper or at the counter. Without an owner, they are answered late or not at all. | Named process and owner in the runbook contact table | No, but legal |
| 12 | **Operator logs are not governed.** | The app logs no PII (verified), but the host's access logs, task logs, and backups are not rotated or access-controlled by anything in this repository. | Log location, rotation, retention, and access written down | No |
| 13 | **No email/SMS; residents must open the app.** | "Ready for claim" may sit unseen, and the counter absorbs the calls. | Pilot communication plan; keep the counter script | No |
| 14 | **The dev JWT secret is 18 bytes.** | If deployed unchanged, tokens are easier to forge. The suite warns on every run. | 32+ byte secret in the environment; rotate before go-live | **Yes** if unchanged |
| 15 | **City-wide oversight has no platform view.** | The city cannot see across barangays without holding a per-barangay account, which is not how a city office works. | Phase F platform endpoints — explicitly out of scope now | Not for the pilot |

---

## 8. Recommendation

### 8.1 Mock-data pilot — **GO**

The software is ready to be demonstrated and used for orientation with
**fictional documents** in the two pilot configurations. Everything Phase E set
out to test passed: two barangays configured by data alone, tenant isolation on
every route, permission and audit boundaries, a full verified and unverified
lifecycle, snapshot immutability, evidence minimisation, and a privacy scan of
notifications, audit, errors, and logs. It also runs green on PostgreSQL, not
only on the SQLite fallback.

Conditions of this "go":

1. Fictional documents only. No real ID, no real proof of residency, no real
   resident data. Use a scratch database for sessions; `seed_all` is idempotent
   but it does not wipe, so do not reuse a database that ever held real data.
2. Do not publish a "real" policy version from the provisional seed values.
3. Schedule the purge job even for mock data, so the first real run is not the
   first run (runbook §2.3).
4. Use the feedback scripts in `docs/pilot-feedback-templates.md` and log what
   breaks; do not fix during a session.

This is a "go" for the pilot **as a rehearsal**, not authorization to collect
identity documents.

### 8.2 Real identity verification at Poblacion 9 — **NO-GO today**

The blockers are governance and operations, not application code:

| Blocker | Closes when |
|---|---|
| Decisions 1–6 unanswered | Signed sheet (§5, checklist step 1) |
| No published real policy | Settings → Identity check, version bumped (step 2) |
| No named reviewer with `verifications.review` | Decision 3 + grant via the API (step 3, runbook §5.0) |
| Purge job not scheduled/observed | Steps 4 and runbook §2.4 |
| `VERIFICATION_HMAC_SECRET` unset | Real 32+ byte secret in the environment (step 5) |
| Evidence-directory backup decision open | Signed include/exclude decision (step 6) |
| Consent wording not confirmed for this barangay | Decision 6; a release if the text changes |
| No agreed access/correction/appeal process | Named owner in the runbook contact table |

All seven checklist steps plus the DSAR owner take the verdict to "go". The
code path is already exercised; §1.2 is the proof. A consent-wording change may
need a Flutter release, and the barangay should confirm with counsel whether
NPC registration or breach-notification duties apply to it as a personal
information controller.

### 8.3 City-wide expansion — **NO-GO**

Nothing in Phase E authorizes it, and the plan does not either (§13: expansion
after a 90-day pilot and 2–3 city references). Beyond the pilot verdict, these
are unmet:

- the pilot has not run for 90 days, and there is no measured evidence
  (submissions/day, reviewer minutes, rejection reasons, queue time);
- two configurations have been proven, not thirty-one; onboarding 29 more
  barangays needs its own runbook, staffing, and per-barangay policy/data work;
- there is no platform-level view for city oversight (risk 15);
- retention/backup numbers are unsigned, so a city-wide privacy position
  cannot be stated;
- PostgreSQL coverage is opt-in; a 31-tenant rollout should not depend on a
  suite that only runs on SQLite in CI.

Expansion starts only after the pilot produces its numbers, the risks in §7 are
closed or explicitly accepted, and a city-level agreement names who operates,
backs up, and answers incidents for each barangay.

### 8.4 Who makes these calls

The barangay captain with the privacy point person owns 8.2; the city owns 8.3.
This report states what was tested and what is missing. It does not self-approve
a real-data launch.

---

## Appendix A — choices and deviations

1. **`TEST_DATABASE_URL` instead of `DATABASE_URL` for the suite.** A test run
   must not be able to truncate the database a developer is using. The new
   variable is explicit, and unset means the old SQLite path.
2. **The purge tool stays at `tools/`, run from the repository root.** The phase
   prompt's `cd backend` example is wrong for this layout; the tool chdirs
   itself. Documented instead of moving the tool.
3. **The phase check scripts now pin their own revision.** This is a change to
   rehearsal tooling, not to migrations or app code; the regression test guards
   it.
4. **Both journeys are scripted, not clicked.** The prompt asks for two complete
   walkthroughs with fictional data. A scripted walkthrough is repeatable,
   leaves a transcript, and drives the real app. `docs/demo-script.md` overlaps
   Part A but predates verification and still described a single global
   reference format; it now carries a Phase E pointer and the per-barangay
   reference, rather than being duplicated. What a script cannot judge —
   whether a label confuses a person — is exactly what the feedback scripts in
   `docs/pilot-feedback-templates.md` are for. They are **templates and have not
   been run**; no human feedback is claimed.
5. **No new Flutter test file.** No client code changed, and the client
   behaviours in scope already have tests. Adding a duplicate test would not
   protect anything new.
6. **The PostgreSQL suite builds tables from the ORM metadata.** That is what
   makes it fast and isolated. `alembic check` on a migration-built database
   proves the metadata matches the migrations, and the four phase scripts
   exercise the migrations themselves on PostgreSQL.
7. **The seeded provisional policies were left untouched.** No "real" policy
   was published, even temporarily, and no real evidence directory was created.
8. **No persistent HMAC secret was configured.** The walkthrough demonstrates
   the no-secret path (last four digits only); the PG phase checks use a
   process-local test secret. Setting a real secret remains a deployment step.
9. **Nothing was committed or pushed.** The working tree contains the changes
   listed below, for review.

## Appendix B — files created and changed

**Created**

- `tools/pilot_walkthrough.py` — two-journey harness plus the §15 matrix.
- `docs/pilot-walkthrough-transcript.txt` — the observed run (88 checks).
- `backend/tests/test_pilot_validation.py` — 8 automated tests.
- `docs/pilot-operations.md` — retention, purge, backup/restore, incidents,
  go-live checklist.
- `docs/pilot-feedback-templates.md` — resident, staff, and document-type
  feedback scripts.
- `docs/pilot-validation-report.md` — this report.

**Changed**

- `backend/tests/conftest.py` — opt-in `TEST_DATABASE_URL` for PostgreSQL.
- `tools/check_phase_a_postgres.py` — pin `c3f1a7b90d24`.
- `tools/check_phase_b_postgres.py` — pin `b4e7c1a90f26` for the phase checks,
  `head` only before the seed.
- `tools/check_phase_c_postgres.py` — fixture resident `verified` so the
  Phase D gate does not mask the Phase C transition test.
- `docs/multi-barangay-and-verification-plan.md` — §24 implementation record.
- `docs/demo-script.md` — Phase E pointer, per-barangay reference format.
- `docs/verification-decisions-sheet.md` — corrected the "granting it is one
  checkbox" sentence; the app has no per-permission editor, so the sheet now
  points at the API procedure in the runbook.

**Deliberately unchanged:** `backend/app/**`, `backend/migrations/**`,
`backend/seed.py`, `lib/**`, `test/**`, and every existing document other than
the plan's new §24, the demo-script pointer, and that factual correction.
