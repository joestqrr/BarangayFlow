# BarangayFlow pilot operations

Operating procedures for the Cabadbaran City pilot. This document is the single
home for the retention schedule, the purge job, backup/restore, incidents, and
the go-live checklist. Other documents point here instead of repeating them.

**Status:** written during Phase E. The retention numbers marked *provisional*
are the seeded demo values, not the barangay's decisions. Nothing here
authorizes real identity documents: the system stays on **mock data** until the
six decisions in `docs/verification-decisions-sheet.md` are signed and the
go-live checklist below is complete.

Nothing in this document contains real personal data. Every example is
fictional.

---

## 1. Retention schedule

Retention is set per barangay as data. The identity policy
(`barangays.verification_policy`) carries `retention_days`; request attachments,
form data, and audit rows follow the barangay's records policy. The table below
is the pilot proposal. **Provisional** values must be confirmed by the barangay
captain together with the privacy point person or counsel (plan §11.4, §17
items 5–6).

| Data category | Where it lives | What is kept | Proposed retention | Who owns the number | Provisional? |
|---|---|---|---|---|---|
| Identity evidence files | `backend/uploads/private/{barangay_id}/verifications/…` (outside the web root) | The uploaded ID front/back, selfie, proof of residency | `retention_days` from the policy; seeded at **90 days** for Poblacion 9. Clock starts at the reviewer's decision, or at submission if nobody decided | Barangay captain + privacy point person | **Yes** — decision 5 of the sheet |
| Verification record (metadata) | `identity_verifications` row | Decision, reason, reviewer, dates, id type, keyed ID hash and last four digits. Never the file | Kept with the request/records history; **not** deleted by the purge job | Barangay records officer | **Yes** |
| Request attachments | `backend/uploads/` (authenticated download only) + `request_attachments` rows | Files a resident attached to a request | Proposed **1 year after the request reaches a terminal status**; not enforced by code today | Barangay records officer | **Yes** |
| Request form data | `document_requests.form_data` and the terms snapshot | Answers, fee/processing terms as they were at submission | Proposed **3 years after the terminal status** (records/audit value) | Barangay records officer | **Yes** |
| Terminal requests | `document_requests` rows | Reference number, status history, decisions, remarks | Same as form data; never hand-deleted when audit/history depends on them (plan §11.4) | Barangay records officer | **Yes** |
| Audit records | `audit_logs` (append-only) | Actor, action, target, timestamp, context. No ID images, full ID numbers, passwords, or tokens | Proposed **5 years**; longer if the city's records policy requires it | City/barangay records officer | **Yes** |
| Backups and copies | Operator-chosen encrypted media | A point-in-time copy of the database; the evidence tree if it is backed up at all | Proposed **30 days** rolling; deletion reaches a backup only when that backup expires (§3.4) | Deployment operator | **Yes** |
| Deactivated accounts | `users` (`is_active = false`) + profile | The account row, consent version/time, verification metadata | Kept while audit/history needs the actor; a deletion request is handled as a records request, not a hand-delete | Barangay admin | **Yes** |

Rules that do not depend on the provisional numbers:

- A resident's **decision and reason survive** the deletion of their files. The
  purge job clears paths; it never deletes the row (plan §11.4).
- **Do not hand-delete** rows that audit or request history point at. Use the
  documented procedures, and record the request.
- Evidence that was never reviewed ages from **submission**, not from a decision
  that never happened.
- A policy change is **not** retroactive: requests keep their snapshots and
  policy version. Retention is evaluated against the policy in force for that
  barangay when the job runs; if the number changes, say so in the audit trail.

The decision sheet's item 5 (`retention_days`) is the one number the app
enforces by itself. If the barangay answers with a different number, an admin
publishes it in **Settings → Identity check**; the next purge run reads it. No
code change and no app release.

---

## 2. Purge job (`tools/purge_verification_evidence.py`)

This is the **only** code that deletes identity evidence. It lives at the
repository root, not under `backend/`; it changes directory to `backend/`
itself, so it can be scheduled from any working directory.

### 2.1 What it does

- Reads each barangay's identity policy and its `retention_days`.
- Finds evidence rows whose clock (`reviewed_at`, else `submitted_at`) is older
  than the cutoff **and** that still have a stored file path.
- **Dry run by default.** `--apply` deletes files and clears the path columns.
- Keeps the row: decision, reason, reviewer, dates, id type, keyed hash and last
  four digits stay readable.
