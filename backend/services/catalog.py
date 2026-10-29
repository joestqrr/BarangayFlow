"""Dynamic document services (plan sections 5.3, 5.4, 6.1-6.4).

This module owns three things, in one place so the rules cannot drift:

1. **Schema format and validation** (:func:`validate_schema`,
   :func:`validate_form_data`). The backend is authoritative; the Flutter
   client validates only for UX.
2. **Version lifecycle** (:func:`save_draft`, :func:`publish_draft`,
   :func:`draft_of`). A published version is immutable — editing always
   creates a new draft, and publishing retires the previous published row in
   the same transaction.
3. **Terms snapshots** (:func:`build_snapshot`, :func:`request_requirements`).
   A request freezes what the resident saw, so later publishes never rewrite
   history.

Schemas are *data*, never code: no expressions, formulas, or script. Unknown
keys are rejected on purpose so a schema cannot smuggle behaviour in.
"""

import re
from datetime import date, datetime, timezone

from sqlalchemy.orm import Session

from models import (
    VERSION_DRAFT,
    VERSION_PUBLISHED,
    VERSION_RETIRED,
    AuditLog,
    DocumentType,
    DocumentTypeVersion,
    empty_schema,
)

SCHEMA_VERSION = 1
FIELD_TYPES = ("text", "textarea", "number", "date", "select", "checkbox")

# Downloadable/attachable extensions the upload service understands
# (services/requests.ALLOWED_MIME). Keep the two in sync.
ATTACHMENT_EXTENSIONS = ("jpg", "jpeg", "png", "pdf")

# Bounds that keep a schema (and the form it renders) sane.
MAX_FIELDS = 40
MAX_ATTACHMENTS = 10
MAX_OPTIONS = 50
MAX_TEXT_LENGTH = 5000
MAX_KEY_LENGTH = 60
MAX_LABEL_LENGTH = 255
MAX_SLOT_MB = 25

KEY_RE = re.compile(r"^[a-z][a-z0-9_]*$")

FIELD_KEYS = frozenset(
    {"key", "type", "label", "required", "max_length", "options", "help_text"}
)
ATTACHMENT_KEYS = frozenset({"key", "label", "required", "max_mb", "accept"})
SCHEMA_KEYS = frozenset({"version", "fields", "attachments"})


def _now():
    return datetime.now(timezone.utc)


# --------------------------------------------------------------------------
# schema validation
# --------------------------------------------------------------------------

def _check_key(raw, where: str, errors: dict) -> str | None:
    if not isinstance(raw, str) or not raw.strip():
        errors[where] = "A key is required."
        return None
    key = raw.strip()
    if len(key) > MAX_KEY_LENGTH:
        errors[where] = f"Key must be at most {MAX_KEY_LENGTH} characters."
        return None
    if not KEY_RE.match(key):
        errors[where] = "Key must be snake_case (a-z, 0-9, _), starting with a letter."
        return None
    return key


def _check_label(raw, where: str, errors: dict) -> str | None:
    if not isinstance(raw, str) or not raw.strip():
        errors[where] = "A label is required."
        return None
    label = raw.strip()
    if len(label) > MAX_LABEL_LENGTH:
        errors[where] = f"Label must be at most {MAX_LABEL_LENGTH} characters."
        return None
    return label


def _check_bool(raw, field: str, where: str, errors: dict, default=False) -> bool:
    if raw is None:
        return default
    if not isinstance(raw, bool):
        errors[f"{where}.{field}"] = "Must be true or false."
        return default
    return raw


def _unknown_keys(raw: dict, allowed: frozenset, where: str, errors: dict) -> bool:
    extra = sorted(set(raw) - allowed)
    if extra:
        errors[where] = f"Unsupported key(s): {', '.join(extra)}."
        return True
    return False


