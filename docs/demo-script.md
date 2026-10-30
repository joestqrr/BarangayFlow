# BarangayFlow v0.1 Demo Script + UAT Checklist

**Scope:** single-barangay MVP, fictional sample data only.
**Setup (once):** backend migrated + seeded (`alembic upgrade head`,
`python -m seed`); API on `http://localhost:5000`; app pointed at it.
Demo accounts: `maria.santos@example.com` / `Resident123!`,
`alex.rivera@example.com` / `Staff123!`, `admin@example.com` / `Admin123!`.

**Phase E update (Cabadbaran pilot).** Reference numbers are now per barangay:
Poblacion 9 issues `POB9-2026-000001`, La Union `LAU-2026-000004`. Poblacion 9
requires identity verification before filing and renames two statuses; La Union
does neither. For the executed two-configuration walkthrough that supersedes
Part A, run `python tools/pilot_walkthrough.py` and read
`docs/pilot-walkthrough-transcript.txt`. Parts B and C remain the human script;
`docs/pilot-feedback-templates.md` is the pilot version.

## Part A — Joint demo runbook (~10 min, one shared DB)

1. **Resident submits (mobile persona).** Sign in as Maria → Home shows
   catalog from `GET /api/document-types` → open Barangay Clearance →
   purpose "Employment requirement" → attach a JPG → submit → a per-barangay
   reference number (`POB9-2026-000001` in the Poblacion 9 seed) appears
   immediately.
2. **Staff triages (staff persona).** Sign in as Alex → Overview counts the
   new submission → Requests queue → server search finds it by reference →
   open review → download the attachment (byte-identical) → move to
   Under Review, then Processing with remarks.
3. **Resident sees progress.** Back as Maria → My Requests shows Processing →
   detail shows staff remarks + timeline → notification arrived.
4. **Correction loop.** As Alex, move another request to Needs Correction
   with instructions → as Maria, see the banner, attach the corrected file,
   resubmit → queue shows it Under Review again → Ready for Pickup with
   pickup instructions → Completed.
5. **Admin minute.** As admin: provision a staff account, deactivate it
   (sign-in fails 403), review audit logs, check Reports (received, by
   status/type, avg processing hours) and server settings.
6. **Security spot-checks.** Resident B cannot open Maria's request (404);
   resident cannot reach `/api/staff/*` or `/api/admin/*` (403); bad login
   bursts get 429; oversized upload gets 413/422 JSON (never HTML).

## Part B — UAT tasks (2–3 residents + 1–2 staff, prospective users)

Ask each tester to think aloud. Record exact words, not summaries.

- Resident: register → submit a Clearance with a photo → find the reference
  number → track it to Ready for Pickup → download your file → ask: what
  was confusing? What would you change?
- Staff: sign in → find today's submissions → request a correction with
  instructions → approve one to Processing → ask: is any queue info missing
  for your daily triage? Are the remarks clear enough to send to residents?
- Admin: provision + deactivate a staff account → read the audit log →
  open Reports → ask: what would you need before a real pilot?

## Part C — Feedback capture (per Agile loop)

For each note record: who (role, no real PII), what they tried, what broke
or confused, severity (blocks demo / annoys / nice-to-have), and the phase
it maps to. Triage into: fix before pilot, v0.2 backlog, or wont-fix with a
one-line reason. Do not start building during UAT — log first.
