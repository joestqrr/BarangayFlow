# Design Decisions

Every “Your call” in the handout, with the reasoning. The implementation is in
`backend/`, and the tests that prove each choice are in
`backend/tests/test_it107_security.py` and `test_monitor.py`.

## 1. Password hashing

I use Werkzeug's **scrypt** through `generate_password_hash`, with a random
salt per password. Scrypt is memory-hard, so a stolen database cannot be
brute-forced as cheaply as a fast hash such as SHA-256. It is already the
project's hasher, so existing accounts keep working. Passwords are never
stored, logged or emailed.

## 2. What makes a password Weak, Medium or Strong

- **Weak:** shorter than 10 characters, or fewer than three character classes.
- **Medium:** at least 10 characters and three of lowercase, uppercase, digit
  and symbol.
- **Strong:** at least 12 characters and all four classes.

Weak is refused by the server as well as the meter, so editing the Flutter
client cannot submit one. I chose 10 as the floor because it is this student's
seed (`8 + D2 mod 4`), and 12 for Strong because length is the cheapest defence
against guessing.

## 3. Why hash a security answer

Answers are shared secrets with low entropy: a favourite teacher or first dish
can be guessed from social media. If the answer were plain text, anyone with a
database read could reset any account. Hashing makes the answer a one-way
value; the server only compares a new answer with the stored hash. Answers are
lowercased first so `Bantay` and `bantay` both match.

## 4. Does a failed CAPTCHA count as a failed log-in?

**No.** It is logged as `CAPTCHA_FAILED` and rate-limited, but it does not
increase the account's failure counter. If it did, an attacker could lock a
real resident's account without knowing the password by submitting a wrong
CAPTCHA repeatedly. The CAPTCHA is there to stop bots, not to create a
denial-of-service tool.

## 5. Is “disabling the back button” enough?

No. A hidden or disabled button is a client-side decoration; anyone can clear
storage, re-enable the button or call the endpoint directly. What protects the
page is the server: every protected route depends on a valid JWT whose `jti`
still exists in `security_sessions`, is not revoked, and is inside the seeded
8-minute idle timeout. Log-out revokes the row, so the old token is dead even
if the browser keeps it.

## 6. How a verified user reaches Change Password

The OTP step creates a **single-use reset grant** in `security_sessions`
(purpose `reset`, 10-minute expiry, random 32-byte id). The client receives
that id only after the correct OTP. `POST /api/secure/change-password` checks
the grant, uses it once and revokes it. Opening Change Password without the
grant returns 403, so the page cannot be reached by typing a URL.

## 7. Protecting the activity log

The application has **no UPDATE or DELETE path** for `activity_log`. On
PostgreSQL the migration adds a trigger that raises an exception on both
operations, so even a future mistaken query fails loudly. The dashboard calls
only GET endpoints. The database account should therefore be allowed only
INSERT and SELECT on that table; I explain the `GRANT` in the operations notes.
Watching the log is itself logged as `ADMIN_VIEWED_DASHBOARD`.

## 8. Running the monitoring script automatically

On Windows I would create a Task Scheduler task triggered every 15 minutes:

```
Program:   C:\...\backend\.venv\Scripts\python.exe
Arguments: scripts\monitor.py
Start in:  C:\...\backend
```

On Linux the equivalent is a cron entry:

```
*/15 * * * * cd /srv/barangayflow/backend && .venv/bin/python scripts/monitor.py >> logs/monitor.log 2>&1
```

The script writes one flag per pattern/target/day, so a 15-minute schedule
does not create duplicate rows. During the demo I run it by hand.

## 9. Can a JavaScript file really be hidden?

No. A browser loading `js/app.js` with a `<script>` tag sends the same request
as a person typing that address; the server cannot tell them apart. If the file
were truly hidden, the page would break. In this project the compiled Flutter
bundle is public by nature. What I did: no secrets in client code, all
authorization on the server, and every sensitive read requires a valid session.
The real protection is the server check, not the obscurity of the file.

## 10. Email delivery

I use SMTP through Python's `smtplib` with a Gmail **App Password**, because
the handout's PHPMailer choice does not exist in a Python stack and the
instructor allowed a different stack. The App Password lives in `.env`, never
in Git. For local work `MAIL_DEV_MODE=1` writes the complete message to
`backend/logs/mail.log`, so the OTP flow can be tested without consuming the
Gmail quota. The demo uses real SMTP so the code reaches a real inbox.

## 11. CAPTCHA on a Flutter app

The demo runs the Flutter **web** build. The reCAPTCHA v2 checkbox is Google's
own widget on a small page served by the API (`/api/secure/captcha`); it posts
the token to the Flutter parent frame. The server verifies the token with the
secret key on every log-in and Forgot request. A phone build shows a clear
fallback rather than sending a fake token, because the demo surface is the
browser.

The frame is **not** squeezed into the form. Google answers with a 78px
checkbox most of the time, but escalates to a ~520px image challenge when it
distrusts the traffic. An inline 82px frame clipped that challenge behind
scrollbars (a real defect found during the browser run), and measuring the
iframe's height from the parent is a cross-origin workaround that is easy to
break with a cached bundle. The CAPTCHA therefore opens in a fixed-size
dialog: one "Verify" button in the form, Google's widget at full size inside
the dialog, the token posted back on success, and an empty token on expiry so
a stale answer can never be submitted.


## 12. Why `id_number` is not the literal database primary key