def _validate_field(raw, index: int, errors: dict) -> dict | None:
    where = f"fields[{index}]"
    if not isinstance(raw, dict):
        errors[where] = "Each field must be an object."
        return None
    if "show_if" in raw:
        # Deferred (Phase B ships no conditional logic): reject rather than
        # silently ignore, so staff cannot believe a conditional exists.
        errors[f"{where}.show_if"] = (
            "Conditional fields (show_if) are not supported yet."
        )
        return None
    if _unknown_keys(raw, FIELD_KEYS, where, errors):
        return None

    key = _check_key(raw.get("key"), f"{where}.key", errors)
    if key is None:
        return None
    label = _check_label(raw.get("label"), f"{where}.label", errors)
    if label is None:
        return None
    ftype = raw.get("type")
    if ftype not in FIELD_TYPES:
        errors[f"{where}.type"] = (
            f"Unsupported field type. Use one of: {', '.join(FIELD_TYPES)}."
        )
        return None

    field = {
        "key": key,
        "type": ftype,
        "label": label,
        "required": _check_bool(raw.get("required"), "required", where, errors),
    }

    if raw.get("help_text") is not None:
        help_text = raw.get("help_text")
        if not isinstance(help_text, str) or len(help_text) > MAX_LABEL_LENGTH:
            errors[f"{where}.help_text"] = "Help text must be plain text."
            return None
        if help_text.strip():
            field["help_text"] = help_text.strip()

    if "max_length" in raw:
        if ftype not in ("text", "textarea"):
            errors[f"{where}.max_length"] = "Only text fields take a max_length."
            return None
        value = raw.get("max_length")
        if not isinstance(value, int) or isinstance(value, bool) or value < 1:
            errors[f"{where}.max_length"] = "max_length must be a positive whole number."
            return None
        if value > MAX_TEXT_LENGTH:
            errors[f"{where}.max_length"] = (
                f"max_length must be at most {MAX_TEXT_LENGTH}."
            )
            return None
        field["max_length"] = value

    if ftype == "select":
        options = raw.get("options")
        if not isinstance(options, list) or not options:
            errors[f"{where}.options"] = "A select needs a non-empty options list."
            return None
        if len(options) > MAX_OPTIONS:
            errors[f"{where}.options"] = f"At most {MAX_OPTIONS} options are allowed."
            return None
        cleaned = []
        for option in options:
            if not isinstance(option, str) or not option.strip():
                errors[f"{where}.options"] = "Options must be non-empty strings."
                return None
            text = option.strip()
            if len(text) > MAX_LABEL_LENGTH:
                errors[f"{where}.options"] = "An option is too long."
                return None
            if text in cleaned:
                errors[f"{where}.options"] = f"Duplicate option: {text}."
                return None
            cleaned.append(text)
        field["options"] = cleaned
    elif "options" in raw:
        errors[f"{where}.options"] = "Only select fields take options."
        return None

    return field


def _validate_attachment(raw, index: int, errors: dict) -> dict | None:
    where = f"attachments[{index}]"
    if not isinstance(raw, dict):
        errors[where] = "Each attachment slot must be an object."
        return None
    if _unknown_keys(raw, ATTACHMENT_KEYS, where, errors):
        return None

    key = _check_key(raw.get("key"), f"{where}.key", errors)
    if key is None:
        return None
    label = _check_label(raw.get("label"), f"{where}.label", errors)
    if label is None:
        return None

    slot = {
        "key": key,
        "label": label,
        "required": _check_bool(raw.get("required"), "required", where, errors),
        "max_mb": 5,
        "accept": ["jpg", "jpeg", "png", "pdf"],
    }
    if "max_mb" in raw:
        value = raw.get("max_mb")
        if not isinstance(value, int) or isinstance(value, bool) or value < 1:
            errors[f"{where}.max_mb"] = "max_mb must be a positive whole number."
            return None
        if value > MAX_SLOT_MB:
            errors[f"{where}.max_mb"] = f"max_mb must be at most {MAX_SLOT_MB}."
            return None
        slot["max_mb"] = value
    if "accept" in raw:
        accept = raw.get("accept")
        if not isinstance(accept, list) or not accept:
            errors[f"{where}.accept"] = "accept must be a non-empty list of extensions."
            return None
        cleaned = []
        for ext in accept:
            if not isinstance(ext, str) or not ext.strip():
                errors[f"{where}.accept"] = "accept must list file extensions."
                return None
            value = ext.strip().lower().lstrip(".")
            if value not in ATTACHMENT_EXTENSIONS:
                errors[f"{where}.accept"] = (
                    f"Unsupported file type '{value}'. Use: "
                    f"{', '.join(ATTACHMENT_EXTENSIONS)}."
                )
                return None
            if value not in cleaned:
                cleaned.append(value)
        slot["accept"] = cleaned
    return slot


