# Threat Model — Appendix B

One row per protection in section 12 of the handout, plus the authentication
threats the controls are meant to stop. **CIA** says which part of the triad
the countermeasure mainly defends.

| Threat | Vulnerability | Countermeasure | CIA | How I tested it |
|---|---|---|---|---|
| Attacker injects SQL | User input joined into a query | Prepared statements through SQLAlchemy for every query | C, I | `' OR '1'='1` as username → 401, no SQL error |
| Attacker injects script | Unescaped log/username output | Values are rendered as text in Flutter (no HTML execution); JSON never interpreted | I | `<script>alert(1)</script>` as username → shown literally on the dashboard |
| Attacker forges a state-changing request | No request token | Per-session `X-CSRF-Token` checked on every authenticated mutation | I | Removed the header → 403 `CSRF_REJECTED` |
| Attacker enumerates usernames | Different messages for unknown user vs wrong password | Log-in keeps one `Invalid username or password.`; Forgot step 1 refuses an unknown username (`No account was found with that username.`) — a deliberate demo trade-off, bounded by CAPTCHA and 30 attempts/min per IP | C | Compared both log-in responses; typed `ghostuser` in Forgot → 404, no questions |
| Attacker guesses many accounts from one network | No IP-level limit | 10 failures in 10 minutes blocks the IP for 10 minutes | C, A | 10 failures across usernames → next request 429 |
| Attacker steals a session token | Long-lived stateless token, no server check | JWT `jti` + server-side `security_sessions`, 10-second idle timeout (demo), revoke on logout | C, I | Left it idle; back button and old token → 401 |
| Attacker reuses an old password | No password history | Current hash + last 3 hashes refused | C | Changed back to the current password → 400 |
| Automated registration | No hidden check | Honeypot field; a filled field is refused silently and logged | C, A | Filled the hidden field with browser tools → no account, generic response |
| Nobody can tell what happened | No security log | Append-only `activity_log` with event type, user, IP, browser, time | I, A | Read the dashboard after each attack |
| Error messages leak internals | Framework tracebacks in the response | Generic 500; real traceback to `backend/logs/it107_errors.log` | C | Broke an input; response says only "Internal server error" |
| Secrets committed to Git | Keys in source | `.env` / `FIELD_ENCRYPTION_KEY` / SMTP / reCAPTCHA secret outside Git, `.gitignore` from day one | C | Searched Git history; no real key present |
| Clickjacking and MIME sniffing | Missing headers | `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Content-Security-Policy` | I | Browser network tab on every API response |
| Database theft exposes IDs | Plaintext Government ID Number | AES-256-GCM with a random IV; only ciphertext and last four digits stored | C | Opened the database; the field is unreadable |
| Password guessing | Unlimited attempts | Progressive lockout at the 3rd / 6th / 9th failure, 18 / 36 / 72 second tiers (72 s repeats), countdown, alert emails | C, A | Failed 3 times; tier 1 locked for 18 seconds |
| OTP guessing | Unlimited codes | 6 digits, hashed, 5-minute expiry, 3 attempts, single use, resend cooldown | C | Three wrong codes, then the right one → rejected |
| Reset page reached directly | No proof of earlier steps | Single-use reset grant created only after the correct OTP | C | Opened Change Password without a grant → 403 |
| Log tampering | Dashboard could edit/delete | No update/delete route; PostgreSQL trigger refuses both | I, A | Searched the code; no log mutation path |
| Admin account impersonation | Self-registered admin | Admin is created by the seed, never through registration; role checked on the server | C | Normal user opened the dashboard → 403 and `ADMIN_ACCESS_DENIED` |

## CIA summary

- **Confidentiality:** hashing, AES-256 encryption, private activity log,
  admin-only dashboard, no secrets in Git.
- **Integrity:** prepared statements, CSRF tokens, append-only log, password
  history, server-side validation.
- **Availability:** IP blocking and lockouts are bounded; the monitoring script
  flags attacks instead of disabling the service.
