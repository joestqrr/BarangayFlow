"""Write the demo-day credentials into backend/.env without hand-editing.

Two ways to use it:

Interactive (asks for each value, hides the App Password):

    cd backend
    python scripts/setup_demo_env.py --interactive

Non-interactive (one line, useful when you already have the values):

    python scripts/setup_demo_env.py ^
        --smtp-user you@gmail.com ^
        --smtp-password "abcd efgh ijkl mnop" ^
        --recaptcha-site 6Lc... \
        --recaptcha-secret 6Lc... \
        --demo-admin you+admin@gmail.com ^
        --demo-resident1 you+r1@gmail.com ^
        --demo-resident2 you+r2@gmail.com

Check the result without printing any secret:

    python scripts/setup_demo_env.py --check

Revert to the offline dev mode (log file instead of Gmail, checkbox CAPTCHA):

    python scripts/setup_demo_env.py --dev
"""

from __future__ import annotations

import argparse
import getpass
import re
import sys
from pathlib import Path

ENV_PATH = Path(__file__).resolve().parents[1] / ".env"

# Keys this script owns. Everything else in .env is left byte-for-byte alone.
MANAGED = (
    "SMTP_HOST",
    "SMTP_PORT",
    "SMTP_USERNAME",
    "SMTP_PASSWORD",
    "SMTP_FROM",
    "SMTP_USE_TLS",
    "SMTP_USE_SSL",
    "MAIL_DEV_MODE",
    "RECAPTCHA_ENABLED",
    "RECAPTCHA_SITE_KEY",
    "RECAPTCHA_SECRET_KEY",
    "DEMO_ALERT_INBOX",
    "DEMO_ADMIN_EMAIL",
    "DEMO_RESIDENT1_EMAIL",
    "DEMO_RESIDENT2_EMAIL",
)

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$")


def read_env() -> str:
    if not ENV_PATH.exists():
        raise SystemExit(
            f"No .env at {ENV_PATH}.\n"
            "Create it first:  copy ..\\.env.example .env"
        )
    return ENV_PATH.read_text(encoding="utf-8")


def current(text: str) -> dict[str, str]:
    values: dict[str, str] = {}
    for line in text.splitlines():
        if "=" not in line or line.lstrip().startswith("#"):
            continue
        key, _, value = line.partition("=")
        values[key.strip()] = value
    return values


def write_env(text: str, updates: dict[str, str]) -> str:
    lines = text.splitlines()
    seen: set[str] = set()
    out: list[str] = []
    for line in lines:
        if "=" in line and not line.lstrip().startswith("#"):
            key = line.partition("=")[0].strip()
            if key in updates:
                out.append(f"{key}={updates[key]}")
                seen.add(key)
                continue
        out.append(line)
    missing = [key for key in updates if key not in seen]
    if missing:
        out.append("")
        out.append("# Added by scripts/setup_demo_env.py")
        for key in missing:
            out.append(f"{key}={updates[key]}")
    return "\n".join(out).rstrip() + "\n"


def normalise_password(value: str) -> str:
    """Google shows the App Password as four groups; spaces are not part of it."""
    return value.replace(" ", "").strip()


def ask(label: str, *, default: str = "", secret: bool = False) -> str:
    suffix = f" [{default}]" if default else ""
    if secret:
        typed = getpass.getpass(f"{label}{suffix}: ").strip()
    else:
        typed = input(f"{label}{suffix}: ").strip()
    return typed or default


def require_email(label: str, value: str) -> str:
    value = value.strip().lower()
    if not EMAIL_RE.match(value):
        raise SystemExit(f"{label} is not a valid email address: {value!r}")
    return value


def apply(updates: dict[str, str]) -> None:
    text = read_env()
    ENV_PATH.write_text(write_env(text, updates), encoding="utf-8", newline="\n")
    print(f"Updated {ENV_PATH}")
    for key in updates:
        if "PASSWORD" in key or "SECRET" in key:
            print(f"  {key}=<set, {len(updates[key])} chars>")
        else:
            print(f"  {key}={updates[key]}")


