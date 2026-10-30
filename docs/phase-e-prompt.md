# Implementation Prompt — BarangayFlow Phase E

Paste the block below into the coding AI. Phase E is a **validation and
readiness phase**, not a feature phase: it proves the pilot is safe to run and
produces the paperwork an operator needs. Phases A–D are implemented and
verified; their records are §20–23 of the plan.

---

You are a senior full-stack engineer working on **BarangayFlow**, a barangay
document-request system built with Flutter and FastAPI.

## Mission

Implement **Phase E — Pilot validation and readiness** from
`docs/multi-barangay-and-verification-plan.md` for the **Cabadbaran City pilot**.

Read the plan first. It is the source of truth. This is the **final phase** of
the plan. Do not invent a Phase F, do not start city-wide expansion work, and do
not implement OCR.

**Phases A–D are done.** Multi-tenancy, dynamic document services, workflow
configuration, and identity verification are implemented and tested (per §23:
157 backend tests, 168 Flutter tests, PostgreSQL proofs for each phase).
Read **all** of §20, §21, §22, and §23 before coding — especially §23.5 (the
mock-data decision log) and §23.6 (the retention tool and decision sheet).
Those two sections define exactly what Phase E exists to close.

This is a validation task with a small amount of supporting code. The primary
deliverables are **executed test evidence and written operational documents**,
not new features.

## Repository and stack — verify, do not assume

- Flutter app in `lib/`; backend in `backend/`: **FastAPI + SQLAlchemy +
  Alembic**. PostgreSQL is authoritative; SQLite is the dev fallback. Code must
  work on both dialects.
- The planning docs may say "Flask." The backend is FastAPI. **Do not rewrite.**
- JSON envelope: `{"success": bool, "message": str, "data": ...}`.
- Migration head is `d7b4e2c91a38`. Never edit existing migrations.
- The working tree may contain unrelated user changes. Inspect `git status` and
  diffs first. Do not revert or overwrite files you did not intend to change.
- Do not commit or push unless explicitly asked.

## Read before coding

- `docs/multi-barangay-and-verification-plan.md` — §11 (privacy, retention,
  audit), §12 (rollout), §13 Phase E, §15 (test plan), §16 (risks), §17 (open
  decisions), §20–23 (implementation records).
- `docs/verification-decisions-sheet.md` — the six unanswered barangay
  decisions and the seven-step "before going live" checklist.
- `docs/demo-script.md` — the existing joint-demo walkthrough, if present.
- `tools/check_phase_a_postgres.py` … `tools/check_phase_d_postgres.py`,
  `tools/purge_verification_evidence.py`.
- `backend/tests/` — current coverage and fixtures.
- `backend/services/workflow.py`, `backend/services/verification.py`,
  `backend/services/evidence.py`, `backend/services/catalog.py`,
  `backend/services/tenancy.py`.
- `README.md`.

## Phase E scope — do only this

### 1. Baseline inspection and green-tree proof

- Inspect the four implementation records and verify each claim you rely on.
- Run the full suites and record the exact numbers: `python -m pytest tests/ -q`
  from `backend/`, `flutter test` and `flutter analyze` from the root. Do not
  proceed on assumptions; if something fails, stop and report before continuing.
- Re-run `python -m seed` twice on a scratch database and confirm idempotency.

### 2. End-to-end pilot walkthroughs (fictional data only)

Script and execute **two complete walkthroughs** with fictional data, one per
seeded configuration, and record every step with its observed result:

- **Poblacion 9** (`verification mode: all`, requirements + evidence):
  register (barangay picker, consent) → hit the verification gate → submit
  identity evidence → staff/admin review → approve → submit a document request
  with form fields and required attachments → staff moves it through the
  lifecycle to `Completed` → resident sees labels, timeline, notifications →
  resident cancels a second request (if the barangay config allows) → staff
  rejection path with mandatory remarks → resubmission.
- **La Union** (`mode: none`, **different** document requirements): the same
  resident journey with **no** verification gate and a different request form,
  proving the two barangays are materially different with zero code changes.

Cover, at minimum, the plan §15 matrix: tenant isolation, permissions
(including `verifications.review` absence), schema validation, snapshot
immutability across a publish, workflow transition rules, and privacy (no
evidence paths, ID numbers, or tokens in logs/notifications/errors; evidence
downloads audited).

