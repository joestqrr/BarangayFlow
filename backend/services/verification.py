"""Phase D — identity verification policy and state authority.

Plan sections 5.6, 8.1–8.7. One module owns three things:

1. **The policy** — a barangay's stored JSON (``barangays.verification_policy``,
   a Phase A column that nothing read until now): ``mode`` (``none`` /
   ``selected`` / ``all``), which document types are gated, which evidence is
   collected, and how long it is kept.
2. **The state machine** — ``not_required``, ``not_submitted``,
   ``pending_review``, ``needs_resubmission``, ``verified``, ``rejected``,
   ``expired``. Only the transitions in plan section 8.2 are allowed, and the
   only decisions that move a resident to ``verified`` or ``rejected`` are human
   ones. There is no scoring path into either state.
3. **The gate predicate** — :func:`gate_allows`, called by the request routes and
   by ``services/requests.transition`` so a submission cannot slip past it.

Policy is data, never code: no expressions, templates, or scripts. Labels and
lists are plain text.

Deliberate read-path choice: a corrupt stored blob degrades to
:data:`DEFAULT_POLICY` (mode ``none``) **with warnings**, rather than failing
closed. Failing closed on a hand-edited JSON value would block every resident in
the barangay; the admin screen shows the warnings instead. Writes are validated
strictly, so a corrupt blob can only arrive from outside this application.
"""

from __future__ import annotations

import hashlib
import hmac
import logging
import re
from copy import deepcopy

from config import Config
from models import (
    VERIFICATION_EXPIRED,
    VERIFICATION_NEEDS_RESUBMISSION,
    VERIFICATION_NOT_REQUIRED,
    VERIFICATION_NOT_SUBMITTED,
    VERIFICATION_PENDING,
    VERIFICATION_REJECTED,
    VERIFICATION_STATUSES,
    VERIFICATION_VERIFIED,
    DocumentType,
)
from services.it107 import GOV_ID_TYPES

log = logging.getLogger(__name__)

# --------------------------------------------------------------------------
# policy shape
# --------------------------------------------------------------------------

MODE_NONE = "none"
MODE_SELECTED = "selected"
MODE_ALL = "all"
MODES = (MODE_NONE, MODE_SELECTED, MODE_ALL)

MODE_LABELS = {
    MODE_NONE: "No identity check",
    MODE_SELECTED: "Only selected services",
    MODE_ALL: "Every request",
}

ADDRESS_LEVELS = ("municipality", "barangay")

POLICY_KEYS = frozenset(
    {
        "mode",
        "required_document_type_ids",
        "accepted_id_types",
        "address_match_level",
        "require_id_back",
        "require_selfie",
        "require_proof_of_residency",
        "precheck_enabled",
        "retention_days",
        "policy_version",
    }
)

#: The kinds of ID a resident can already choose at registration, in the same
#: order and wording. One vocabulary across both screens means the identity
#: check never offers a shorter list than the form the account came from.
DEFAULT_ID_TYPES = tuple(spec["label"] for spec in GOV_ID_TYPES)

#: The list seeded before the two screens were aligned. A policy that still has
#: exactly this list (and nothing custom) is migrated to DEFAULT_ID_TYPES.
LEGACY_DEFAULT_ID_TYPES = ("PhilID", "Driver's License", "Postal ID", "Barangay ID")

#: Old client labels that mean a card in the current catalogue. Kept so a
#: resident mid-flow with an older app is not refused after this change.
ID_TYPE_ALIASES = {
    "philid": ("philsys", "national id", "philid", "philippine identification"),
    "philsys": ("philsys", "national id", "philid"),
    "driver's license": ("driver",),
    "drivers license": ("driver",),
    "postal id": ("postal",),
    "barangay id": ("barangay",),
}

MAX_ID_TYPES = 20
MAX_ID_TYPE_LENGTH = 60
MAX_RETENTION_DAYS = 3650

