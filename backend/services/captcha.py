"""Google reCAPTCHA v2 server verification (section 7).

A token that was only checked in JavaScript is worth nothing. Every token is
posted to Google's ``siteverify`` endpoint from the server, together with the
secret key. The secret never appears in the client.

When ``RECAPTCHA_ENABLED=0`` (tests and offline development), the literal
token ``dev`` is accepted. The demo environment must leave it enabled.
"""

from __future__ import annotations

import logging

import httpx

from config import recaptcha_settings

log = logging.getLogger("it107.captcha")


def verify_captcha(token: str | None, remote_ip: str | None = None) -> tuple[bool, str]:
    settings = recaptcha_settings()
    if not settings["enabled"]:
        return True, ""

    if not token:
        return False, "Please complete the CAPTCHA."

    secret = settings["secret_key"]
    if not secret:
        # Fail closed: a missing key is a configuration error, not a pass.
        log.error("RECAPTCHA_SECRET_KEY is unset while reCAPTCHA is enabled.")
        return False, "CAPTCHA is not configured. Contact the administrator."

    try:
        response = httpx.post(
            settings["verify_url"],
            data={
                "secret": secret,
                "response": token,
                "remoteip": remote_ip or "",
            },
            timeout=10,
        )
        payload = response.json()
    except Exception:
        log.exception("reCAPTCHA verification request failed.")
        return False, "Could not verify the CAPTCHA. Try again."

    if payload.get("success") is True:
        return True, ""
    return False, "CAPTCHA verification failed. Please try again."
