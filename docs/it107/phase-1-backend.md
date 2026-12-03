# IT 107 — Secure Registration, Authentication and Monitoring

This folder is the IT 107 add-on to the existing BarangayFlow product. The
stack stays **Flutter + FastAPI + PostgreSQL** (the instructor approved a
different stack). The startup project and this security layer share one
database but are graded separately.

## Student seed

Student number: **241-00032** → **D1 = 3**, **D2 = 2**.

| Parameter | Formula | Mine |
|---|---|---|
| Min username length | `6 + (D1 mod 3)` | **6** |
| Max username length | `16 + (D2 mod 5)` | **18** |
| Min password length | `8 + (D2 mod 4)` | **10** |
| Max length of each name field | `20 + D2` | **22** |
| Failed log-ins before tier 1 | — (handout 8.3) | **3** |
| Lockout tier 1 (3rd failure) | `15 + D1` | **18 s** |
| Lockout tier 2 (6th failure) | `30 + 2×D1` | **36 s** |
| Lockout tier 3 (9th failure) | `60 + 4×D1` | **72 s** |
| Past tier 3 (10th+) | — | **72 s again** |
| OTP expiry | `3 + (D2 mod 3)` | **5 min** |
| Idle session timeout | — | **10 s** (demo) |
| IP block threshold (10 min) | `8 + D2` | **10 failures** |
| Auth question A | `(D2 mod 8)+1` | **Q3** — favorite teacher in high school |
| Auth question B | `((D2+3) mod 8)+1` | **Q6** — first song learned by heart |
| Auth question C | `((D2+5) mod 8)+1` | **Q8** — first dish you cooked |

The constants live in `backend/services/it107.py`. Change the student number
in one place only, then update the table above.

## My system fields (BarangayFlow)

Besides the core fields, registration collects four fields of four different
kinds, plus two optional supporting fields:

| Field | Kind | Required | Rule |
|---|---|---|---|
| Civil Status | dropdown | yes | Single / Married / Widowed / Separated; server checks the list |
| Purok / Zone | dropdown | yes | Purok 1–7; server checks the list |
| Years of Residency | number | yes | 0–99 |
| Government ID Type | dropdown | yes | PhilSys / UMID / PhilHealth / TIN / LTO / passport / senior / PWD / other |
| Government ID Number | formatted number | yes | The selected kind's printed shape; **AES-256-GCM encrypted** |
| Contact Number | formatted number | yes | 11 digits, starts with 09 |
| Household Size | number | no | 1–20 |

The Government ID Number is the sensitive field for protection 13. The
plaintext is never stored; the profile keeps the ciphertext, the last four
digits and the kind.

### Government ID shapes

One generic pattern rejected every card whose issuer prints its number
differently, so the form asks for the kind first. The catalogue lives in
`services/it107.py` (`GOV_ID_TYPES`) and is published by
`GET /api/secure/config`, so the label, the mask, the auto-hyphenation and the
server's regex are one source of truth.

| Kind | Shape | Digits |
|---|---|---|
| PhilSys / National ID | `0000-0000-0000-0000` | 16 (the PCN printed on the card) |
| UMID (SSS / GSIS) | `0000-0000000-0` | 12 (the CRN, not the SSS number) |
| PhilHealth ID | `00-000000000-0` | 12 |
| TIN (BIR) | `000-000-000` | 9 (no branch code) |
| Driver's License (LTO) | `N01-23-456789` | alphanumeric |
| Philippine Passport | `P1234567A` | 9 characters |
| Senior Citizen ID | as printed | LGU-issued, 4–30 characters |
| PWD ID | as printed | LGU-issued, 4–30 characters |
| Other government ID | as printed | 4–30 characters |

The PhilSys **PSN** (12 digits) is confidential under RA 11055 and is never
collected; residents are asked for the **PCN** printed on the card.

## Phase 1 — backend (complete)

New code:

- `backend/services/it107.py` — seed constants, question bank, every validator
  and the exact handout error messages.
- `backend/services/crypto.py` — AES-256-GCM encrypt/decrypt with a random IV.
- `backend/services/mailer.py` — SMTP (Gmail App Password) with a dev-mode
  `backend/logs/mail.log` fallback.
- `backend/services/activity.py` — append-only activity events, IP handling,
  alert emails.
- `backend/services/otp.py` — hashed 6-digit codes, 5-minute expiry, 3
  attempts, 60-second resend cooldown, 3 resends / 15 minutes.