#: The effective policy for a barangay that has never published one.
#: Default is ``none``: Phase D ships the capability, not an obligation.
DEFAULT_POLICY = {
    "mode": MODE_NONE,
    "required_document_type_ids": [],
    "accepted_id_types": list(DEFAULT_ID_TYPES),
    "address_match_level": "municipality",
    "require_id_back": False,
    "require_selfie": False,
    "require_proof_of_residency": False,
    "precheck_enabled": False,
    "retention_days": None,
    "policy_version": 1,
}

#: Evidence slots. ``flag`` is the policy boolean that asks for the slot
#: (``None`` for the ID front, which is the base evidence whenever a check
#: applies — plan §8.5). ``key`` is the stable upload slot name.
EVIDENCE_SLOTS = (
    {
        "key": "id_front",
        "flag": None,
        "column": "id_front_path",
        "label": "Government ID (front)",
    },
    {
        "key": "id_back",
        "flag": "require_id_back",
        "column": "id_back_path",
        "label": "Government ID (back)",
    },
    {
        "key": "selfie",
        "flag": "require_selfie",
        "column": "selfie_path",
        "label": "Selfie holding the ID",
    },
    {
        "key": "proof_of_residency",
        "flag": "require_proof_of_residency",
        "column": "proof_of_residency_path",
        "label": "Proof of residency",
    },
)

#: Policy booleans that switch an evidence slot on, in display order.
EVIDENCE_FLAGS = tuple(
    slot["flag"] for slot in EVIDENCE_SLOTS if slot["flag"] is not None
)

#: Every slot always required when the policy asks for it; a slot that is not
#: required is not accepted for storage at all (evidence minimization, §8.5).
EVIDENCE_ACCEPT = ("jpg", "jpeg", "png", "pdf")
EVIDENCE_MAX_MB = 5

#: Resident-facing wording. Fixed in Phase D (plan §8.2 is a fixed state list),
#: so these are not configurable; only the barangay's *policy* is.
STATUS_LABELS = {
    VERIFICATION_NOT_REQUIRED: "Verification not required",
    VERIFICATION_NOT_SUBMITTED: "Not submitted",
    VERIFICATION_PENDING: "Under review",
    VERIFICATION_NEEDS_RESUBMISSION: "Needs resubmission",
    VERIFICATION_VERIFIED: "Verified",
    VERIFICATION_REJECTED: "Not accepted",
    VERIFICATION_EXPIRED: "Expired",
}

#: Permitted state moves (plan section 8.2). No automatic path to `verified`.
ALLOWED_TRANSITIONS = {
    VERIFICATION_NOT_REQUIRED: {VERIFICATION_NOT_SUBMITTED},
    VERIFICATION_NOT_SUBMITTED: {VERIFICATION_PENDING},
    VERIFICATION_PENDING: {
        VERIFICATION_VERIFIED,
        VERIFICATION_NEEDS_RESUBMISSION,
        VERIFICATION_REJECTED,
    },
    VERIFICATION_NEEDS_RESUBMISSION: {VERIFICATION_PENDING},
    VERIFICATION_REJECTED: {VERIFICATION_PENDING},
    VERIFICATION_VERIFIED: {VERIFICATION_REJECTED, VERIFICATION_EXPIRED},
    # Re-verification after expiry; the plan leaves this open and this is the
    # smallest safe reading (a resident may prove identity again).
    VERIFICATION_EXPIRED: {VERIFICATION_PENDING},
}


def _defaults() -> dict:
    """A fresh copy — callers mutate their result."""
    return deepcopy(DEFAULT_POLICY)


def _warn(warnings, message: str) -> None:
    """Record a degraded-read warning for the caller and the log."""
    log.warning("verification policy: %s", message)
    if warnings is not None:
        warnings.append(message)


# --------------------------------------------------------------------------
# read path (never raises)
# --------------------------------------------------------------------------

