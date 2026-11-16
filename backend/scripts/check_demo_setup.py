"""Verify the demo-day credentials before you trust them.

    cd backend

    # 1. Show what is configured (never prints a secret)
    python scripts/check_demo_setup.py

    # 2. Send one real email and confirm Gmail accepted it
    python scripts/check_demo_setup.py --mail-to you@gmail.com

    # 3. Ask Google whether the reCAPTCHA secret key is valid
    python scripts/check_demo_setup.py --captcha

Step 3 works without a browser: Google answers `invalid-input-response` when
the secret key is good but the token is fake, and `invalid-input-secret` when
the secret key itself is wrong. This script only ever sends a dummy token, so
it proves the key without proving the widget — which is what step 2 of the
demo does.
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

BACKEND = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(BACKEND))

from dotenv import load_dotenv  # noqa: E402

load_dotenv(BACKEND / ".env")

import httpx  # noqa: E402

from config import it107_enforce, recaptcha_settings, smtp_settings  # noqa: E402
from services.mailer import send_mail  # noqa: E402


def show() -> int:
    mail = smtp_settings()
    captcha = recaptcha_settings()
    problems: list[str] = []

    print("== Security switch ==")
    print(f"IT107_ENFORCE : {it107_enforce()}")
    if not it107_enforce():
        problems.append("IT107_ENFORCE is off; set it to 1 for the demo.")

    print()
    print("== Email ==")
    if mail["dev_mode"]:
        print("mode          : DEV (messages go to backend/logs/mail.log)")
        print("                set MAIL_DEV_MODE=0 for real delivery")
    else:
        print("mode          : SMTP")
        print(f"host          : {mail['host']}:{mail['port']}")
        print(f"username      : {mail['username'] or '(empty)'}")
        print(f"from          : {mail['from_address'] or '(empty)'}")
        print(f"TLS / SSL     : {mail['use_tls']} / {mail['use_ssl']}")
        print(f"password      : {'set, ' + str(len(mail['password'].replace(' ', ''))) + ' chars' if mail['password'] else 'EMPTY'}")
        if not mail["host"]:
            problems.append("MAIL_DEV_MODE=0 but SMTP_HOST is empty.")
        if not mail["username"]:
            problems.append("MAIL_DEV_MODE=0 but SMTP_USERNAME is empty.")
        length = len(mail["password"].replace(" ", ""))
        if length != 16:
            problems.append(
                f"SMTP_PASSWORD is {length} characters; a Gmail App Password "
                "is exactly 16."
            )

    print()
    print("== CAPTCHA ==")
    print(f"enabled       : {captcha['enabled']}")
    print(f"site key      : {captcha['site_key'] or '(empty)'}")
    print(f"secret key    : {'set, ' + str(len(captcha['secret_key'])) + ' chars' if captcha['secret_key'] else 'EMPTY'}")
    if captcha["enabled"]:
        if not captcha["site_key"]:
            problems.append("RECAPTCHA_ENABLED=1 but RECAPTCHA_SITE_KEY is empty.")
        if not captcha["secret_key"]:
            problems.append("RECAPTCHA_ENABLED=1 but RECAPTCHA_SECRET_KEY is empty.")
    else:
        print("                the app shows the dev checkbox on purpose")

    print()
    if problems:
        print("Problems:")
        for problem in problems:
            print(f"  - {problem}")
        return 1
    print("Configuration looks consistent.")
    return 0


def mail_test(to_address: str) -> int:
    settings = smtp_settings()
    if settings["dev_mode"]:
        print(
            "MAIL_DEV_MODE=1, so nothing will leave the machine. Writing to "
            "backend/logs/mail.log instead.\n"
        )
    print(f"Sending a test message to {to_address} ...")
    ok = send_mail(
        to_address,
        "[BarangayFlow] Test email",
        "This is a delivery test from BarangayFlow.\n\n"
        "If you can read this, OTPs and security alerts will reach you.\n",
    )
    if not ok:
        print()
        print("FAILED. Common causes:")
        print("  - the App Password has spaces or was revoked")
        print("  - 2-Step Verification is off, so App Passwords do not exist")
        print("  - the network blocks outbound port 587")
        print("Full error: backend/logs/it107_errors.log or the uvicorn console")
        return 1
    print()
    print("Accepted by the mail server. Check the inbox and the spam folder.")
    return 0


def captcha_test() -> int:
    settings = recaptcha_settings()
    if not settings["enabled"]:
        print("RECAPTCHA_ENABLED=0; nothing to verify.")
        return 0
    if not settings["secret_key"]:
        print("RECAPTCHA_SECRET_KEY is empty.")
        return 1
    try:
        response = httpx.post(
            settings["verify_url"],
            data={
                "secret": settings["secret_key"],
                # A deliberately invalid token. Google still validates the
                # secret key before rejecting the token.
                "response": "barangayflow-key-check",
            },
            timeout=20,
        )
    except Exception as error:
        print(f"Could not reach Google: {error}")
        return 1

    body = response.json()
    codes = body.get("error-codes", [])
    print(f"Google answered: success={body.get('success')} errors={codes}")
    if "invalid-input-secret" in codes or "missing-input-secret" in codes:
        print()
        print("WRONG SECRET KEY. Copy it again from the reCAPTCHA admin console.")
        return 1
    if "invalid-input-response" in codes:
        print()
        print("Secret key is VALID. (The token was fake on purpose.)")
        return 0
    print()
    print("Unexpected answer; open the reCAPTCHA admin console and compare keys.")
    return 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mail-to", help="send a real test email to this address")
    parser.add_argument("--captcha", action="store_true", help="validate the reCAPTCHA secret")
    args = parser.parse_args()

    status = show()
    if args.mail_to:
        print()
        status = mail_test(args.mail_to) or status
    if args.captcha:
        print()
        status = captcha_test() or status
    return status


if __name__ == "__main__":
    sys.exit(main())