def validate_schema(raw) -> tuple[dict | None, dict]:
    """Validate a schema blob. Returns ``(clean_schema, errors)``.

    ``errors`` is the field-level ``errors`` map of the JSON envelope; an empty
    map means the schema is publishable.
    """
    errors: dict = {}
    if not isinstance(raw, dict):
        return None, {"schema": "Schema must be an object."}
    if _unknown_keys(raw, SCHEMA_KEYS, "schema", errors):
        return None, errors

    version = raw.get("version")
    if version != SCHEMA_VERSION:
        errors["schema.version"] = f"Only schema version {SCHEMA_VERSION} is supported."

    raw_fields = raw.get("fields", [])
    if not isinstance(raw_fields, list):
        errors["schema.fields"] = "fields must be a list."
        raw_fields = []
    if len(raw_fields) > MAX_FIELDS:
        errors["schema.fields"] = f"At most {MAX_FIELDS} fields are allowed."

    raw_slots = raw.get("attachments", [])
    if not isinstance(raw_slots, list):
        errors["schema.attachments"] = "attachments must be a list."
        raw_slots = []
    if len(raw_slots) > MAX_ATTACHMENTS:
        errors["schema.attachments"] = (
            f"At most {MAX_ATTACHMENTS} attachment slots are allowed."
        )

    fields = []
    for index, entry in enumerate(raw_fields):
        field = _validate_field(entry, index, errors)
        if field is not None:
            fields.append(field)
    slots = []
    for index, entry in enumerate(raw_slots):
        slot = _validate_attachment(entry, index, errors)
        if slot is not None:
            slots.append(slot)

    # One namespace across fields and slots: a submission and an upload can
    # never disagree about what a key means.
    seen: dict[str, str] = {}
    for kind, items in (("field", fields), ("attachment", slots)):
        for item in items:
            key = item["key"]
            if key in seen:
                errors[f"{kind}s.{key}.key"] = (
                    f"Key '{key}' is already used by a {seen[key]}."
                )
            else:
                seen[key] = kind

    if errors:
        return None, errors
    return {
        "version": SCHEMA_VERSION,
        "fields": fields,
        "attachments": slots,
    }, {}


# --------------------------------------------------------------------------
# submission validation
# --------------------------------------------------------------------------

def _normalize_date(value) -> str | None:
    """Accept ``YYYY-MM-DD`` (ISO) and normalize to it; else None."""
    if not isinstance(value, str):
        return None
    text = value.strip()
    try:
        return date.fromisoformat(text).isoformat()
    except ValueError:
        return None


def validate_form_data(schema: dict, raw) -> tuple[dict | None, dict]:
    """Validate submitted answers against a published schema.

    Returns ``(clean_form_data, errors)``. Unknown keys are rejected rather
    than dropped, so a client bug surfaces instead of failing silently.
    """
    errors: dict = {}
    if raw is None:
        raw = {}
    if not isinstance(raw, dict):
        return None, {"form_data": "Form answers must be an object."}

    fields = schema.get("fields") or []
    by_key = {f["key"]: f for f in fields if isinstance(f, dict) and "key" in f}

    for key in raw:
        if key not in by_key:
            errors[str(key)] = "Unknown field."

    cleaned: dict = {}
    for key, field in by_key.items():
        ftype = field["type"]
        value = raw.get(key)
        label = field.get("label") or key
        required = bool(field.get("required"))

        if ftype == "checkbox":
            if value is None:
                if required:
                    errors[key] = f"{label} is required."
                continue
            if not isinstance(value, bool):
                errors[key] = "Must be true or false."
                continue
            cleaned[key] = value
            continue

        if isinstance(value, str):
            value = value.strip()
        if value is None or (isinstance(value, str) and value == ""):
            if required:
                errors[key] = f"{label} is required."
            continue

        if ftype in ("text", "textarea"):
            if not isinstance(value, str):
                errors[key] = "Must be text."
                continue
            limit = field.get("max_length") or MAX_TEXT_LENGTH
            if len(value) > limit:
                errors[key] = f"Must be at most {limit} characters."
                continue
            cleaned[key] = value
        elif ftype == "number":
            number = None
            if isinstance(value, (int, float)) and not isinstance(value, bool):
                number = value
            elif isinstance(value, str):
                try:
                    number = float(value)
                except ValueError:
                    number = None
            if number is None:
                errors[key] = "Must be a number."
                continue
            cleaned[key] = number
        elif ftype == "date":
            normalized = _normalize_date(value)
            if normalized is None:
                errors[key] = "Use the date format YYYY-MM-DD."
                continue
            cleaned[key] = normalized
        elif ftype == "select":
            options = field.get("options") or []
            if value not in options:
                errors[key] = "Choose one of the listed options."
                continue
            cleaned[key] = value

    if errors:
        return None, errors
    return cleaned, {}