def load_policy(barangay, warnings=None) -> dict:
    """Merge ``barangays.verification_policy`` over :data:`DEFAULT_POLICY`.

    ``barangay`` may be ``None`` (an orphaned row); defaults apply. Never
    raises — see the module docstring for why corruption degrades to ``none``.
    """
    policy = _defaults()
    raw = getattr(barangay, "verification_policy", None)
    if raw is None:
        return policy
    if not isinstance(raw, dict):
        _warn(warnings, "Saved verification policy was not an object; no check applies.")
        return policy

    for key in sorted(set(raw) - POLICY_KEYS):
        _warn(warnings, f"Ignored unsupported setting '{key}'.")

    mode = raw.get("mode")
    if mode in MODES:
        policy["mode"] = mode
    elif "mode" in raw:
        _warn(warnings, "Ignored unusable 'mode'; no identity check applies.")

    documents = raw.get("required_document_type_ids")
    if isinstance(documents, list):
        ids = []
        for value in documents:
            if isinstance(value, bool) or not isinstance(value, int):
                _warn(warnings, "Ignored a non-numeric document type id.")
                continue
            if value not in ids:
                ids.append(value)
        policy["required_document_type_ids"] = ids
    elif documents is not None:
        _warn(warnings, "Ignored 'required_document_type_ids': it must be a list.")

    types = raw.get("accepted_id_types")
    if isinstance(types, list):
        kept = []
        for value in types:
            if not isinstance(value, str):
                continue
            text = value.strip()
            if not text or len(text) > MAX_ID_TYPE_LENGTH:
                continue
            if text.casefold() in {t.casefold() for t in kept}:
                continue
            kept.append(text)
        if kept:
            policy["accepted_id_types"] = kept[:MAX_ID_TYPES]
        else:
            _warn(warnings, "Ignored 'accepted_id_types': no usable entry.")
    elif types is not None:
        _warn(warnings, "Ignored 'accepted_id_types': it must be a list.")

    level = raw.get("address_match_level")
    if level in ADDRESS_LEVELS:
        policy["address_match_level"] = level

    for flag in ("require_id_back", "require_selfie", "require_proof_of_residency",
                 "precheck_enabled"):
        value = raw.get(flag)
        if isinstance(value, bool):
            policy[flag] = value
        elif value is not None:
            _warn(warnings, f"Ignored '{flag}': it must be true or false.")

    retention = raw.get("retention_days")
    if retention is None or (
        isinstance(retention, int)
        and not isinstance(retention, bool)
        and 0 < retention <= MAX_RETENTION_DAYS
    ):
        policy["retention_days"] = retention
    elif "retention_days" in raw:
        _warn(warnings, "Ignored 'retention_days': it must be a positive number of days.")

    version = raw.get("policy_version")
    if isinstance(version, int) and not isinstance(version, bool) and version >= 1:
        policy["policy_version"] = version

    # A stored policy that collects nothing must not look like it collects
    # something; evidence slots follow `mode`.
    if policy["mode"] == MODE_NONE:
        for flag in EVIDENCE_FLAGS:
            policy[flag] = False
    return policy


def merge_policy(base, patch) -> dict:
    """PATCH semantics: a supplied key replaces, an omitted key is kept."""
    merged = _defaults()
    merged.update({k: v for k, v in (base or {}).items() if k in POLICY_KEYS})
    if isinstance(patch, dict):
        merged.update({k: v for k, v in patch.items() if k in POLICY_KEYS})
    return merged


def policy_version_of(policy) -> int:
    version = (policy or {}).get("policy_version")
    return version if isinstance(version, int) and version >= 1 else 1


# --------------------------------------------------------------------------
# write path (strict)
# --------------------------------------------------------------------------