The handout calls ID Number the primary key. In this product every existing
table already references `users.id`, so replacing it would require a risky
rewrite of requests, attachments, verification and audit foreign keys. I made
`id_number` **unique, indexed and the business key** used by registration and
lookup, and kept `users.id` as the surrogate key. The behavior the rubric
tests — uniqueness, duplicate message, lookup — is enforced on `id_number`.

## 13. Session storage and CSRF

The Flutter client sends a bearer JWT, so classic cookie CSRF is not possible.
The rubric still requires a server-checked token, so every authenticated
mutation also sends `X-CSRF-Token`, which is compared with the session row. A
missing or stale token is logged as `CSRF_REJECTED` and refused with 403.

## 14. Error handling and secrets

Users see generic messages; real errors go to `backend/logs/it107_errors.log`
outside any web root. Database, SMTP, reCAPTCHA and AES secrets live in `.env`
(gitignored) or `FIELD_ENCRYPTION_KEY`; `.env.example` contains only fake
values. `backend/logs/` is gitignored too.

## 15. Scope of the monitoring script

The script reads the last 24 hours and detects four patterns: IP over the
seeded threshold, an account attacked from three or more IPs, five wrong OTPs
inside ten minutes, and a successful log-in between midnight and 5 AM PHT. It
writes a flag only once per pattern/target/day, so running it every 15 minutes
is safe.

## 16. Where the CAPTCHA is required, and where it is not

The reCAPTCHA v2 checkbox is required on **log-in** and on the Forgot Password
start step. Registration does not show one. Registration already cannot
complete without a working e-mail address (the account stays unverified until
the OTP is entered), it has a hidden honeypot field, and the account cannot
sign in until the e-mail is verified. Adding a CAPTCHA there would not stop an
attacker who can already read the mailbox, and it would slow down the one flow
the demo shows most. Every token that is collected is verified on the server
with the secret key; a failed check is logged as `CAPTCHA_FAILED` and never
counts as a failed log-in.

## 17. Why registration is six short screens instead of one long form

The resident form has 23 required values. Presenting them in one column worked
for grading but failed the actual users of a barangay service: an elderly
resident had to scroll past two dozen inputs, remember what they had already
typed, and scroll back to fix a field. Measured against the usual guidance for
low-literacy and older users (GOV.UK "one thing per page", the onboarding
wizards in GCash and Maya), the length of the form was the smaller problem —
the number of places to make a mistake was the larger one.

Registration is now a six-step wizard:

| Step | Fields |
|---|---|
| 1. Your name | ID Number, First / Middle / Family Name, Name Extension, Birthdate |
| 2. Your details | Civil Status, Government ID Number, Years of Residency, Household Size |
| 3. Where you live | Barangay, Purok / Street, Purok / Zone, ZIP Code |
| 4. Contact and sign-in | Email, Contact Number, Username, Password ×2 |
| 5. Security questions | Q3, Q6, Q8 |
| 6. Review and consent | read-only summary, Edit links, RA 10173 consent |

Nothing was removed from the server contract. The fields that disappeared from
the screen are now derived instead of typed:

- **Barangay** was a text input *and* a picker; it is now derived from the
  picker, and the server still receives `barangay_name`.
- **Municipality / City and Province** are filled from the barangay record
  (`/api/barangays` already returned them). Three text inputs became one line
  of text with an **Edit** link, which also appears automatically if the record
  is missing the city or is rejected by the server.
- **Country** is fixed at `Philippines` and shown in that same line.
- **Age** was a read-only input; it is now a one-line note under the birthdate.

Other deliberate choices:

- **Back and Next are pinned below the scroll area.** On a 504 × 804 browser
  window the first step's six fields push "Next" past the fold; a wizard whose
  only forward button must be scrolled into view invites people to stop where
  the fields end. `ResponsiveAuthCard` takes an optional `footer`, which is
  outside the scroll view on both the mobile and the desktop layout.
- **Back never clears a value**, and the header always says "Step N of 6".
- **The reason for a rejection is shown on the step that owns the field.** A
  server 422 moves the form back to the earliest offending step instead of
  leaving the resident on the review screen with no visible error.
- **Birthdate** opens a calendar, but typing `YYYY-MM-DD` still works.
- **Household Size stays** even though no feature reads it yet: it is the
  documented optional field, and the handout's validation matrix needs one.
- **The honeypot** (`website`) is still rendered offstage on every step.

## 18. Who owns the ID Number

The handout's ID Number (`xxxx-xxxx`, unique) is modelled on a student number:
the registrar assigns it before you ever log in. A barangay has no equivalent.
Residents in the Philippines carry PhilSys or another government ID; there is
no national 8-digit barangay number, and most barangays issue no ID card at
all. The first version of this form therefore asked the resident to invent four
random digits, a hyphen and four more — a value nobody could ever quote at the
counter, and one that made a verification field look like a puzzle.

The column, the format rule and the unique index are unchanged. Only the source
of the value moved:

* a new resident leaves "I already have a barangay number" unticked and the app
  issues the next `YYYY-NNNN` on registration, the same shape as the seeded
  `2023-0101` records (the year plus the next line in the logbook). The number
  is returned with the OTP challenge and shown on the verification screen;
* a resident who registered at the hall ticks the box and types the number they
  were given, which keeps the duplicate-ID error reachable in the demo.

The server still validates the format and the uniqueness on both paths, so the
rubric behaviour — required field, exact message, duplicate check — is intact.
Only "who invents the number" changed, from the resident to the barangay.

A race between two simultaneous registrations is caught by the unique index:
the loser gets a 409 asking them to submit again rather than a duplicate row.
