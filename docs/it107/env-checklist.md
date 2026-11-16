# Environment Checklist (do this once)

> **Prefer the guided version:** [`demo-day-setup.md`](demo-day-setup.md)
> walks through Gmail, reCAPTCHA and the demo inboxes click by click and uses
> two helper scripts instead of hand-editing `.env`:
>
> ```powershell
> cd backend
> python scripts/setup_demo_env.py --interactive
> python scripts/check_demo_setup.py --mail-to you@gmail.com
> python scripts/check_demo_setup.py --captcha
> ```

`backend/config.py` reads these values from `.env`. The file is gitignored;
never commit it. `.env.example` contains only placeholders.

```powershell
cd backend
copy ..\.env.example .env
```

## 1. Generate two real secrets

```powershell
python -c "import secrets; print(secrets.token_urlsafe(48))"
python -c "import os,base64; print(base64.urlsafe_b64encode(os.urandom(32)).decode())"
```

- First line → `JWT_SECRET_KEY` (32+ bytes).
- Second line → `FIELD_ENCRYPTION_KEY` (exactly 32 bytes, base64).
- Also set `SECRET_KEY` to another long random value.

Do not change `FIELD_ENCRYPTION_KEY` after real Government ID Numbers are
stored; old ciphertext would become unreadable.

## 2. Gmail SMTP

1. Turn on **2-Step Verification** on the Google account.
2. Google Account → Security → **App passwords** → create one for “Mail”.
3. Fill in:

```dotenv
SMTP_HOST=smtp.gmail.com
SMTP_PORT=587
SMTP_USERNAME=your.address@gmail.com
SMTP_PASSWORD=the-16-character-app-password
SMTP_FROM=your.address@gmail.com
SMTP_USE_TLS=1
SMTP_USE_SSL=0
MAIL_DEV_MODE=0
```

The normal Gmail password will not work. If the lab network blocks SMTP, set
`MAIL_DEV_MODE=1` and read the code from `backend/logs/mail.log`, but the
handout expects a real inbox on demo day.

## 3. Google reCAPTCHA v2

1. Open the reCAPTCHA admin console.
2. Create a **reCAPTCHA v2 “I'm not a robot”** site.
3. Add `localhost` and the demo host to the allowed domains.
4. Fill in:

```dotenv
RECAPTCHA_ENABLED=1
RECAPTCHA_SITE_KEY=the-public-site-key
RECAPTCHA_SECRET_KEY=the-private-secret-key
```

The secret key is used only by the server. The Flutter web app embeds the
public site key through `/api/secure/captcha`.

## 4. Demo inboxes

Set the three accounts used in the live demo. OTPs and lockout alerts go to
these addresses.

```dotenv
DEMO_ADMIN_EMAIL=your.admin.inbox@gmail.com
DEMO_RESIDENT1_EMAIL=your.resident1.inbox@gmail.com
DEMO_RESIDENT2_EMAIL=your.resident2.inbox@gmail.com
```

Then reseed so the seeded rows use the new addresses:

```powershell
python -m seed
```

## 5. The security switch

```dotenv
IT107_ENFORCE=1
SYSTEM_NAME=BarangayFlow
```

`IT107_ENFORCE=0` is only for the original product test suite. The demo must
be `1`, otherwise the legacy email + password endpoints are exposed.

## 6. Verify without printing secrets

```powershell
python -c "from config import it107_enforce, smtp_settings, recaptcha_settings; s=smtp_settings(); r=recaptcha_settings(); print('IT107', it107_enforce()); print('mail', 'dev' if s['dev_mode'] else s['host']); print('captcha', r['enabled'], bool(r['site_key']), bool(r['secret_key']))"
git check-ignore -v .env
```

Expected: `IT107 True`, `mail smtp.gmail.com`, `captcha True True True`, and a
`.gitignore` line for `.env`.

## 7. Final demo run

```powershell
cd backend
python -m alembic upgrade head
python -m seed
uvicorn app:app --host 0.0.0.0 --port 5000
```

```powershell
# another terminal, repo root
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:5000
```

Follow `docs/it107/demo-script.md`.

## 8. PostgreSQL (this is the authoritative database)

The local machine already runs PostgreSQL 18 as the Windows service
`postgresql-x64-18` on port 5432, and the database `barangayflow` is migrated
to the IT 107 revision and seeded.

```dotenv
DATABASE_URL=postgresql+psycopg2://USER:PASSWORD@127.0.0.1:5432/barangayflow
```

The `+psycopg2` part matters: SQLAlchemy needs the driver name, and `psycopg2`
is already in `requirements.txt`.

```powershell
cd backend
python -m alembic current        # expect e5a1c7d20f93 (head)
python -m alembic upgrade head
python -m seed
```

`psql`, `pg_dump` and `createdb` are not on PATH. Use the full path:

```powershell
$bin = "C:\Program Files\PostgreSQL\18\bin"
& "$bin\pg_dump.exe" -h 127.0.0.1 -U postgres --no-owner --no-privileges barangayflow > ..\docs\it107\schema.pg.sql
```

To go back to the portable SQLite dev file, set `DATABASE_URL=` empty. Both
paths are supported; `schema.sql` is the SQLite dump and `schema.pg.sql` is the
PostgreSQL one.