def validate_policy(raw, db, barangay_id) -> tuple:
    """Return ``(policy, errors)``; ``errors`` is the JSON envelope's field map.

    Nothing is saved here. An empty ``errors`` map means the caller may write
    the returned, normalized policy. Unknown keys are errors, not no-ops: a
    silently ignored setting is a setting an admin believes is in force.
    """
    errors: dict = {}
    if not isinstance(raw, dict):
        return _defaults(), {"verification_policy": "Must be an object."}

    for key in sorted(set(raw) - POLICY_KEYS):
        errors[key] = "Not a supported verification setting."

    policy = merge_policy(DEFAULT_POLICY, raw)

    mode = raw.get("mode", DEFAULT_POLICY["mode"])
    if mode not in MODES:
        errors["mode"] = "Choose no identity check, selected services, or every request."
    else:
        policy["mode"] = mode

    documents = raw.get("required_document_type_ids", [])
    if not isinstance(documents, list):
        errors["required_document_type_ids"] = "Must be a list of document types."
    else:
        cleaned = []
        for value in documents:
            if isinstance(value, bool) or not isinstance(value, int):
                errors["required_document_type_ids"] = "Ids must be whole numbers."
                break
            if value not in cleaned:
                cleaned.append(value)
        else:
            known = {
                row[0]
                for row in db.query(DocumentType.id)
                .filter(DocumentType.barangay_id == barangay_id)
                .all()
            }
            unknown = [value for value in cleaned if value not in known]
            if unknown:
                errors["required_document_type_ids"] = (
                    "Unknown document type for this barangay."
                )
            elif mode == MODE_SELECTED and not cleaned:
                errors["required_document_type_ids"] = (
                    "Pick at least one document type, or check every request."
                )
            elif mode != MODE_SELECTED and cleaned:
                errors["required_document_type_ids"] = (
                    "Only used when the check applies to selected services."
                )
            else:
                policy["required_document_type_ids"] = cleaned

    types = raw.get("accepted_id_types", DEFAULT_POLICY["accepted_id_types"])
    if not isinstance(types, list):
        errors["accepted_id_types"] = "Must be a list of ID names."
    else:
        kept, folded = [], set()
        for value in types:
            if not isinstance(value, str):
                errors["accepted_id_types"] = "Each accepted ID must be text."
                break
            text = value.strip()
            if not text:
                errors["accepted_id_types"] = "Remove the empty entry."
                break
            if len(text) > MAX_ID_TYPE_LENGTH:
                errors["accepted_id_types"] = (
                    f"Keep each name under {MAX_ID_TYPE_LENGTH} characters."
                )
                break
            if text.casefold() in folded:
                errors["accepted_id_types"] = "Remove the duplicate entry."
                break
            folded.add(text.casefold())
            kept.append(text)
        else:
            if not kept and mode in (MODE_SELECTED, MODE_ALL):
                errors["accepted_id_types"] = "List at least one accepted ID."
            elif len(kept) > MAX_ID_TYPES:
                errors["accepted_id_types"] = f"At most {MAX_ID_TYPES} accepted IDs."
            else:
                policy["accepted_id_types"] = kept

    level = raw.get("address_match_level", DEFAULT_POLICY["address_match_level"])
    if level not in ADDRESS_LEVELS:
        errors["address_match_level"] = "Choose municipality or barangay."
    else:
        policy["address_match_level"] = level

    for flag in ("require_id_back", "require_selfie", "require_proof_of_residency",
                 "precheck_enabled"):
        if flag not in raw:
            policy[flag] = DEFAULT_POLICY[flag]
            continue
        value = raw[flag]
        if not isinstance(value, bool):
            errors[flag] = "Must be true or false."
            continue
        policy[flag] = value

    retention = raw.get("retention_days", DEFAULT_POLICY["retention_days"])
    if retention is None:
        policy["retention_days"] = None
    elif (
        isinstance(retention, bool)
        or not isinstance(retention, int)
        or retention <= 0
        or retention > MAX_RETENTION_DAYS
    ):
        errors["retention_days"] = (
            f"Whole days between 1 and {MAX_RETENTION_DAYS}, or leave it empty."
        )
    else:
        policy["retention_days"] = retention

    if not errors:
        # Evidence flags only mean something when a check applies at all.
        if policy["mode"] == MODE_NONE:
            for flag in EVIDENCE_FLAGS:
                if policy[flag]:
                    errors[flag] = "Turn off evidence collection when no check applies."
                policy[flag] = False
            policy["required_document_type_ids"] = []

    version = raw.get("policy_version")
    if version is not None:
        if isinstance(version, bool) or not isinstance(version, int) or version < 1:
            errors["policy_version"] = "Must be a positive whole number."
        else:
            policy["policy_version"] = version

    return policy, errors