- Writes **one audit row per barangay that had deletions**, action
  `verification.evidence_purged`, with `actor_user_id` NULL (a scheduled job,
  not a person). The detail says the retention used and how many submissions
  and files were cleared. A run that finds nothing writes no row.
- A row with no stored file is skipped, so a second run is a genuine no-op.

### 2.2 Before scheduling it

Run it by hand, dry, and read the output:

```bash
cd /path/to/barangay_flow
python tools/purge_verification_evidence.py
```

Expected shape of the output (fictional example):

```
Poblacion 9: 2 submission(s), 3 file(s) (retention 90 days)
dry run: 3 file(s) across 2 submission(s) would be deleted — re-run with --apply
```

If the count is zero, stop: there is nothing due, or the policy has no retention
window. Do not schedule `--apply` before a dry run has been observed by the
person accountable for the data.

Then run it for real, once, and verify (§2.4):

```bash
python tools/purge_verification_evidence.py --apply
```

Limit to one barangay while testing:

```bash
python tools/purge_verification_evidence.py --barangay 1          # dry run
python tools/purge_verification_evidence.py --barangay 1 --apply
```

### 2.3 Scheduling

Run daily. Evidence does not need minute-level precision; a daily job keeps the
window honest and the audit trail small.

**Windows Task Scheduler** (the deployment target is Windows today):

1. Create a task that runs whether or not the operator is signed in.
2. Program: `C:\Path\To\Python\python.exe`
3. Arguments: `tools\purge_verification_evidence.py --apply`
4. Start in: `C:\Path\To\barangay_flow`
5. Set the environment the API uses, especially `DATABASE_URL` and
   `VERIFICATION_UPLOAD_DIR`, in the task's environment or in a wrapper script.
   A scheduled task does **not** inherit an interactive shell's `.env`.
6. Trigger daily, for example 02:00 local time.
7. Configure the task to keep a log: append stdout/stderr to a file the
   operator can read, for example
   `python tools\purge_verification_evidence.py --apply >> logs\purge.log 2>&1`.

**cron** (if the deployment moves to Linux):

```cron
0 2 * * * cd /srv/barangay_flow && /srv/barangay_flow/.venv/bin/python tools/purge_verification_evidence.py --apply >> /var/log/barangayflow-purge.log 2>&1
```

Whichever scheduler is used, the job must be **observed running once** before
go-live (checklist step 4). A scheduled job nobody has watched is not a
retention control.

### 2.4 Verifying a run worked

Three independent checks:

1. **The tool's own output** — the dry run before, the apply line after, and a
   final dry run reporting `dry run: 0 file(s) across 0 submission(s) would be
   deleted`.
2. **The evidence tree** — the files for the affected submissions are gone:
   `ls backend/uploads/private/{barangay_id}/verifications/{id}/`.
3. **The audit row** — in the admin audit log (filter `evidence_purged`) or:

   ```sql
   SELECT action, actor_user_id, details, created_at
   FROM audit_logs
   WHERE action = 'verification.evidence_purged'
   ORDER BY id DESC;
   ```

   Expect a NULL actor, a per-barangay detail line, and a timestamp that
   matches the scheduled run. The verification row must still exist with its
   decision and a cleared path:

   ```sql
   SELECT id, status, decision_reason, id_front_path
   FROM identity_verifications
   WHERE id = <id>;
   ```

If the audit row is present but the file count was wrong, treat it as an
incident (§4): preserve the log, do not re-run `--apply` until the cause is
understood.

---

## 3. Backup and restore

### 3.1 Rehearsed commands (Phase E, PostgreSQL 18.6, disposable cluster)

These are the exact commands that worked during the Phase E rehearsal. Paths
are placeholders; the shape is what matters.

```bash
# 1. Dump the seeded database in PostgreSQL's custom format.
pg_dump -h 127.0.0.1 -p 55437 -U postgres -Fc -f /backups/bf_pilot.dump barangayflow

# 2. Restore into an empty database.
createdb -h 127.0.0.1 -p 55437 -U postgres barangayflow_restore
pg_restore -h 127.0.0.1 -p 55437 -U postgres -d barangayflow_restore /backups/bf_pilot.dump

# 3. If the dump predates the current head, bring it forward.
cd backend
DATABASE_URL=postgresql://postgres@127.0.0.1:55437/barangayflow_restore \
  python -m alembic upgrade head

# 4. Prove the migration history and the data agree.
DATABASE_URL=postgresql://postgres@127.0.0.1:55437/barangayflow_restore \
  python -m alembic check
```