Prefer automated tests for everything repeatable (extend `backend/tests/` and
`test/`); use a scripted manual run only for what genuinely needs a human, and
transcribe its results into the report. Where the existing `demo-script.md`
already covers a journey, execute and update it rather than writing a
duplicate.

### 3. PostgreSQL staging rehearsal

- Spin up a disposable PostgreSQL cluster (the pattern in
  `tools/check_phase_d_postgres.py`; PostgreSQL binaries at
  `C:\Program Files\PostgreSQL\18\bin`; spare port; throwaway data dir).
- Run every phase's round-trip check (`check_phase_a`…`check_phase_d`) against
  it, plus a fresh `upgrade head` → `seed` → full backend pytest run **against
  PostgreSQL** (set `DATABASE_URL`; skip/limit only what genuinely cannot run,
  and document what and why).
- Do a **backup/restore rehearsal**: `pg_dump` the seeded database, restore into
  a second empty database, `upgrade head` if needed, and verify seed counts,
  one request's snapshot, and one verification record survive intact. Record
  the exact commands that worked.
- Tear the clusters down afterwards.

### 4. Retention, backup, and incident procedures (written deliverables)

Create `docs/pilot-operations.md` (or extend the plan's §24 record — your
choice, but exactly one home for each fact) containing:

- **Retention schedule**: what is kept, for how long, and by whom, per data
  category in plan §11.4 — evidence, request attachments, form data, terminal
  requests, audit records, backups, deactivated accounts. Mark provisional
  values that await the barangay's decisions (§17 items 2–6).
- **Purge job operation**: how to schedule
  `tools/purge_verification_evidence.py` (Windows Task Scheduler and cron
  examples), dry-run-first procedure, what the audit row means, and how to
  verify a run worked.
- **Backup and restore**: the rehearsed commands from §3, frequency
  recommendation, where backups live, and how deletion propagates to backups
  (plan §11.4).
- **Incident runbook**: what counts as an incident (suspected evidence
  exposure, cross-tenant leak, wrong decision, data loss), first actions
  (revoke, preserve logs, notify who), and the contact/process placeholders the
  barangay must fill in (plan §11.1). Never include real PII in examples.
- **Go-live checklist**: restate the decision sheet's seven steps as an
  operations checklist with owners blank.

### 5. Surface the open decisions — do not answer them

- Read `docs/verification-decisions-sheet.md`. In the final report, list the six
  decisions (§17 items 2–6 + consent wording) with the current mock default and
  what changes operationally for each possible answer.
- **Do not invent the barangay's answers.** The system stays on mock data until
  the owner decides; do not flip any seeded policy to "real", do not collect
  real evidence, and do not set `VERIFICATION_HMAC_SECRET` anywhere persistent.
- If a decision can be made *easier to change* (e.g. documenting exactly which
  settings the captain must touch for each answer), document that; do not build
  new configuration surfaces for it.

### 6. OCR go/no-go assessment (written only)

Write an OCR assessment into the validation report: what it would automate, the
privacy implications (plan §11, §16 — scope creep into eKYC), the security
review needed, rough cost/effort, and a clear recommendation. **No OCR code,
no new dependencies, no API integrations.** The plan's position is manual-first;
the recommendation should justify keeping or changing that for this pilot.

### 7. Feedback instruments (templates, not collection)

- Create a short resident feedback script/form (5–8 questions) and a staff
  feedback script (covering the verification queue, the document-type editor,
  and the workflow settings), as fillable sections in the validation report or
  a companion doc. Use plain English/Filipino phrasing.
- You cannot run real sessions — mark them as templates for the barangay
  orientation. Do not fabricate feedback results.

### 8. Bugs found during validation

Fixing genuine defects found by the new tests is in scope. Keep fixes minimal,
matching existing style, each with a regression test. Anything that looks like
a design change (workflow semantics, policy behavior, schema) is **not** a
Phase E fix — record it as a finding with a recommended Phase-F-era decision
and stop.

### 9. Final validation report

Produce `docs/pilot-validation-report.md`:

1. What was executed (walkthroughs, automated matrix, PostgreSQL rehearsal,
   backup/restore) with **exact commands and observed results**.
