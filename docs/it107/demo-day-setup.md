# Demo-Day Setup — the three things only you can do

Everything else is already built. These three items need your Google account,
so nobody else can do them for you.

Total time: about 20 minutes.

Run every command from the `backend` folder:

```powershell
cd "C:\Users\Asus\Desktop\RADJ SCHOOL\barangay_flow\backend"
```

Two helper scripts do the file editing for you:

| Script | What it does |
|---|---|
| `python scripts/setup_demo_env.py` | writes the values into `backend/.env` |
| `python scripts/check_demo_setup.py` | proves the values work, without printing secrets |

---

## Task 1 — Gmail App Password

A normal Gmail password will **not** work. Google only allows SMTP through a
16-character App Password, and App Passwords only exist after 2-Step
Verification is on.

### 1.1 Turn on 2-Step Verification

1. Open <https://myaccount.google.com/security>.
2. Find **How you sign in to Google** → **2-Step Verification**.
3. Click it, then **Get started**, and finish the phone prompt.

If it already says "2-Step Verification: On", skip to 1.2.

### 1.2 Create the App Password

1. Open <https://myaccount.google.com/apppasswords>.
   (If the page is missing, 2-Step Verification is not on, or your account is
   a school/company Workspace account where the admin disabled App Passwords.
   In that case use a personal `@gmail.com` account.)
2. Type an app name: `BarangayFlow`.
3. Click **Create**.
4. Google shows four groups of four letters, e.g. `abcd efgh ijkl mnop`.
5. Copy it now — it is shown once. Spaces do not matter; the script removes
   them.

### 1.3 Write it into `.env`

```powershell
python scripts/setup_demo_env.py --interactive
```

It asks for:

- **Gmail address** — the account that sends the mail.
- **Gmail App Password** — paste the 16 characters. Input is hidden.
- **reCAPTCHA site key** and **secret key** — from Task 2. You can press Enter
  and fill them in later by re-running the command.
- **Admin inbox**, **Resident 1 inbox**, **Resident 2 inbox** — from Task 3.
  Press Enter to reuse the Gmail address for all three.

Or, if you prefer one line:

```powershell
python scripts/setup_demo_env.py --smtp-user you@gmail.com --smtp-password "abcd efgh ijkl mnop"
```

### 1.4 Prove delivery works

```powershell
python scripts/check_demo_setup.py --mail-to you@gmail.com
```

Expected: `Accepted by the mail server.` then the message appears in your
inbox within a minute.

- Nothing arrives? Check the spam folder, then read the error in
  `logs\it107_errors.log`.
- `535 5.7.8 Username and Password not accepted` → the App Password is wrong
  or was revoked. Create a new one.
- Timeout on port 587 → the network blocks SMTP. Try a phone hotspot, or set
  `MAIL_DEV_MODE=1` for that session and read codes from `logs\mail.log`.

---

## Task 2 — reCAPTCHA v2 keys

The app uses the **v2 checkbox** ("I'm not a robot"). A v3 site will not work.

### 2.1 Create the site

1. Open <https://www.google.com/recaptcha/admin/create>.
2. **Label:** `BarangayFlow`.
3. **reCAPTCHA type:** choose **v2** → **"I'm not a robot" Checkbox**.
4. **Domains:** add `localhost`.
   - Also add the exact host you will demo on. If it is a tunnel or another
     machine, add that domain now; you can edit the site later.
   - A bare IP address is not a valid domain for v2. Demo on
     `http://localhost:8080`.
5. Accept the terms → **Submit**.
6. The next page shows two keys:
   - **Site key** (public, starts with `6Lc`)
   - **Secret key** (private)

### 2.2 Write them into `.env`

```powershell
python scripts/setup_demo_env.py --recaptcha-site "6Lc...site..." --recaptcha-secret "6Lc...secret..."
```

This also sets `RECAPTCHA_ENABLED=1`.

### 2.3 Prove the secret key is valid

```powershell
python scripts/check_demo_setup.py --captcha
```

Expected:

```
Google answered: success=False errors=['invalid-input-response']
Secret key is VALID. (The token was fake on purpose.)
```

`invalid-input-response` means the key is good and only the fake token was
rejected. `invalid-input-secret` means the secret key is wrong — copy it again.

The actual checkbox is proven later, in the browser.

---

## Task 3 — Real demo inboxes

`example.com` cannot receive mail, so the three seeded accounts would get no
OTP.

### 3.1 Pick the addresses

You need three addresses you can open during the demo. Cheapest options:

- One Gmail account plus aliases: `you+admin@gmail.com`, `you+r1@gmail.com`,
  `you+r2@gmail.com`. Gmail delivers all three to `you@gmail.com`.
- Or three separate accounts.

### 3.2 Write them into `.env`

```powershell
python scripts/setup_demo_env.py --demo-admin you+admin@gmail.com --demo-resident1 you+r1@gmail.com --demo-resident2 you+r2@gmail.com
```

### 3.3 Reseed so the database uses them

```powershell
python -m seed
```

The seed re-keys the existing demo rows by username, so you get updated
addresses, not duplicate accounts. Usernames and passwords do not change.

### 3.4 Restart the backend

`uvicorn` reads `.env` once at startup, so stop and start it:

```powershell
# stop the old process (the PID is printed by the start command)
Stop-Process -Id (Get-Content .backend.pid) -ErrorAction SilentlyContinue

python -m uvicorn app:app --host 0.0.0.0 --port 5000
```

Start it in its own terminal window and leave it running. Update the saved PID:

```powershell
# in a second terminal, if you want the PID file to stay accurate
(Get-Process python | Sort-Object StartTime | Select-Object -Last 1).Id | Set-Content .backend.pid
```

The Flutter web app does **not** need rebuilding; it only talks to
`http://localhost:5000`.

---

## Final gate — run this before the demo

```powershell
python scripts/setup_demo_env.py --check
python scripts/check_demo_setup.py
```

Both must end with **Ready** / **Configuration looks consistent**, and every
line under Email and CAPTCHA must show a real value.

Then click through once in the browser at <http://localhost:8080>:

| Check | Expected |
|---|---|
| Sign-in screen | real reCAPTCHA checkbox, not the dev checkbox |
| Sign in as `p9admin` / `Admin123!` | 6-digit code arrives at the admin inbox |
| Wrong password 3× | alerts arrive, 18-second countdown |
| Forgot Password | code arrives, `Successfully Change Password.` |
| Staff sidebar → Security | dashboard loads with the summary cards |

---

## Going back to offline mode

If the network blocks Gmail or you just want to keep coding:

```powershell
python scripts/setup_demo_env.py --dev
```

That restores `MAIL_DEV_MODE=1` and `RECAPTCHA_ENABLED=0`. Codes land in
`logs\mail.log`:

```powershell
Select-String -Path logs\mail.log -Pattern "Your BarangayFlow code is" | Select-Object -Last 1
```

Restart the backend after switching either way.

---

## Safety rules

- `.env` is gitignored. Never commit it, paste it into chat, or screenshot it.
- The App Password can send mail as you. Revoke it at
  <https://myaccount.google.com/apppasswords> when the demo is over.
- Do not change `FIELD_ENCRYPTION_KEY` once real Government ID Numbers exist;
  old ciphertext would become unreadable.
- The reCAPTCHA **secret** stays on the server. Only the site key is public.