The rehearsal verified, after restore:

- seed counts: roles 4, barangays 31, accepting 5, users 6, workflow configs 2,
  verification policies 2, document types 15, versions 16;
- one request: reference `POB9-2026-000001`, its `form_data`, its full
  `terms_snapshot`, and the document-type name it was filed under;
- one verification record: status, ID type, private path, keyed hash, last four
  digits, and the owning account;
- the `alembic_version` row, then `alembic upgrade head` as a no-op and
  `alembic check` reporting no new operations.

### 3.2 The evidence directory is a second backup decision

Identity evidence is **files on disk**, not rows. A database dump alone does not
restore it. Decide one of these, write down why, and put it in the go-live
record:

- **Back it up** with the database, encrypted, and give it the same retention
  as the database backup; or
- **Explicitly exclude it**, and state that a restore returns verification
  decisions without the images (a reviewer would have to ask for resubmission).

The decision sheet's step 6 is exactly this choice. It is not a default.

### 3.3 Frequency and location

- Database: **daily** full dump plus the provider's point-in-time recovery if
  available. A 30-day rolling window is the pilot proposal.
- Evidence tree: daily if included; otherwise excluded on purpose.
- Keep at least one copy **off the application server**, encrypted at rest,
  with access limited to the deployment operator. Do not leave backups in a
  directory the web app can serve.
- Test a restore **monthly** into a disposable database, using §3.1. A backup
  nobody restored is a hope, not a backup.
- Record every rehearsal in the operations log: date, dump size, restore target,
  what was verified, who did it.

### 3.4 How deletion propagates to backups

Deleting a file or clearing a path in the live database **does not rewrite
existing backups**. Plan §11.4 requires this to be documented, not wished away.

- A backup taken before a purge still contains the deleted evidence. Its extra
  life is bounded by the backup retention window (proposed 30 days).
- Therefore: **backup retention must be reviewed together with the evidence
  retention**. If the barangay's policy promises deletion after 90 days, a
  30-day backup window means the data can survive at most 120 days. Write that
  arithmetic into the signed decision.
- If a resident asks for deletion of specific evidence and a backup contains it,
  restore that backup to a scratch database, delete the file there, and do not
  put it back into service. Do not destroy the only backup to satisfy one
  request; record the request and the action taken.
- The purge audit row is the marker that says "this was deleted on purpose, not
  lost". Keep it for the audit-record period.

---

## 4. Incident runbook

An incident is any event that may have exposed, lost, or wrongly changed
personal data. Examples, with fictional descriptions only:

- **Suspected evidence exposure** — a private evidence file or a path to it
  appears somewhere it should not (a chat, a screenshot, an email, a public
  folder, a log).
- **Cross-tenant leak** — a resident or staff account sees another barangay's
  request, resident, attachment, verification row, or audit record.
- **Wrong decision** — a verification or request decision was made on the wrong
  person or the wrong request, or a reviewer acted outside their permission.
- **Data loss** — deleted evidence that should have been retained, a failed
  restore, a purge that ran earlier or wider than intended, a database that
  cannot be recovered.
- **Credential or token exposure** — a JWT, `JWT_SECRET_KEY`,
  `VERIFICATION_HMAC_SECRET`, or database password is known to someone who
  should not have it.

### 4.1 First actions (same hour)

1. **Stop the exposure, not the record.** Deactivate the account
   (`PATCH /api/admin/staff/{id}` with `is_active: false`) and, if a token or
   secret is involved, rotate `JWT_SECRET_KEY` (this invalidates every issued
   token) and/or `VERIFICATION_HMAC_SECRET`. Do **not** delete the audit log,
   the verification row, or the evidence file — preserve it.
2. **Preserve the evidence of the incident.** Export the relevant
   `audit_logs` rows, the affected request/verification ids, the API access
   log, and the application log to a read-only folder. Note the time window in
   UTC and local time.
3. **Write one line in the incident log:** who noticed, when, what they saw,
   what was done so far. Facts only; no speculation in the log.
4. **Notify the accountable people.** Barangay captain and the barangay privacy
   point person first; then the city/IT operator and the vendor contact. If
   personal data may have been accessed by an unauthorized person, the privacy
   point person decides whether the NPC's breach-notification rules and the
   data subjects' notification apply. **_This is a legal decision: confirm it
   with the barangay's counsel or DPO; this document is not legal advice._**