def interactive() -> dict[str, str]:
    print("Gmail SMTP — use an App Password, not your Google password.")
    user = require_email("Gmail address", ask("Gmail address"))
    password = normalise_password(
        ask("Gmail App Password (16 chars, input hidden)", secret=True)
    )
    if len(password) != 16:
        print(
            f"  note: that is {len(password)} characters; Google App Passwords "
            "are 16. Double-check it before the demo.",
        )

    print()
    print("Google reCAPTCHA v2 — Admin console → your site → Settings.")
    print("(Leave both blank to stay on the dev checkbox for now.)")
    site = ask("reCAPTCHA site key (public)").strip()
    secret = ask("reCAPTCHA secret key (private, input hidden)", secret=True).strip()
    if bool(site) != bool(secret):
        raise SystemExit(
            "Enter both reCAPTCHA keys, or neither. One key alone will not work."
        )

    print()
    print("Demo inboxes — must be addresses you can open.")
    admin = require_email("Admin inbox", ask("Admin inbox", default=user))
    resident1 = require_email(
        "Resident 1 inbox", ask("Resident 1 inbox", default=user)
    )
    resident2 = require_email(
        "Resident 2 inbox", ask("Resident 2 inbox", default=user)
    )

    updates = {
        "SMTP_HOST": "smtp.gmail.com",
        "SMTP_PORT": "587",
        "SMTP_USERNAME": user,
        "SMTP_PASSWORD": password,
        "SMTP_FROM": user,
        "SMTP_USE_TLS": "1",
        "SMTP_USE_SSL": "0",
        "MAIL_DEV_MODE": "0",
        "RECAPTCHA_ENABLED": "1" if (site and secret) else "0",
        "RECAPTCHA_SITE_KEY": site,
        "RECAPTCHA_SECRET_KEY": secret,
        "DEMO_ALERT_INBOX": admin,
        "DEMO_ADMIN_EMAIL": admin,
        "DEMO_RESIDENT1_EMAIL": resident1,
        "DEMO_RESIDENT2_EMAIL": resident2,
    }
    return updates


def dev_mode() -> dict[str, str]:
    return {
        "SMTP_HOST": "",
        "SMTP_PORT": "587",
        "SMTP_USERNAME": "",
        "SMTP_PASSWORD": "",
        "SMTP_FROM": "",
        "SMTP_USE_TLS": "1",
        "SMTP_USE_SSL": "0",
        "MAIL_DEV_MODE": "1",
        "RECAPTCHA_ENABLED": "0",
        "RECAPTCHA_SITE_KEY": "",
        "RECAPTCHA_SECRET_KEY": "",
    }


