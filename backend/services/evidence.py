"""Phase D — private evidence storage (plan section 11.2).

Identity evidence never sits in the database and never sits under a static
root. The only way to read a file is an authenticated, permission-checked,
audited route (``GET /api/staff/verifications/{id}/evidence/{slot}``).

What this module is responsible for:

- **The declared MIME type is not trusted.** The first bytes must agree with it;
  a renamed executable is refused before anything is written.
- **Metadata is stripped** before the file lands on disk: JPEG APP1/EXIF and PNG
  ``eXIf`` chunks. PDF metadata is *not* rewritten — re-encoding a PDF without a
  dependency is not something this module should pretend to do, so it is
  documented in the Phase D record instead.
- **The stored name is derived from server ids**, never from the client's
  filename, so a path cannot be steered by the uploader.

Files are stored relative to :func:`private_root` so the tree can move between
environments without rewriting database rows.
"""

from __future__ import annotations

import os
import uuid

from config import Config

JPEG = "image/jpeg"
PNG = "image/png"
PDF = "application/pdf"

EXTENSIONS = {JPEG: ".jpg", PNG: ".png", PDF: ".pdf"}

#: Per-slot upload cap follows the global attachment cap (plan §8.5 keeps
#: evidence small); a slot cannot raise it.
DEFAULT_MAX_MB = 5


def private_root() -> str:
    """Where evidence lives. Defaults to ``backend/uploads/private``.

    ``uploads/`` has no static mount in this app (every attachment download is
    an authenticated route), and this subtree is never served directly.
    """
    configured = (getattr(Config, "VERIFICATION_UPLOAD_DIR", "") or "").strip()
    if configured:
        root = configured
    else:
        root = os.path.join(
            os.path.dirname(os.path.abspath(__file__)), "..", "uploads", "private"
        )
    root = os.path.abspath(root)
    os.makedirs(root, exist_ok=True)
    return root


def _verification_dir(barangay_id, verification_id) -> str:
    return os.path.join(
        private_root(), str(int(barangay_id)), "verifications", str(int(verification_id))
    )


def max_bytes() -> int:
    try:
        return int(getattr(Config, "MAX_UPLOAD_MB", DEFAULT_MAX_MB)) * 1024 * 1024
    except (TypeError, ValueError):  # pragma: no cover - config is validated elsewhere
        return DEFAULT_MAX_MB * 1024 * 1024


# --------------------------------------------------------------------------
# content checks (no third-party dependency)
# --------------------------------------------------------------------------

def sniff_mime(data: bytes):
    """The real type from the first bytes, or ``None`` when unrecognized."""
    if data.startswith(b"\xff\xd8\xff"):
        return JPEG
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return PNG
    if data[:4] == b"%PDF":
        return PDF
    return None


def strip_metadata(data: bytes, mime: str) -> bytes:
    """Remove EXIF/ancillary metadata before writing.

    JPEG: drops APP1 segments carrying ``Exif\\0\\0``. PNG: drops ``eXIf``
    chunks. Anything malformed is returned untouched rather than half-rewritten —
    a corrupt file is a validation problem, not a storage problem.
    """
    if mime == JPEG:
        return _strip_jpeg_exif(data)
    if mime == PNG:
        return _strip_png_exif(data)
    return data


def _strip_jpeg_exif(data: bytes) -> bytes:
    if not data.startswith(b"\xff\xd8"):
        return data
    out = bytearray(b"\xff\xd8")
    i = 2
    length_total = len(data)
    while i + 4 <= length_total:
        if data[i] != 0xFF:
            return data  # not a marker where one must be: leave it alone
        marker = data[i + 1]
        if marker == 0xDA:  # start of scan — copy the rest verbatim
            out += data[i:]
            return bytes(out)
        if marker in (0xD8, 0xD9) or 0xD0 <= marker <= 0xD7:
            out += data[i : i + 2]
            i += 2
            continue
        segment_length = int.from_bytes(data[i + 2 : i + 4], "big")
        end = i + 2 + segment_length
        if segment_length < 2 or end > length_total:
            return data
        segment = data[i:end]
        is_exif = marker == 0xE1 and segment[4:10] == b"Exif\x00\x00"
        if not is_exif:
            out += segment
        i = end
    return bytes(out)


def _strip_png_exif(data: bytes) -> bytes:
    if not data.startswith(b"\x89PNG\r\n\x1a\n"):
        return data
    out = bytearray(data[:8])
    i = 8
    while i + 8 <= len(data):
        chunk_length = int.from_bytes(data[i : i + 4], "big")
        chunk_type = data[i + 4 : i + 8]
        end = i + 8 + chunk_length + 4  # data + CRC
        if end > len(data):
            return data
        if chunk_type != b"eXIf":
            out += data[i:end]
        i = end
        if chunk_type == b"IEND":
            break
    return bytes(out)


# --------------------------------------------------------------------------
# write / read / delete
# --------------------------------------------------------------------------

async def save_evidence(file, barangay_id, verification_id, slot_key):
    """Store one evidence file. Returns ``(relative_path, error)``.

    ``error`` is a ``(message, http_status[, errors])`` tuple like the rest of
    the service layer.
    """
    if file is None or not getattr(file, "filename", ""):
        return None, ("No file provided.", 422)

    raw = await file.read()
    if not raw:
        return None, ("Empty file.", 422)

    declared = (getattr(file, "content_type", "") or "").split(";")[0].strip().lower()
    actual = sniff_mime(raw)
    if actual is None:
        return None, ("Only JPG, PNG, or PDF files are accepted.", 422)
    if declared and declared != actual:
        return None, (
            "That file is not the type it claims to be.",
            422,
            {slot_key: "The file content does not match its extension."},
        )

    limit = max_bytes()
    if len(raw) > limit:
        mb = max(limit // (1024 * 1024), 1)
        return None, (f"File exceeds the {mb} MB limit.", 413, {slot_key: f"Maximum size is {mb} MB."})

    cleaned = strip_metadata(raw, actual)
    directory = _verification_dir(barangay_id, verification_id)
    os.makedirs(directory, exist_ok=True)
    name = f"{slot_key}-{uuid.uuid4().hex}{EXTENSIONS[actual]}"
    with open(os.path.join(directory, name), "wb") as handle:
        handle.write(cleaned)

    relative = os.path.relpath(os.path.join(directory, name), private_root())
    return relative.replace("\\", "/"), None


def absolute_path(relative: str):
    """Resolve a stored path, refusing anything outside the private root."""
    if not relative:
        return None
    root = private_root()
    candidate = os.path.realpath(os.path.join(root, relative))
    if not candidate.startswith(os.path.realpath(root) + os.sep):
        return None
    return candidate


def purge(relatives) -> int:
    """Best-effort deletion of stored evidence; returns the number removed.

    Used by the optional retention command and by a failed submission that
    already wrote some slots. Never raises: a missing file is not an error.
    """
    removed = 0
    for relative in relatives or []:
        path = absolute_path(relative)
        if path is None:
            continue
        try:
            os.remove(path)
            removed += 1
        except OSError:
            continue
    return removed