### 4.2 Within 24 hours

- Confirm scope: which barangay, which residents, which data categories, which
  time window.
- Decide containment: revoked sessions, corrected permissions, a patch, a
  restore, or a purge rerun.
- If the cause is a permission grant, review every account holding
  `verifications.review` and `settings.edit` in that barangay.
- If the cause is a bug, record the failing path and keep the reproduction
  fictional. Do not paste real evidence into a ticket.

### 4.3 Within 72 hours

- Written summary for the barangay: what happened, what data, what was done,
  what remains, and what the resident will be told (if anything).
- Corrective actions with owners and dates.
- Update this runbook if the incident exposed a missing step.

### 4.4 Contact placeholders the barangay must fill in

Keep this table in the signed operations record, not in the repository with
real numbers if the barangay prefers. The repository copy stays blank.

| Role | Name | Contact | Backup contact |
|---|---|---|---|
| Barangay captain |  |  |  |
| Privacy point person / DPO |  |  |  |
| Barangay records officer |  |  |  |
| City IT operator |  |  |  |
| Vendor / support |  |  |  |
| NPC breach notification contact |  |  |  |

Also record the barangay's process for **access, correction, complaints, and
verification appeals** (plan §11.1). A resident who is rejected needs a named
person to talk to, not a support email invented by the vendor.

---

## 5. Go-live checklist

Restated from `docs/verification-decisions-sheet.md`, in order. The owner column
is blank on purpose: the barangay fills it when it commits to a date.

### 5.0 Granting `verifications.review` today

There is no per-permission checkbox in the app. The **Staff & roles** screen
can promote a staff account to admin, which grants every permission — that is
not least privilege. Grant the permission explicitly through the API instead,
as an admin who holds `staff.manage`:

```bash
curl -X PATCH http://localhost:5000/api/admin/staff/7 \
  -H "Authorization: Bearer <admin-token>" \
  -H "Content-Type: application/json" \
  -d '{"permissions": ["requests.review","requests.decide","verifications.review"]}'
```

- The list **replaces** the role defaults. Sending only
  `["verifications.review"]` would take away the reviewer's request work;
  include the permissions they already use.
- An admin can only grant permissions the admin holds themselves; the API
  refuses anything wider.
- The change is audited as `staff.update`, and the account reports
  `permissions_custom: true`.
- To go back to the role defaults, send `{"permissions": null}` (the staff
  role has no verification permission).
- Revoke by removing the entry (or deactivating the account). The server
  re-reads the account on every request, so the change applies on the next
  request; a signed-in reviewer does not keep the permission until their token
  expires.

| # | Step | Evidence that it is done | Owner | Date |
|---|---|---|---|---|
| 1 | Decisions 1–6 recorded and signed | Signed sheet, one copy per barangay |  |  |
| 2 | Policy published in **Settings → Identity check** | Policy version bumped; admin screenshot or audit row `verification.policy.published` |  |  |
| 3 | Reviewer accounts granted `verifications.review` | `staff.update` audit row; account row shows `permissions_custom`; names match the decision |  |  |
| 4 | Retention job scheduled and observed once, dry run first | Scheduler entry, first dry-run output, first `--apply` output, `verification.evidence_purged` audit row |  |  |
| 5 | `VERIFICATION_HMAC_SECRET` set to a real secret in the environment | Secret present in the deployment environment (never printed); a submission stores a 64-character hash |  |  |
| 6 | Evidence directory backed up **or** explicitly excluded, with the reason written down | Signed backup decision, matching §3.2 |  |  |
| 7 | One rehearsal with fictional documents, end to end, by the people who will actually review | Dated rehearsal notes, reviewers' names, decisions reached |  |  |

Do not flip a seeded mock policy to "real" before steps 1–7. Until then the
system stays on mock data (`docs/multi-barangay-and-verification-plan.md`
§23.5), no real identity document may be collected, and no real evidence may be
uploaded.

### 5.1 After go-live

- Re-run the purge dry run weekly for the first month; confirm the scheduled
  run is still running (a task can be disabled by an update).
- Check the audit log for `verification.evidence_viewed` volume: a spike is
  either a real workload or someone looking where they should not.
- Review who holds `verifications.review` monthly.
- Test a restore monthly into a disposable database.
- Review the retention numbers with the barangay before the first anniversary,
  and whenever the records policy changes.