- `backend/services/lockout.py` — 3 / 6 / 9 failure tiers, server-side
  countdown state, IP threshold.
- `backend/services/secure_session.py` — server-side session rows, CSRF
  tokens, single-use reset grants.
- `backend/services/captcha.py` — reCAPTCHA v2 server verification.
- `backend/routes/it107_auth.py` — `/api/secure/*` endpoints.
- `backend/routes/it107_dashboard.py` — `/api/admin/security/*` read-only
  dashboard data.
- `backend/migrations/versions/e5a1c7d20f93_it107_security.py` — schema,
  including a PostgreSQL trigger that refuses UPDATE/DELETE on `activity_log`.
- `backend/migrations/versions/f3a9c2b71d05_government_id_type.py` — stores
  which government ID kind the resident presented.
- `backend/tests/test_it107_security.py` — 13 tests.
- `backend/tests/test_government_ids.py` — 25 tests for the ID catalogue.

### Endpoints

| Method | Path | Purpose |
|---|---|---|
| GET | `/api/secure/config` | seed limits, questions, dropdown lists, reCAPTCHA site key |
| GET | `/api/secure/privacy` | Privacy Notice text |
| GET | `/api/secure/username-available?username=` | live availability check |
| POST | `/api/secure/register` | full registration, hashes, encryption, OTP |
| POST | `/api/secure/verify-otp` | registration OTP → session |
| POST | `/api/secure/resend-otp` | cooldown-limited resend |
| POST | `/api/secure/login` | username + password + reCAPTCHA → login OTP |
| POST | `/api/secure/login/verify-otp` | OTP → session |
| POST | `/api/secure/forgot/start` | CAPTCHA, refuses an unknown username, returns the three questions |
| POST | `/api/secure/forgot/answer` | answer + re-enter, counts toward lockout |
| POST | `/api/secure/forgot/verify-otp` | OTP → single-use reset token |
| POST | `/api/secure/change-password` | reset grant + history check |
| GET | `/api/secure/session` | current CSRF token / idle timeout |
| POST | `/api/secure/logout` | revokes the server-side session |
| GET | `/api/admin/security/dashboard` | admin-only dashboard data |
| GET | `/api/admin/security/live` | 60-second refresh endpoint |

### Decisions recorded for the Design Decisions document

- **Email:** SMTP through `smtplib` with a Gmail App Password; dev mode writes
  to `backend/logs/mail.log`. No password or key is committed.
- **A failed CAPTCHA** is logged as `CAPTCHA_FAILED` and rate-limited, but it
  does **not** count as a failed log-in. Counting it would let an attacker
  lock a real account without knowing the password.
- **Sessions** are JWT + a server-side `security_sessions` row. The token has a
  `jti`; the row carries the CSRF token and the last-seen time. Log-out
  revokes the row, so the back button cannot reuse the token.
- **Change Password** is reachable only with a single-use reset grant created
  after the reset OTP. Opening the endpoint directly returns 403.
- **The activity log** is append-only in the app and protected by a PostgreSQL
  trigger. The dashboard has no edit or delete route.
- **No ID Number.** The handout's ID Number is a student-number pattern; real
  residents do not have one, so the field was dropped. Uniqueness is enforced
  on `username` and `email`, and identity is verified with the encrypted
  Government ID Number. See `design-decisions.md` §12.

## Running the backend tests

```powershell
cd backend
python -m pytest tests/ -q
```

Phase 1 result: **184 passed** (171 original + 13 new). The Alembic revision
upgrades, downgrades and upgrades again cleanly on SQLite.

## What is not wired yet

The Flutter app still calls the legacy `/api/auth/login` and
`/api/auth/register`. With `IT107_ENFORCE=1` those endpoints intentionally
return 404, so the resident app cannot sign in until Phase 2 switches it to
`/api/secure/*`. For local product work before then, set `IT107_ENFORCE=0`
in `.env`; for the IT 107 demo set it back to `1`.

## Next phases

2. Flutter auth UI: full registration, privacy notice, OTP, two-step log-in,
   lockout countdown, forgot/change password, reCAPTCHA v2, idle warning.
3. Admin security dashboard in the Flutter staff console, `monitor` script,
   seed/admin accounts, docs (proposal, threat model, privacy note, error
   mapping, journal), SQL dump.
