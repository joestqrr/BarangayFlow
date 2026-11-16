"""Outbound email for OTPs and security alerts.

The handout asks for PHPMailer + SMTP. This project is Python, so the
equivalent is the standard-library ``smtplib`` with the same SMTP account
settings. Set ``SMTP_HOST``/``SMTP_PORT``/``SMTP_USERNAME``/``SMTP_PASSWORD``
in ``.env`` (for Gmail, an App Password — never the normal password).

If SMTP is not configured, development mode writes the complete message to
``backend/logs/mail.log`` and prints it, so the OTP flow can be exercised
without a mailbox. Demo mode must use real SMTP; the app reports its mode on
startup.
"""

from __future__ import annotations

import logging
import smtplib
import ssl
from datetime import datetime
from email.message import EmailMessage
from pathlib import Path

from config import smtp_settings

log = logging.getLogger("it107.mail")

LOG_DIR = Path(__file__).resolve().parents[1] / "logs"


def _append_dev_mail(message: EmailMessage) -> None:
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
    """Send one plain-text email. Returns True when it left the process."""
    settings = smtp_settings()
    message = EmailMessage()
    message["From"] = settings["from_address"] or "no-reply@barangayflow.local"
    message["To"] = to_address
    message["Subject"] = subject
    message.set_content(body)

    if settings["dev_mode"] or not settings["host"]:
        _append_dev_mail(message)
        print(f"[mail:dev] To: {to_address} | {subject}\n{body}\n")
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