2. Test evidence: suite counts before and after, plus any new tests.
3. Findings and defects (fixed vs deferred, with rationale).
4. Retention/backup/incident procedures (or pointers to them).
5. Open decisions table (§17 items 2–6 + consent) with mock defaults and
   operational impact of each answer.
6. OCR recommendation.
7. **Unresolved risks** before expansion — the plan's Phase E exit criterion.
8. A clear go/no-go statement for: (a) pilot launch on mock data, (b) enabling
   real identity verification, (c) city-wide expansion. Justify each.

Also add a short **§24 "Phase E Implementation Record"** to
`docs/multi-barangay-and-verification-plan.md`, mirroring §20–23 (what exists,
deviations, verification performed, known gaps).

### 10. Explicitly out of scope for Phase E

Do **not**:

- implement OCR, liveness, facial matching, or any external API;
- collect, upload, or store real identity documents or any real PII;
- answer the barangay's §17 decisions or publish a "real" policy version;
- build the city dashboard, platform endpoints, waitlist, payments, SMS, or
  appointment scheduling;
- start city-wide or province-wide expansion work;
- do a rewrite to Flask; do not add heavyweight dependencies.

## Non-negotiable rules

- Use fictional data only. Never log passwords, tokens, ID numbers, or
  sensitive personal data — including in the report's examples.
- Validate all tenant access on the server. Hiding UI is not security.
- Do not run destructive commands against any real database. All PostgreSQL
  work happens on disposable clusters you create and then remove.
- Do not claim a walkthrough or test succeeded unless you ran it and can quote
  the observed result.
- Match existing code style; keep fixes minimal; every fix gets a regression
  test.
- If a requirement is ambiguous, choose the smallest safe interpretation and
  list it in the report.
- Do not revert unrelated user changes in the working tree.
- Do not commit or push unless explicitly asked.

## Commands to run

From `backend/`:

```bash
python -m pytest tests/ -q
alembic upgrade head        # scratch DB only for downgrade/upgrade checks
alembic downgrade -1
alembic upgrade head
python -m seed              # twice; identical output required
python -m compileall -q .
python tools/purge_verification_evidence.py   # dry run against a scratch DB
```

From the repository root:

```bash
flutter analyze
flutter test
```

Plus the four `tools/check_phase_*_postgres.py` scripts and the §3 rehearsal
against disposable PostgreSQL clusters.

## Definition of done

Phase E is done only when:

- Both pilot walkthroughs executed end to end with fictional data, on both
  barangay configurations, and results are recorded.
- The §15 matrix is covered by automated tests; suites pass with counts stated
  before/after.
- All four PostgreSQL phase checks pass on the rehearsal cluster, and the
  backend pytest run against PostgreSQL is recorded (including anything
  skipped and why).
- Backup/restore was rehearsed successfully with recorded commands.
- `docs/pilot-operations.md` (retention, purge scheduling, backup, incidents,
  go-live checklist) exists and is internally consistent with the decision
  sheet.
- The OCR recommendation and the open-decisions table are written; no decision
  was invented and no real data was enabled.
- Feedback templates exist; no fabricated feedback.
- `docs/pilot-validation-report.md` and plan §24 exist, with unresolved risks
  and a go/no-go for mock-data pilot, real verification, and expansion.
- The working tree contains no real PII and no persistent secrets.

## Final report format

Stop after Phase E and return:

1. **Baseline findings** — suite counts before, records' claims verified.
2. **What was executed** — walkthroughs, test matrix, PostgreSQL rehearsal,
   backup/restore, with commands and results.
3. **Files changed/created** — grouped by tests, tools, docs, code fixes.
4. **Defects** — fixed (with regression tests) vs deferred (with rationale).
5. **Open decisions** — the table for §17 items 2–6 + consent wording.
6. **OCR recommendation** — one paragraph, with the go/no-go reasoning.
7. **Unresolved risks** — ranked, with what closes each one.
8. **Go/no-go** — for mock-data pilot, real verification, and expansion.
9. **After Phase E** — what only a human can do next (decisions, scheduling,
   orientation sessions), as a short checklist.

Do not claim a test or walkthrough passed unless you ran it. If blocked, stop
and report the exact file, line, command, and error.
