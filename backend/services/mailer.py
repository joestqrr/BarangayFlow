"""Outbound email for OTPs and security alerts.

The handout asks for PHPMailer + SMTP. This project is Python, so the
equivalent is the standard-library ``smtplib`` with the same SMTP account
settings. Set ``SMTP_HOST``/``SMTP_PORT``/``SMTP_USERNAME``/``SMTP_PASSWORD``
in ``.env`` (for Gmail, an App Password — never the normal password).

Delivery rules
--------------
* ``MAIL_DEV_MODE=1`` (or no ``SMTP_HOST``): nothing leaves the machine. The
  whole message goes to ``backend/logs/mail.log`` and the console.
* Deliverable address: the message is handed to SMTP **and** a copy is kept
  in ``backend/logs/mail.log`` (``MAIL_LOG_COPY``, on outside production), so
  a code is never lost to a typo or a bounce.
* Reserved or invented domains (``example.com``, ``*.test``, ``localhost``,
  ...): SMTP is skipped entirely and the message is written to the log, so
  test accounts with fake addresses still receive a usable code.

Demo mode must use real SMTP; the app reports its mode on startup.
"""

from __future__ import annotations

import logging
import smtplib
import ssl
from datetime import datetime
from email.message import EmailMessage
from pathlib import Path

from config import mail_fallback_on_failure, mail_log_copy, smtp_settings

log = logging.getLogger("it107.mail")

LOG_DIR = Path(__file__).resolve().parents[1] / "logs"

#: Domains reserved by RFC 2606 / RFC 6761. Mail sent here can never reach a
#: human: the DNS entries exist precisely to be undeliverable.
RESERVED_DOMAINS = frozenset(
    {
        "example.com",
        "example.net",
        "example.org",
        "example",
        "test",
        "invalid",
        "localhost",
        "local",
    }
)


def address_domain(address: str) -> str:
    """Return the lower-case domain part of an address, or ``""``."""
    text = (address or "").strip()
    if "@" not in text:
        return ""
    return text.rsplit("@", 1)[1].strip(" .<>").lower()


def is_deliverable_address(address: str) -> bool:
    """False for addresses that can never receive mail.

    Deliberately offline — no DNS lookup — so it is instant and works with no
    network. Anything that looks real returns True and is handed to SMTP,
    which stays the authority on whether the mailbox actually exists.
    """
    domain = address_domain(address)
    if not domain or "." not in domain:
        return False
    for reserved in RESERVED_DOMAINS:
        if domain == reserved or domain.endswith("." + reserved):
            return False
    return True


def _append_log_copy(message: EmailMessage) -> None:
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    path = LOG_DIR / "mail.log"
    with path.open("a", encoding="utf-8") as handle:
        handle.write("=" * 72 + "\n")
        handle.write(f"Date: {datetime.now().isoformat(timespec='seconds')}\n")
        handle.write(f"To: {message['To']}\n")
        handle.write(f"Subject: {message['Subject']}\n\n")
        handle.write(message.get_content())
        handle.write("\n")


def send_mail(to_address: str, subject: str, body: str) -> bool:
    """Send one plain-text email. Returns True when the caller may continue."""
    settings = smtp_settings()
    message = EmailMessage()
    message["From"] = settings["from_address"] or "no-reply@barangayflow.local"
    message["To"] = to_address
    message["Subject"] = subject
    message.set_content(body)

    dev_mode = settings["dev_mode"] or not settings["host"]
    deliverable = is_deliverable_address(to_address)

    if dev_mode or not deliverable or mail_log_copy():
        _append_log_copy(message)

    if dev_mode:
        print(f"[mail:dev] To: {to_address} | {subject}\n{body}\n")
        return True

    if not deliverable:
        print(
            f"[mail:log-only] To: {to_address} | {subject}\n"
            "  Domain cannot receive mail; code kept in backend/logs/mail.log\n"
        )
        return True

    try:
        context = ssl.create_default_context()
        if settings["use_ssl"]:
            with smtplib.SMTP_SSL(
                settings["host"], settings["port"], context=context, timeout=20
            ) as server:
                if settings["username"]:
                    server.login(settings["username"], settings["password"])
                server.send_message(message)
        else:
            with smtplib.SMTP(settings["host"], settings["port"], timeout=20) as server:
                server.ehlo()
                if settings["use_tls"]:
                    server.starttls(context=context)
                    server.ehlo()
                if settings["username"]:
                    server.login(settings["username"], settings["password"])
                server.send_message(message)
        return True
    except Exception:
        # Never leak SMTP details to the browser; the caller shows a generic
        # "we could not send the code" and the real error goes to the log.
        log.exception("SMTP delivery failed for %s", to_address)
        if mail_fallback_on_failure():
            print(
                f"[mail:fallback] SMTP failed for {to_address}; "
                "message kept in backend/logs/mail.log\n"
            )
            return True
        return False


def send_otp(to_address: str, code: str, purpose: str, expires_minutes: int) -> bool:
    labels = {
        "register": "Verify your account",
        "login": "Your log-in code",
        "reset": "Password reset code",
    }
    subject = f"[BarangayFlow] {labels.get(purpose, 'Your code')}"
    body = (
        f"Your BarangayFlow code is: {code}\n\n"
        f"This code expires in {expires_minutes} minutes.\n\n"
        "If you did not request this code, ignore this email and consider "
        "changing your password.\n"
    )
    return send_mail(to_address, subject, body)


def send_security_alert(
    to_address: str,
    event: str,
    failed_attempts: int,
    when_ph: str,
    ip_address: str,
    user_agent: str,
) -> bool:
    subject = "[BarangayFlow] Security alert: " + event
    body = (
        f"{event} on your BarangayFlow account.\n\n"
        f"Failed attempts: {failed_attempts}\n"
        f"Date and time (Philippine time): {when_ph}\n"
        f"IP address: {ip_address}\n"
        f"Browser or device: {user_agent[:300]}\n\n"
        "If this was not you, reset your password now from the Forgot "
        "Password page.\n\n"
        "This message never contains your password.\n"
    )
    return send_mail(to_address, subject, body)
