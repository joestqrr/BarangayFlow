"""AES-256-GCM encryption for sensitive system fields (protection 13).

Hashing is one-way and is used for passwords, answers and OTPs. A value the
owner must read again — the Government ID Number in BarangayFlow — is
encrypted instead. The key lives in the environment (``FIELD_ENCRYPTION_KEY``)
and never in the database or Git.
"""

from __future__ import annotations

import base64
import hashlib
import logging
import os

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from config import Config, field_encryption_key

log = logging.getLogger("it107.crypto")

_PREFIX = "v1:"
_NONCE_BYTES = 12


def _decode_key(raw: str) -> bytes | None:
    try:
        padded = raw + "=" * (-len(raw) % 4)
        decoded = base64.urlsafe_b64decode(padded)
        if len(decoded) == 32:
            return decoded
    except Exception:
        pass
    return None


def _key() -> bytes:
    raw = field_encryption_key()
    if raw:
        decoded = _decode_key(raw)
        if decoded is not None:
            return decoded
        # A passphrase is accepted in development; it is stretched to 32 bytes.
        log.warning(
            "FIELD_ENCRYPTION_KEY is not a 32-byte base64 value; deriving a key."
        )
        return hashlib.sha256(raw.encode("utf-8")).digest()
    log.warning(
        "FIELD_ENCRYPTION_KEY is unset; deriving a development key from "
        "SECRET_KEY. Set a real key before the demo."
    )
    return hashlib.sha256((Config.SECRET_KEY or "dev-only").encode("utf-8")).digest()


def encrypt_field(plaintext: str | None) -> str | None:
    if plaintext is None or plaintext == "":
        return None
    nonce = os.urandom(_NONCE_BYTES)
    ciphertext = AESGCM(_key()).encrypt(nonce, str(plaintext).encode("utf-8"), None)
    return _PREFIX + base64.urlsafe_b64encode(nonce + ciphertext).decode("ascii")


def decrypt_field(token: str | None) -> str | None:
    if not token:
        return None
    if not token.startswith(_PREFIX):
        # A value written before encryption was enabled. Never crash a profile
        # page over legacy data; the migration/backfill decides what to do.
        return token
    try:
        blob = base64.urlsafe_b64decode(token[len(_PREFIX) :])
    except Exception:
        return None
    nonce, ciphertext = blob[:_NONCE_BYTES], blob[_NONCE_BYTES:]
    try:
        return AESGCM(_key()).decrypt(nonce, ciphertext, None).decode("utf-8")
    except Exception:
        log.error("Could not decrypt an encrypted field; key changed?")
        return None


def last_four(value: str | None) -> str | None:
    if not value:
        return None
    digits = "".join(ch for ch in value if ch.isdigit())
    return digits[-4:] if len(digits) >= 4 else None
