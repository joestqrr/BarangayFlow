# Phase 3 — Dashboard, monitoring script, seed and documentation

Phase 3 closes the handout's admin side.

## Staff and admin sign-in

There is no separate staff login screen. The signed-out app shows the same
secure `/api/secure/login` screen for everyone; after the OTP the server role
routes the account to the resident shell, the staff console, or the platform
screen. The seeded barangay administrator is:

| Username | Password | Role |
|---|---|---|
| `p9admin` | `Admin123!` | admin |

The seed gives every demo account a username, an ID Number, a verified email,
three hashed security questions (answer `Bantay`) and a password-history row.
Replace the `example.com` inboxes in `backend/seed.py` with real inboxes before
the demo; OTPs and alerts go to the account email.

## Admin security dashboard

`lib/screens/staff/staff_security.dart`, reachable from the staff sidebar as
**Security**. It calls:

- `GET /api/admin/security/dashboard` for the first render and filters;
- `GET /api/admin/security/live` every 60 seconds.

It shows the seven summary cards, a 24-hour failed-log-in bar chart, the five
busiest IPs with blocked state, the monitoring-script flags, and the latest 50
events with username/IP/date/event filters. There is no edit or delete control;
the page only issues GET requests.

A non-admin who opens it gets **Access denied** and the server writes
`ADMIN_ACCESS_DENIED`. Every admin open writes `ADMIN_VIEWED_DASHBOARD`. The
auto-refresh does not write a second “viewed” row every minute.

The log is rendered as text, so an attacker's `<script>alert(1)</script>`
username appears literally and cannot execute.

## Monitoring script

`backend/services/monitoring.py` holds the four detections; `backend/scripts/monitor.py`
is the command-line wrapper.

```powershell
cd backend
python scripts/monitor.py
```

Patterns:

1. **IP over threshold** — one IP at or above 10 failures in 24 hours, across
   any usernames. Severity HIGH.
2. **Account targeted** — one username with failures from three or more IPs.
   Severity MED.
3. **OTP guessing** — five or more `OTP_FAILED` for one account inside ten
   minutes. Severity MED.
4. **Off-hours log-in** — a `LOGIN_SUCCESS` between 12:00 AM and 5:00 AM PHT.
   Severity LOW.

Each finding becomes one `security_flags` row per pattern/target/day, so a
15-minute schedule never duplicates. The script uses SQLAlchemy prepared
queries and is not imported by any route; the browser cannot execute it.

`backend/tests/test_monitor.py` seeds all four patterns, asserts every flag,
then runs the scan again and asserts zero new flags.

## Documentation package

Created in `docs/it107/`:

- `README.md` — index and quick start
- `seed-table.md` — first-page seed table
- `proposal.md` — Appendix A system proposal
- `threat-model.md` — Appendix B, one row per protection with C/I/A
- `design-decisions.md` — every “Your call”
- `privacy-note.md` — RA 10173 fields, purpose, protection, retention
- `error-message-mapping.md` — every validation rule and exact message
- `journal.md` — four weekly entries
- `test-accounts.md` — admin + two residents
- `demo-script.md` — the 20-minute demo, including the attack checks
- `schema.sql` — full schema + seed data (6 users, 31 barangays, 15 document
  types, all IT 107 tables)

## Verification

```
python -m pytest tests/ -q        186 passed
flutter test                      209 passed
flutter analyze                   0 errors, 0 warnings, 10 pre-existing info
flutter build web --release       succeeded
alembic upgrade/downgrade/upgrade clean
seed twice                        identical counts
```

## Remaining before submission

1. Set `DEMO_ADMIN_EMAIL`, `DEMO_RESIDENT1_EMAIL` and `DEMO_RESIDENT2_EMAIL`
   in `.env` to real inboxes, then reseed. `backend/seed.py` reads those
   variables.
2. Put real values in `.env`: `JWT_SECRET_KEY`, `FIELD_ENCRYPTION_KEY`,
   `SMTP_*`, `RECAPTCHA_*`. Keep `IT107_ENFORCE=1`.
3. Turn on Gmail 2-Step Verification and create an App Password; the normal
   password will not work.
4. Create the reCAPTCHA v2 site in the Google admin console and add both keys.
5. Commit the work in at least 30 meaningful commits across four weeks. The
   Phase 1–3 files are currently uncommitted; `MASTER_PROJECT_CONTEXT.md` and
   the pitch decks were already untracked before this work.
6. Run one full rehearsal of `demo-script.md`, including a real OTP reaching a
   real inbox.
7. If the instructor wants a PostgreSQL dump specifically, run
   `pg_dump --no-owner --no-privileges barangayflow > docs/it107/schema.pg.sql`.
   `schema.sql` is the SQLite dev dump (portable, includes the seed rows).
