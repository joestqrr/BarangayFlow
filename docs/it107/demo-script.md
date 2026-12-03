# Live Demo Script (20 minutes)

## Before the room

```powershell
# From the repo root: starts the API and the built web app, waits until ready
.\start-demo.ps1

# First time only, or after changing the seed
cd backend
python -m alembic upgrade head
python -m seed
```

Open <http://localhost:8080>. Stop everything afterwards with
`.\start-demo.ps1 -Stop`.

The old two-terminal way still works if you prefer to watch the logs:

```powershell
# Terminal 1 — backend
cd backend
python -m uvicorn app:app --host 0.0.0.0 --port 5000

# Terminal 2 — web app
cd backend
python -m uvicorn scripts.serve_web:app --host 127.0.0.1 --port 8080
```

Have the inbox open in another window. The `.env` must have
`IT107_ENFORCE=1`, real `SMTP_*` values and a real `FIELD_ENCRYPTION_KEY`.
Show that the values are present; do not show the secret values.

## Part 1 — Demo (6 minutes)

1. **Bad registration first.** Open Register. Type:
   - First Name `juan` → “First letter of your name must be capital.”
   - `JUAN` → “Do not use all capital letters.”
   - `Ju4n` → “Numbers are not allowed in First Name.”
   - ZIP Code `86` → “ZIP Code must be exactly 4 digits.”
   - Birthdate for a 17-year-old → “You must be at least 18 years old to register.”
   - Leave consent unticked → “You must agree to the Privacy Notice to register.”
2. **Correct registration.** Fill every required field and the three seeded
   questions, tick consent, submit. Open the inbox, enter the 6-digit code,
   and land signed in.
3. **Two-step log-in and lockout counter.** Sign out. Enter the wrong password
   three times. After each one the login screen shows a live meter —
   **"Attempt 1 of 3 — 2 tries left"** with filled pips — turning red at
   "1 try left" with the warning *"One more failed attempt locks this
   account."* The third attempt replaces the meter with the red **Account
   locked** panel and a counting-down timer (`18s` → `0`). Point out that
   BOTH the Sign-in button and the "Create one" link are disabled while it
   counts. Open the inbox and show the alert email with time, IP and browser.
   Wait for the countdown, sign in correctly, enter the login OTP. (Failing
   three more times re-locks for 36 s, then 72 s at the ninth; past that the
   72-second lock repeats.)
4. **Forgot and Change Password.** Sign out. Choose Forgot Password (the link is
   visible under Sign in from the start), enter the username, solve the
   CAPTCHA, pick Q3, answer `Bantay` twice, enter the reset OTP, set a new
   password. Show `Successfully Change Password.` Sign in with the new password
   and prove the old one fails. Before the real username, type one that does not
   exist — the form refuses it with `No account was found with that username.`
   and never shows the questions.
5. **Monitoring script.** In the backend terminal:

   ```powershell
   python scripts/monitor.py
   ```

   Show the four findings and the `security_flags` rows.
6. **Dashboard.** Sign in as `p9admin`, open **Security**. Show the summary
   cards, the 24-hour bars, top IPs, flags, and the last 50 events. Apply a
   username filter. Point out there is no edit or delete control.

## Part 2 — Explanation (6 minutes)

The instructor picks four code areas. Be ready to explain:

- `backend/services/it107.py` — seed constants and exact messages.
- `backend/routes/it107_auth.py` — registration, OTP, lockout, reset grant.
- `backend/services/otp.py` — hashed code, expiry, 3 attempts, resend limits.
- `backend/services/crypto.py` — AES-256-GCM with a random IV.
- `backend/services/monitoring.py` — the four patterns and duplicate rule.
- `backend/app.py` — security headers and the CSRF check.

## Part 3 — Additional requirement (8 minutes)

Build the instructor's new requirement on the spot. Keep the same pattern:
server validation first, then the UI, then the log entry. Do not use AI.

## Security checks to show on request

| Check | Expected |
|---|---|
| Username `' OR '1'='1` | 401, no SQL error |
| Username `<script>alert(1)</script>` | Dashboard shows the text, no alert |
| Remove `X-CSRF-Token` from a mutation | 403 `CSRF_REJECTED` |
| Open Change Password without the reset grant | 403 |
| Three wrong OTPs, then the right one | Rejected |
| Wait past the OTP expiry | Rejected |
| Leave the app idle for 10 seconds | Signed out; warning before it |
| Normal user opens Security | “Access denied” and `ADMIN_ACCESS_DENIED` |
| Logged-out `/api/admin/security/live` | 401, no data |
| Open the database | Passwords, answers and OTPs are hashes; the Government ID is ciphertext |
| Open `scripts/monitor.py` in a browser | Not served; the file is not a route |
| Search Git history for secrets | No real key or App Password |

## Before every run

Rehearsing the lockout leaves counters and an IP block behind, which makes the
next demo start at "0 tries left" or answer 429 immediately. With the API
stopped, clear it:

```powershell
cd backend
python scripts/reset_lockout.py     # resets all counters, attempts and IP blocks
```

Then start the API again. Do this immediately before presenting.
