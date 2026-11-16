# Live Integration Rehearsal — 2026-11-16

A real API process was started on port 5055 with a fresh SQLite database, the
seed applied, and every IT 107 flow exercised over HTTP. This is deliberately
not a `TestClient` run: it catches routing, environment, mail-log, session and
dashboard wiring that unit tests cannot.

## Environment

| Setting | Value |
|---|---|
| `IT107_ENFORCE` | `1` |
| `RECAPTCHA_ENABLED` | `0` (the real checkbox needs a live Google key) |
| `MAIL_DEV_MODE` | `1` (OTP read from `backend/logs/mail.log`) |
| `FIELD_ENCRYPTION_KEY` | 32-byte test key |
| `JWT_SECRET_KEY` | rehearsal-only 32+ byte key |
| Database | temporary SQLite, migrated and seeded |
| Port | `127.0.0.1:5055` |

Command:

```powershell
cd backend
python scripts/rehearse_it107.py
```

## Result — 43 checks, 0 failed

| Flow | Checks |
|---|---|
| API + config | health, secure config, three seeded questions, open barangay |
| Registration | accepted, duplicate username refused, OTP verifies, `/me` works |
| CSRF | token returned, logout without it refused (403), with it works |
| Log-in | password asks for OTP, no token before OTP, OTP creates a session |
| Lockout | 3 failures → 423, `retry_after` present (17 s observed) |
| Forgot | three questions, answer accepted, reset OTP, grant issued |
| Change Password | no grant → 403, success, replay of grant → 403 |
| Password history | old password refused, new password accepted, new session |
| Authorization | resident dashboard → 403 |
| Admin | password + OTP, dashboard 200 with all five sections, flags visible |
| Attacks | SQL injection 401, XSS username 401, IP block 429 |
| Monitoring | script found 2 flags; both visible on the dashboard |
| XSS evidence | `<script>alert(1)</script>` stored as text in the event row |
| Admin logout | without CSRF 403, with CSRF 200 |

Monitoring output from the run:

```
IT 107 Monitoring Report  -  2026-11-16 09:43 PM PHT
Scanned: 37 events (last 24 hours)
[HIGH] IP over threshold    203.0.113.9              10 failures, 10 usernames
[MED ] Account targeted     targetuser               failures from 3 IPs
New flags written: 2      Already flagged today: 0
```

## One finding, fixed in the client harness

The first run used a one-letter middle name. The server correctly returned
**“Middle Name must be at least 2 characters.”** The rehearsal payload now uses
a two-letter-plus value. No server defect was found.

## What this proves

- The secure registration → OTP → session path works against a real process.
- No session exists before the log-in OTP.
- The lockout countdown and the IP block are enforced by the server.
- Forgot Password reaches Change Password only through the single-use grant.
- The admin dashboard is reachable only by an admin, reads real flags, and
  shows attacker text without executing it.
- The monitoring script writes flags that the dashboard can display.

## What it does not prove

- **Real SMTP delivery.** The rehearsal used the dev mail log. A live inbox
  test is still required with the Gmail App Password.
- **A live reCAPTCHA token.** The rehearsal disabled the widget. The server
  verification path is unit-tested, and the web build compiles, but a real
  Google token has not been posted.
- **Browser click-through of the Flutter UI.** The web build compiles and the
  widget suite passes; a human should still run the demo script once on Chrome.
- **PostgreSQL.** The rehearsal used the SQLite dev fallback. Run the same
  script against PostgreSQL before the final submission if possible.

## Cleanup

The rehearsal database and mail log were deleted after the run. They are
gitignored (`backend/*.db`, `backend/logs/`).
