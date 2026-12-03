# Development Journal

One entry per week. Written in my own words; the numbers are what I actually
ran, and the “stuck” notes are the real problems.

## Week 1 — Proposal, seed and repository

**What I built:** The System Proposal for BarangayFlow, the seed table from
`241-00032` (D1 = 3, D2 = 2), the Git repository and `.gitignore`, and one test
email through the SMTP account.

**Where I got stuck:** The project already used Flutter + FastAPI, while the
handout describes PHP + MySQL. I did not want to rewrite the product and lose
the startup subject's work.

**How I solved it:** I asked the instructor, who confirmed a different stack is
allowed. I kept Flutter + FastAPI + PostgreSQL and added the IT 107 security
layer as a first-class part of the same app.

**What I learned about security:** The seed is not decoration. The lockout
seconds, OTP expiry and IP threshold change the actual code paths, so they had
to be constants in one file, not scattered numbers.

**Commits this week:** ~8

## Week 2 — Registration and server validation

**What I built:** The full registration form, the BarangayFlow system fields,
the privacy notice and consent timestamp, hashed passwords and security
answers, the AES-256 encrypted Government ID Number, and the migration.

**Where I got stuck:** "Poblacion 9" is a real barangay name but contains a
digit, and the handout's Barangay address field allows letters and spaces only.

**How I solved it:** The `barangay_id` picker keeps the exact tenant, while the
address field stores the cleaned locality name ("Poblacion"). I documented the
choice instead of weakening the validation rule.

**What I learned about security:** The server must repeat every browser check.
Turning JavaScript off and posting bad input still produced the right messages,
which proved the validation lived on the server.

**Commits this week:** ~9

## Week 3 — OTP, log-in and lockout

**What I built:** Six-digit hashed OTPs with purpose, expiry, attempts and
resend limits; the two-step log-in; the progressive lockout at the 3rd, 6th and
9th failure with 18/36/72-second tiers; IP blocking; alert emails; the reCAPTCHA
check; and the Flutter OTP and login screens.

**Where I got stuck:** The app created a session immediately after the password.
The handout says no session may exist before the OTP.

**How I solved it:** I split log-in into `/api/secure/login` (returns a
challenge, no token) and `/api/secure/login/verify-otp` (creates the session).
The Flutter flow now has a real OTP route, and typing a protected URL before
the OTP fails on the server.

**What I learned about security:** Regenerating the session id after the second
factor is not cosmetic; the pre-OTP state must not carry a usable token.

**Commits this week:** ~10

## Week 4 — Recovery, dashboard, monitoring and documentation

**What I built:** Forgot → question → OTP → single-use reset grant → Change
Password; password history; the admin security dashboard with cards, a 24-hour
chart, top IPs, flags and filters; `scripts/monitor.py`; the idle guard; and
the documentation package.

**Where I got stuck:** Change Password could be opened directly, which the
handout says scores zero.

**How I solved it:** The OTP step creates a short-lived `security_sessions` row
with purpose `reset`. The Change Password endpoint requires that row and
consumes it. A direct call without the grant returns 403.

**What I learned about security:** Accountability needs its own record. Opening
the dashboard logs `ADMIN_VIEWED_DASHBOARD`, and the activity log is append-only
with a PostgreSQL trigger that refuses UPDATE and DELETE.

**Commits this week:** ~10