# --------------------------------------------------------------------------
# the gate
# --------------------------------------------------------------------------

def required_for(policy, document_type_id) -> bool:
    """Does this policy require a verified identity for this service?"""
    mode = (policy or {}).get("mode", MODE_NONE)
    if mode == MODE_NONE:
        return False
    if mode == MODE_ALL:
        return True
    if mode != MODE_SELECTED:
        return False
    wanted = (policy or {}).get("required_document_type_ids") or []
    return document_type_id in set(wanted)


def gate_allows(user, policy, document_type_id) -> bool:
    """The single predicate every gate uses.

    ``True`` means "this submission may proceed". A resident whose status is
    ``not_required`` passes only because the policy does not require a check —
    :func:`required_for` is consulted first, so the two cannot disagree.
    """
    if not required_for(policy, document_type_id):
        return True
    status = getattr(user, "verification_status", None) or VERIFICATION_NOT_REQUIRED
    return status == VERIFICATION_VERIFIED


def evidence_slots(policy) -> list:
    """The upload slots the current policy asks for, in display order."""
    if (policy or {}).get("mode", MODE_NONE) == MODE_NONE:
        return []
    slots = []
    for slot in EVIDENCE_SLOTS:
        flag = slot["flag"]
        if flag is not None and not policy.get(flag):
            continue
        slots.append(
            {
                "key": slot["key"],
                "label": slot["label"],
                "required": True,
                "accept": list(EVIDENCE_ACCEPT),
                "max_mb": EVIDENCE_MAX_MB,
            }
        )
    return slots


def slot_for(policy, key):
    """The slot definition for ``key``, or ``None`` when the policy asks for it."""
    for slot in evidence_slots(policy):
        if slot["key"] == key:
            return slot
    return None


def column_for(key):
    """The model column that stores the path for an evidence key."""
    for slot in EVIDENCE_SLOTS:
        if slot["key"] == key:
            return slot["column"]
    return None


# --------------------------------------------------------------------------
# state machine
# --------------------------------------------------------------------------

def can_transition(current, new) -> bool:
    if current not in VERIFICATION_STATUSES or new not in VERIFICATION_STATUSES:
        return False
    return new in ALLOWED_TRANSITIONS.get(current, set())


def refusal_message(current, new) -> str:
    return f"Cannot move a verification from {current} to {new}."


def label_for(status) -> str:
    return STATUS_LABELS.get(status, status or "")


def reconciled_status(status, policy) -> str:
    """The status a *policy change* implies for a resident (plan section 8.7).

    Only the two moves §8.7 defines happen here:

    - policy now requires a check and the resident was ``not_required`` →
      ``not_submitted`` (they are gated for new submissions only);
    - policy requires nothing and the resident never submitted → back to
      ``not_required``.

    ``verified`` is never downgraded by a policy change, and nothing that is
    already in review is touched.
    """
    status = status or VERIFICATION_NOT_REQUIRED
    mode = (policy or {}).get("mode", MODE_NONE)
    if mode == MODE_NONE:
        if status == VERIFICATION_NOT_SUBMITTED:
            return VERIFICATION_NOT_REQUIRED
        return status
    if status == VERIFICATION_NOT_REQUIRED:
        return VERIFICATION_NOT_SUBMITTED
    return status


def apply_policy_reconciliation(db, barangay_id, policy) -> list:
    """Reconcile every account in a barangay against a published policy.

    Called by the admin route after a policy is saved. Returns the changes it
    made as ``[(user_id, old, new)]`` so the caller can record the count in its
    audit detail. It never touches a request: gating applies to *new*
    submissions only (plan §8.7).
    """
    from models import User  # local import: models is imported at module load

    changes = []
    residents = db.query(User).filter(User.barangay_id == barangay_id).all()
    for resident in residents:
        current = resident.verification_status or VERIFICATION_NOT_REQUIRED
        target = reconciled_status(current, policy)
        if target != current:
            resident.verification_status = target
            changes.append((resident.id, current, target))
    return changes