# --------------------------------------------------------------------------
# drafts and publishing
# --------------------------------------------------------------------------

def draft_of(db: Session, doc: DocumentType) -> DocumentTypeVersion | None:
    """The single editable draft of a document type, if any."""
    return (
        db.query(DocumentTypeVersion)
        .filter_by(document_type_id=doc.id, status=VERSION_DRAFT)
        .order_by(DocumentTypeVersion.version_number.desc())
        .first()
    )


def published_of(db: Session, doc: DocumentType) -> DocumentTypeVersion | None:
    """The version residents currently see (immutable)."""
    if doc.published_version_id is None:
        return None
    return db.get(DocumentTypeVersion, doc.published_version_id)


CONTENT_FIELDS = (
    "name",
    "description",
    "fee_note",
    "processing_time_note",
    "eligibility_note",
    "pickup_note",
    "instructions",
    "schema",
)


def _clean_content(data: dict) -> dict:
    """Text fields from a request body, trimmed; schema validated by caller."""
    content = {}
    for field in ("name", "fee_note", "processing_time_note"):
        if field in data:
            value = (data.get(field) or "").strip()
            content[field] = value or None
    for field in ("description", "eligibility_note", "pickup_note", "instructions"):
        if field in data:
            content[field] = (data.get(field) or "").strip() or None
    return content


def save_draft(
    db: Session, doc: DocumentType, data: dict, actor
) -> tuple[DocumentTypeVersion | None, dict, str | None]:
    """Create or replace the type's unpublished draft.

    Editing always targets a draft: a published version is never mutated. If
    the type already has a published version, the new draft starts as a copy so
    staff edit from the live content instead of a blank page.

    Returns ``(draft, errors, message)``.
    """
    content = _clean_content(data)
    current = draft_of(db, doc)
    if current is None:
        base = published_of(db, doc)
        next_number = (
            db.query(DocumentTypeVersion)
            .filter_by(document_type_id=doc.id)
            .order_by(DocumentTypeVersion.version_number.desc())
            .first()
        )
        number = (next_number.version_number + 1) if next_number else 1
        seed = {}
        if base is not None:
            seed = {
                field: getattr(base, field)
                for field in CONTENT_FIELDS
                if getattr(base, field) is not None
            }
        seed.update(content)
        if "schema" in data:
            schema, schema_errors = validate_schema(data.get("schema"))
            if schema_errors:
                return None, schema_errors, "The schema is invalid."
            seed["schema"] = schema
        seed.setdefault("name", doc.name)
        seed.setdefault("schema", empty_schema())
        if not seed.get("name"):
            return None, {"name": "A published name is required."}, "Name is required."
        current = DocumentTypeVersion(
            document_type_id=doc.id,
            version_number=number,
            status=VERSION_DRAFT,
            created_by_user_id=actor.id if actor is not None else None,
            **seed,
        )
        db.add(current)
        db.flush()
        return current, {}, None

    if "schema" in data:
        schema, schema_errors = validate_schema(data.get("schema"))
        if schema_errors:
            return None, schema_errors, "The schema is invalid."
        content["schema"] = schema
    for field, value in content.items():
        setattr(current, field, value)
    if not (current.name or "").strip():
        return None, {"name": "A published name is required."}, "Name is required."
    db.flush()
    return current, {}, None


def publish_draft(
    db: Session, doc: DocumentType, actor
) -> tuple[DocumentTypeVersion | None, dict, str | None]:
    """Promote the draft to published, retire the previous one, audit it.

    One transaction: if validation fails nothing changes.
    """
    draft = draft_of(db, doc)
    if draft is None:
        return None, {}, "There is no draft to publish."
    if not (draft.name or "").strip():
        return None, {"name": "A published name is required."}, "Name is required."
    schema, schema_errors = validate_schema(draft.schema)
    if schema_errors:
        return None, schema_errors, "The schema is invalid."

    previous = published_of(db, doc)
    if previous is not None and previous.id != draft.id:
        previous.status = VERSION_RETIRED

    now = _now()
    draft.schema = schema
    draft.status = VERSION_PUBLISHED
    draft.published_at = now
    draft.published_by_user_id = actor.id if actor is not None else None
    if actor is None:
        draft.created_by_user_id = draft.created_by_user_id or None
    doc.published_version_id = draft.id
    doc.updated_at = now
    if doc.barangay_id is not None:
        db.add(
            AuditLog(
                barangay_id=doc.barangay_id,
                actor_user_id=actor.id if actor is not None else None,
                action="catalog.published",
                details=(
                    f"Published {draft.name} version {draft.version_number}"
                    f" for document type {doc.id}."
                ),
            )
        )
    db.flush()
    return draft, {}, None