def check() -> int:
    values = current(read_env())
    problems: list[str] = []

    enforce = values.get("IT107_ENFORCE", "1").strip().lower()
    if enforce in ("0", "false", "no", "off"):
        problems.append("IT107_ENFORCE is off; the demo must have it on.")

    dev_mode_on = values.get("MAIL_DEV_MODE", "1").strip().lower() not in (
        "0",
        "false",
        "no",
        "off",
        "",
    )
    smtp_user = values.get("SMTP_USERNAME", "").strip()
    smtp_password = values.get("SMTP_PASSWORD", "").replace(" ", "").strip()
    if dev_mode_on:
        print("mail     : DEV MODE (codes go to backend/logs/mail.log)")
    else:
        print(f"mail     : {values.get('SMTP_HOST', '')} as {smtp_user or '(no user)'}")
        if not values.get("SMTP_HOST", "").strip():
            problems.append("MAIL_DEV_MODE=0 but SMTP_HOST is empty.")
        if not smtp_user:
            problems.append("MAIL_DEV_MODE=0 but SMTP_USERNAME is empty.")
        if len(smtp_password) != 16:
            problems.append(
                f"SMTP_PASSWORD is {len(smtp_password)} chars; a Gmail App "
                "Password is 16."
            )

    captcha_on = values.get("RECAPTCHA_ENABLED", "0").strip().lower() not in (
        "0",
        "false",
        "no",
        "off",
        "",
    )
    site = values.get("RECAPTCHA_SITE_KEY", "").strip()
    secret = values.get("RECAPTCHA_SECRET_KEY", "").strip()
    print(f"captcha  : {'on' if captcha_on else 'off (dev checkbox)'}")
    if captcha_on:
        if not site:
            problems.append("RECAPTCHA_ENABLED=1 but RECAPTCHA_SITE_KEY is empty.")
        if not secret:
            problems.append("RECAPTCHA_ENABLED=1 but RECAPTCHA_SECRET_KEY is empty.")

    for key in ("DEMO_ADMIN_EMAIL", "DEMO_RESIDENT1_EMAIL", "DEMO_RESIDENT2_EMAIL"):
        value = values.get(key, "").strip()
        print(f"{key:<22}: {value or '(empty)'}")
        if not value:
            problems.append(f"{key} is empty; OTPs would go nowhere.")
        elif value.endswith("@example.com") or value.endswith("@example.org"):
            note = f"  note: {value} is fictional and cannot receive mail."
            print(note)
            if not dev_mode_on:
                problems.append(
                    f"{key} is a fictional address but MAIL_DEV_MODE=0, so the "
                    "OTP would be sent nowhere."
                )

    encryption = values.get("FIELD_ENCRYPTION_KEY", "").strip()
    print(f"field key: {'set (' + str(len(encryption)) + ' chars)' if encryption else 'MISSING'}")
    if not encryption:
        problems.append("FIELD_ENCRYPTION_KEY is empty; Government IDs cannot be encrypted.")

    print()
    if problems:
        print("Not ready:")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    print("Ready for the demo.")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="validate .env only")
    parser.add_argument("--dev", action="store_true", help="revert to dev mail/CAPTCHA")
    parser.add_argument("--interactive", action="store_true", help="prompt for values")
    parser.add_argument("--smtp-user")
    parser.add_argument("--smtp-password")
    parser.add_argument("--recaptcha-site")
    parser.add_argument("--recaptcha-secret")
    parser.add_argument("--demo-admin")
    parser.add_argument("--demo-resident1")
    parser.add_argument("--demo-resident2")
    args = parser.parse_args()

    if args.check:
        return check()

    if args.dev:
        apply(dev_mode())
        return 0

    if args.interactive:
        apply(interactive())
        print()
        print("Next: python scripts/check_demo_setup.py")
        print("Then: python scripts/check_demo_setup.py --mail-to you@gmail.com")
        print("Then: python scripts/check_demo_setup.py --captcha")
        print("Then: python -m seed   (updates the demo inboxes)")
        print("Then: restart the backend so it reloads .env")
        return 0

    updates: dict[str, str] = {}
    if args.smtp_user:
        user = require_email("--smtp-user", args.smtp_user)
        if not args.smtp_password:
            raise SystemExit("--smtp-user needs --smtp-password too.")
        admin = args.demo_admin or user
        updates.update(
            {
                "SMTP_HOST": "smtp.gmail.com",
                "SMTP_PORT": "587",
                "SMTP_USERNAME": user,
                "SMTP_PASSWORD": normalise_password(args.smtp_password),
                "SMTP_FROM": user,
                "SMTP_USE_TLS": "1",
                "SMTP_USE_SSL": "0",
                "MAIL_DEV_MODE": "0",
                "DEMO_ALERT_INBOX": admin,
            }
        )
    if args.recaptcha_site or args.recaptcha_secret:
        if not (args.recaptcha_site and args.recaptcha_secret):
            raise SystemExit(
                "Pass both --recaptcha-site and --recaptcha-secret together."
            )
        updates.update(
            {
                "RECAPTCHA_ENABLED": "1",
                "RECAPTCHA_SITE_KEY": args.recaptcha_site.strip(),
                "RECAPTCHA_SECRET_KEY": args.recaptcha_secret.strip(),
            }
        )
    if args.demo_admin:
        updates["DEMO_ADMIN_EMAIL"] = require_email("--demo-admin", args.demo_admin)
    if args.demo_resident1:
        updates["DEMO_RESIDENT1_EMAIL"] = require_email(
            "--demo-resident1", args.demo_resident1
        )
    if args.demo_resident2:
        updates["DEMO_RESIDENT2_EMAIL"] = require_email(
            "--demo-resident2", args.demo_resident2
        )

    if not updates:
        parser.print_help()
        return 2

    # Only the keys named on the command line change. Everything else in .env
    # keeps whatever it already had, so a second run with just the demo inboxes
    # cannot wipe the Gmail or reCAPTCHA settings.
    apply(updates)
    print()
    print("Next: python scripts/check_demo_setup.py")
    print("Then: python scripts/check_demo_setup.py --mail-to you@gmail.com")
    print("Then: python scripts/check_demo_setup.py --captcha")
    print("Then: python -m seed")
    print("Then: restart the backend")
    return 0


if __name__ == "__main__":
    sys.exit(main())