# --------------------------------------------------------------------------
# payloads
# --------------------------------------------------------------------------

def policy_summary(policy) -> dict:
    """What a resident may see about the policy that applies to them."""
    return {
        "mode": policy.get("mode", MODE_NONE),
        "mode_label": MODE_LABELS.get(policy.get("mode"), ""),
        "accepted_id_types": list(policy.get("accepted_id_types") or []),
        "address_match_level": policy.get("address_match_level", "municipality"),
        "slots": evidence_slots(policy),
        "retention_days": policy.get("retention_days"),
        "policy_version": policy_version_of(policy),
    }


#: How a registration ID type maps onto the words a policy uses for the same
#: card ("philsys" → "PhilID"). Used only to prefill the identity form.
REGISTRATION_ID_TOKENS = {
    "philsys": ("philid", "philsys", "philippine identification", "national id"),
    "umid": ("umid", "sss", "gsis"),
    "philhealth": ("philhealth",),
    "tin": ("tin", "bir"),
    "drivers_license": ("driver",),
    "passport": ("passport",),
    "senior_citizen": ("senior", "osca"),
    "pwd": ("pwd", "disability"),
    "other": ("other", "barangay"),
}


def match_id_type(raw, accepted) -> str | None:
    """Return the accepted label that ``raw`` means, or None.

    The dropdown now uses the registration catalogue, but an older app (or a
    resident resubmitting) may still say ``PhilID``. Match those aliases onto
    the configured label so the stored value is one consistent vocabulary.
    """
    if not raw:
        return None
    folded = str(raw).strip().casefold()
    for candidate in accepted or []:
        if str(candidate).casefold() == folded:
            return candidate
    tokens = ID_TYPE_ALIASES.get(folded)
    if not tokens:
        return None
    for candidate in accepted or []:
        folded_candidate = str(candidate).casefold()
        if any(token in folded_candidate for token in tokens):
            return candidate
    return None


def registered_id(user, policy) -> dict | None:
    """The ID details the resident already gave at registration, if any.

    Registration collects the kind and number (only the last four are kept in
    the clear); the identity check still needs a photo, but asking the resident
    to retype what the app already has makes the check look like it ignored
    them.
    """
    profile = getattr(user, "resident_profile", None)
    if profile is None:
        return None
    key = (getattr(profile, "government_id_type", None) or "").strip()
    last4 = (getattr(profile, "government_id_last4", None) or "").strip() or None
    if not key and not last4:
        return None

    from services.it107 import GOV_ID_BY_KEY

    label = (GOV_ID_BY_KEY.get(key) or {}).get("label") or key
    tokens = REGISTRATION_ID_TOKENS.get(key, ())
    accepted_type = None
    for candidate in policy.get("accepted_id_types") or []:
        folded = str(candidate).casefold()
        if any(token in folded for token in tokens):
            accepted_type = candidate
            break

    return {
        "type": label,
        "type_key": key or None,
        "last4": last4,
        "accepted_type": accepted_type,
    }


def status_json(user, verification, policy) -> dict:
    """``GET /api/verification/me``. No paths, no HMAC, no evidence content."""
    status = reconciled_status(
        getattr(user, "verification_status", None), policy
    )
    if policy.get("mode", MODE_NONE) == MODE_NONE and status == VERIFICATION_NOT_REQUIRED:
        next_action = "none"
    elif status in (VERIFICATION_NOT_SUBMITTED, VERIFICATION_NEEDS_RESUBMISSION,
                    VERIFICATION_REJECTED, VERIFICATION_EXPIRED):
        next_action = "submit"
    elif status == VERIFICATION_PENDING:
        next_action = "wait"
    else:
        next_action = "none"

    return {
        "status": status,
        "label": label_for(status),
        "verified": status == VERIFICATION_VERIFIED,
        "required": policy.get("mode", MODE_NONE) != MODE_NONE,
        "next_action": next_action,
        "reason": getattr(verification, "decision_reason", None),
        "submitted_at": _iso(getattr(verification, "submitted_at", None)),
        "reviewed_at": _iso(getattr(verification, "reviewed_at", None)),
        "slots": evidence_slots(policy),
        "filled": _filled_slots(verification),
        "registered_id": registered_id(user, policy),
        "policy": policy_summary(policy),
    }