def version_json(version: DocumentTypeVersion, with_schema: bool = False) -> dict:
    data = {
        "id": version.id,
        "document_type_id": version.document_type_id,
        "version_number": version.version_number,
        "status": version.status,
        "name": version.name,
        "description": version.description,
        "fee_note": version.fee_note,
        "processing_time_note": version.processing_time_note,
        "eligibility_note": version.eligibility_note,
        "pickup_note": version.pickup_note,
        "instructions": version.instructions,
        "created_at": version.created_at.isoformat() if version.created_at else None,
        "published_at": version.published_at.isoformat() if version.published_at else None,
        "published_by_user_id": version.published_by_user_id,
    }
    if with_schema:
        data["schema"] = version.schema_dict()
    return data


# --------------------------------------------------------------------------
# terms snapshots and requirement checklists
# --------------------------------------------------------------------------

def build_snapshot(version: DocumentTypeVersion, submitted_at: datetime | None = None) -> dict:
    """Exactly what the resident saw, frozen at submission (plan section 5.4).

    No profile data is copied in: the snapshot is about the service, not the
    person.
    """
    schema = version.schema_dict()
    slots = [slot for slot in (schema.get("attachments") or []) if isinstance(slot, dict)]
    return {
        "document_type_id": version.document_type_id,
        "document_type_version_id": version.id,
        "version_number": version.version_number,
        "name": version.name,
        "description": version.description,
        "schema_version": schema.get("version", SCHEMA_VERSION),
        "schema": schema,
        "attachments": [
            {
                "key": slot.get("key"),
                "label": slot.get("label"),
                "required": bool(slot.get("required")),
                "max_mb": slot.get("max_mb"),
                "accept": list(slot.get("accept") or []),
            }
            for slot in slots
        ],
        # Legacy v0.1 labels, so a downgraded client still shows something.
        "requirement_labels": [
            {"label": slot.get("label"), "is_required": bool(slot.get("required"))}
            for slot in slots
        ],
        "fee_note": version.fee_note,
        "fee_amount": None,
        "processing_time_note": version.processing_time_note,
        "eligibility_note": version.eligibility_note,
        "pickup_note": version.pickup_note,
        "instructions": version.instructions,
        "published_at": version.published_at.isoformat() if version.published_at else None,
        "submitted_at": (submitted_at or _now()).isoformat(),
    }


def snapshot_slots(req) -> list:
    snapshot = req.terms_snapshot if isinstance(req.terms_snapshot, dict) else {}
    slots = snapshot.get("attachments") or []
    return [slot for slot in slots if isinstance(slot, dict) and slot.get("key")]


def _attachment_for(req, key: str):
    """Newest uploaded file for a slot (re-uploads replace the visible one)."""
    matches = [a for a in req.attachments if a.requirement_key == key]
    if not matches:
        return None
    return max(matches, key=lambda a: (a.created_at or _now(), a.id or 0))


def request_requirements(req) -> list:
    """``{key, label, required, fulfilled, attachment_id}`` per snapshot slot."""
    rows = []
    for slot in snapshot_slots(req):
        attachment = _attachment_for(req, slot["key"])
        rows.append(
            {
                "key": slot["key"],
                "label": slot.get("label"),
                "required": bool(slot.get("required")),
                "fulfilled": attachment is not None,
                "attachment_id": attachment.id if attachment else None,
            }
        )
    return rows


def requirements_complete(req) -> bool:
    """True when every required slot in the request's snapshot is fulfilled."""
    return all(
        row["fulfilled"] for row in request_requirements(req) if row["required"]
    )


def refresh_requirements(db: Session, req) -> bool:
    """Recompute and persist ``requirements_complete`` for a request."""
    req.requirements_complete = requirements_complete(req)
    db.flush()
    return req.requirements_complete


def slot_for(req, key: str) -> dict | None:
    for slot in snapshot_slots(req):
        if slot["key"] == key:
            return slot
    return None