def settings_json(policy) -> dict:
    """What the admin settings screen renders."""
    return {
        "mode": policy.get("mode", MODE_NONE),
        "mode_label": MODE_LABELS.get(policy.get("mode"), ""),
        "modes": [
            {"mode": mode, "label": MODE_LABELS[mode]} for mode in MODES
        ],
        "required_document_type_ids": list(policy.get("required_document_type_ids") or []),
        "accepted_id_types": list(policy.get("accepted_id_types") or []),
        "address_match_level": policy.get("address_match_level", "municipality"),
        "address_levels": list(ADDRESS_LEVELS),
        "slots": [
            {
                "key": slot["key"],
                "label": slot["label"],
                "required": bool(
                    policy.get("mode", MODE_NONE) != MODE_NONE
                    and (slot["flag"] is None or policy.get(slot["flag"]))
                ),
            }
            for slot in EVIDENCE_SLOTS
        ],
        "retention_days": policy.get("retention_days"),
        "precheck_enabled": bool(policy.get("precheck_enabled", False)),
        "policy_version": policy_version_of(policy),
        "summary": policy_summary(policy),
    }


def diff_summary(before, after) -> str:
    """A compact before/after line for the audit row."""
    parts = []
    if before.get("mode") != after.get("mode"):
        parts.append(f"mode {before.get('mode')} -> {after.get('mode')}")
    old_docs = sorted(set(before.get("required_document_type_ids") or []))
    new_docs = sorted(set(after.get("required_document_type_ids") or []))
    if old_docs != new_docs:
        parts.append(f"document types {old_docs} -> {new_docs}")
    old_types = [t.casefold() for t in before.get("accepted_id_types") or []]
    new_types = [t.casefold() for t in after.get("accepted_id_types") or []]
    if old_types != new_types:
        parts.append("accepted ids changed")
    flags = [
        slot["flag"]
        for slot in EVIDENCE_SLOTS
        if slot["flag"] is not None
        and bool(before.get(slot["flag"])) != bool(after.get(slot["flag"]))
    ]
    if "precheck_enabled" in POLICY_KEYS and bool(
        before.get("precheck_enabled")
    ) != bool(after.get("precheck_enabled")):
        flags.append("precheck_enabled")
    if flags:
        parts.append("flags " + ", ".join(flags))
    if before.get("retention_days") != after.get("retention_days"):
        parts.append(
            f"retention {before.get('retention_days')} -> {after.get('retention_days')}"
        )
    parts.append(f"version {policy_version_of(after)}")
    return "; ".join(parts)


# --------------------------------------------------------------------------
# helpers
# --------------------------------------------------------------------------

def _filled_slots(verification) -> dict:
    if verification is None:
        return {slot["key"]: False for slot in EVIDENCE_SLOTS}
    return {
        slot["key"]: bool(getattr(verification, slot["column"], None))
        for slot in EVIDENCE_SLOTS
    }


def _iso(value):
    return value.isoformat() if value is not None else None


def hash_id_number(number):
    """``(hmac_hex, last4)`` — never the plaintext number.

    A bare SHA-256 of a predictable number is not anonymization (plan §11.5),
    so this is a keyed HMAC with a secret from configuration. When the secret is
    absent the server stores only the last four digits rather than pretending
    the value is anonymous.
    """
    digits = re.sub(r"\D", "", number or "")
    if not digits:
        return None, None
    last4 = digits[-4:]
    secret = (getattr(Config, "VERIFICATION_HMAC_SECRET", "") or "").strip()
    if not secret:
        log.warning(
            "verification: VERIFICATION_HMAC_SECRET is unset; storing last4 only."
        )
        return None, last4
    digest = hmac.new(
        secret.encode("utf-8"), digits.encode("utf-8"), hashlib.sha256
    ).hexdigest()
    return digest, last4