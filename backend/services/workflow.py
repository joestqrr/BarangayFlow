"""Per-barangay request workflow (plan sections 7.1, 7.2, 13 Phase C).

One authority for the lifecycle, so the rules cannot drift between the
status route, the resident resubmit path, the cancel path, and the admin
configuration screen:

1. **Canonical keys never change.** ``Submitted``, ``Under Review`` … stay the
   stored values, filter parameters, and history columns. A barangay may only
   change the *label* a human reads.
2. **Configuration is data, never code.** No expressions, templates, or
   scripts; unknown keys are rejected instead of ignored.
3. **A configuration cannot strand a request.** Every status reachable from
   ``Submitted`` must keep a path to a real end state, and a status that
   currently holds live requests must keep at least one exit.
4. **Configuration never rewrites requests.** Loading or publishing a config
   touches ``barangays.workflow_config`` only — never a request row, a
   history row, or a notification.

The read path (:func:`load_config`) is deliberately forgiving: a malformed or
hand-edited blob degrades to the defaults and records a warning, because a bad
configuration must not brick a barangay's queue. The write path
(:func:`validate_config`) is strict and saves nothing on error.
"""

import logging
from copy import deepcopy

from sqlalchemy import func

from models import (
    STATUSES,
    VALID_TRANSITIONS,
    DocumentRequest,
)

log = logging.getLogger(__name__)

#: Statuses that end the lifecycle. A request never leaves one.
TERMINAL = frozenset({"Completed", "Rejected", "Cancelled"})

#: Statuses a request can still move out of.
ACTIVE_STATUSES = tuple(s for s in STATUSES if s not in TERMINAL)

#: End states a *workflow* must still be able to reach. ``Cancelled`` is a
#: withdrawal, not a completion: a configuration whose only way out of
#: ``Submitted`` is cancellation would leave every request unprocessable, so
#: it is refused (see :func:`stranding_errors`).
WORKFLOW_TERMINALS = frozenset({"Completed", "Rejected"})

#: Remarks can never be made optional for these targets, whatever a barangay
#: asks for. A rejection or a correction request without a reason is useless
#: to the resident who has to act on it.
ALWAYS_REQUIRED_REMARKS = frozenset({"Needs Correction", "Rejected"})

#: Labels are plain text shown in chips, timelines, and notifications.
MAX_LABEL_LENGTH = 40

CONFIG_KEYS = frozenset(
    {
        "status_labels",
        "cancellation_enabled",
        "disabled_transitions",
        "required_remarks",
    }
)

#: The effective configuration for a barangay that has never been configured.
DEFAULT_CONFIG = {
    "status_labels": {status: status for status in STATUSES},
    "cancellation_enabled": True,
    "disabled_transitions": [],
    "required_remarks": {status: status in ALWAYS_REQUIRED_REMARKS for status in STATUSES},
}


def _defaults() -> dict:
    """A fresh copy — callers mutate their result."""
    return deepcopy(DEFAULT_CONFIG)


def _warn(warnings, message: str) -> None:
    """Record a degraded-read warning for the caller and the log."""
    log.warning("workflow config: %s", message)
    if warnings is not None:
        warnings.append(message)


# --------------------------------------------------------------------------
# read path (never raises)
# --------------------------------------------------------------------------

def load_config(barangay, warnings=None) -> dict:
    """Merge a barangay's stored JSON over :data:`DEFAULT_CONFIG`.

    ``barangay`` may be ``None`` (an orphaned request) — the defaults apply.
    ``warnings``, when a list is passed, collects one message per ignored
    fragment so the admin screen can explain why a saved value is not in
    effect. This function never raises: a broken blob must not take a queue
    down.
    """
    config = _defaults()
    raw = getattr(barangay, "workflow_config", None)
    if raw is None:
        return config
    if not isinstance(raw, dict):
        _warn(warnings, "Saved workflow configuration was not an object; defaults are in effect.")
        return config

    for key in sorted(set(raw) - CONFIG_KEYS):
        _warn(warnings, f"Ignored unsupported setting '{key}'.")

    labels = raw.get("status_labels")
    if isinstance(labels, dict):
        taken = {}
        for status in STATUSES:
            if status not in labels:
                continue
            value = labels[status]
            if not isinstance(value, str):
                _warn(warnings, f"Ignored non-text label for '{status}'.")
                continue
            text = value.strip()
            if not text or len(text) > MAX_LABEL_LENGTH:
                _warn(warnings, f"Ignored unusable label for '{status}'.")
                continue
            folded = text.casefold()
            if folded in taken:
                # Two statuses sharing a label makes the timeline ambiguous;
                # keep the canonical name for the later one instead.
                _warn(
                    warnings,
                    f"Ignored duplicate label '{text}' on '{status}' "
                    f"(already used by '{taken[folded]}').",
                )
                continue
            taken[folded] = status
            config["status_labels"][status] = text
        for status in sorted(set(labels) - set(STATUSES)):
            _warn(warnings, f"Ignored label for unknown status '{status}'.")
    elif labels is not None:
        _warn(warnings, "Ignored 'status_labels': it must be an object.")

    if "cancellation_enabled" in raw:
        value = raw["cancellation_enabled"]
        if isinstance(value, bool):
            config["cancellation_enabled"] = value
        else:
            _warn(warnings, "Ignored 'cancellation_enabled': it must be true or false.")

    pairs = raw.get("disabled_transitions")
    if isinstance(pairs, list):
        seen = []
        for entry in pairs:
            pair = _canonical_pair(entry)
            if pair is None:
                _warn(warnings, f"Ignored unusable disabled transition {entry!r}.")
                continue
            if pair not in seen:
                seen.append(pair)
        config["disabled_transitions"] = seen
    elif pairs is not None:
        _warn(warnings, "Ignored 'disabled_transitions': it must be a list.")

    remarks = raw.get("required_remarks")
    if isinstance(remarks, dict):
        for status, value in remarks.items():
            if status not in STATUSES or not isinstance(value, bool):
                _warn(warnings, f"Ignored required_remarks entry {status!r}.")
                continue
            config["required_remarks"][status] = value
    elif remarks is not None:
        _warn(warnings, "Ignored 'required_remarks': it must be an object.")
    # The floor is not negotiable, even for a hand-edited blob.
    for status in ALWAYS_REQUIRED_REMARKS:
        config["required_remarks"][status] = True

    return config


def _canonical_pair(entry):
    """``["Under Review", "Processing"]`` -> tuple, or None when unusable."""
    if not isinstance(entry, (list, tuple)) or len(entry) != 2:
        return None
    source, target = entry
    if not isinstance(source, str) or not isinstance(target, str):
        return None
    if source not in VALID_TRANSITIONS or target not in STATUSES:
        return None
    if target not in VALID_TRANSITIONS.get(source, set()):
        return None
    return (source, target)


# --------------------------------------------------------------------------
# effective lifecycle
# --------------------------------------------------------------------------

def effective_transitions(config) -> dict:
    """The canonical map minus disabled pairs and, when off, cancellation."""
    disabled = {tuple(pair) for pair in (config or {}).get("disabled_transitions") or []}
    cancel_on = bool((config or {}).get("cancellation_enabled", True))
    result = {}
    for source, targets in VALID_TRANSITIONS.items():
        kept = set()
        for target in targets:
            if (source, target) in disabled:
                continue
            if target == "Cancelled" and not cancel_on:
                continue
            kept.add(target)
        result[source] = kept
    return result


def label_for(config, status) -> str:
    """Configured label for ``status``, falling back to the canonical name."""
    labels = (config or {}).get("status_labels") or {}
    value = labels.get(status)
    return value if isinstance(value, str) and value.strip() else label_fallback(status)


def label_fallback(status) -> str:
    """The canonical name — used when no configuration is available."""
    return status or ""


def remarks_required(config, status) -> bool:
    """True when a move into ``status`` needs a remark."""
    if status in ALWAYS_REQUIRED_REMARKS:
        return True
    remarks = (config or {}).get("required_remarks") or {}
    return remarks.get(status) is True


def allowed_for(config, status) -> list:
    """Enabled next steps from ``status``, in canonical order.

    This is what the staff client renders buttons from: the server decides,
    the client never re-implements the map.
    """
    targets = effective_transitions(config).get(status, set())
    return [
        {
            "status": candidate,
            "label": label_for(config, candidate),
            "requires_remarks": remarks_required(config, candidate),
        }
        for candidate in STATUSES
        if candidate in targets
    ]


def refusal_message(config, current, target) -> str:
    """Why a move was refused, using the labels the staff member reads."""
    if target == "Cancelled" and not (config or {}).get("cancellation_enabled", True):
        return "Cancellation is not available in this barangay."
    source_label = label_for(config, current)
    target_label = label_for(config, target)
    canonical = target in VALID_TRANSITIONS.get(current, set())
    if canonical:
        return f"Cannot move from {source_label} to {target_label} in this barangay."
    return f"Cannot move from {source_label} to {target_label}."


# --------------------------------------------------------------------------
# write path (strict, saves nothing on error)
# --------------------------------------------------------------------------

def merge_config(base, patch) -> dict:
    """Merge a PATCH payload over the configuration currently in effect.

    ``status_labels`` and ``required_remarks`` merge per key, so a caller can
    rename one status without restating the other seven; the transition list
    and the cancellation flag replace wholesale because they are whole-value
    decisions. Unknown keys are carried through so :func:`validate_config`
    rejects them instead of dropping them silently.
    """
    if not isinstance(patch, dict):
        return patch
    merged = deepcopy(base)
    for key in ("status_labels", "required_remarks"):
        if key not in patch:
            continue
        value = patch[key]
        if isinstance(value, dict) and isinstance(merged.get(key), dict):
            merged[key].update(value)
        else:
            merged[key] = value
    for key in ("disabled_transitions", "cancellation_enabled"):
        if key in patch:
            merged[key] = patch[key]
    for key in set(patch) - CONFIG_KEYS:
        merged[key] = patch[key]
    return merged


def validate_config(raw, db, barangay_id) -> tuple:
    """Validate a proposed configuration.

    Returns ``(config, errors)``. ``errors`` is the field-level map the JSON
    envelope carries (``status_labels.Under Review``,
    ``disabled_transitions``, …); when it is non-empty the caller must not
    persist anything and ``config`` is ``None``.
    """
    if raw is None:
        raw = {}
    if not isinstance(raw, dict):
        return None, {"workflow_config": "Workflow configuration must be an object."}

    errors = {}
    config = _defaults()

    extra = sorted(set(raw) - CONFIG_KEYS)
    if extra:
        errors["workflow_config"] = (
            f"Unsupported setting(s): {', '.join(extra)}. "
            "Workflow configuration is data, not code."
        )

    _validate_labels(raw, config, errors)
    _validate_cancellation(raw, config, errors)
    _validate_disabled(raw, config, errors)
    _validate_remarks(raw, config, errors)

    if errors:
        return None, errors

    stranded = stranding_errors(db, barangay_id, config)
    if stranded:
        # Filed under the grid that caused it; every message names the status.
        errors["disabled_transitions"] = " ".join(item["message"] for item in stranded)
        return None, errors

    return config, {}


def _validate_labels(raw, config, errors) -> None:
    labels = raw.get("status_labels", {})
    if not isinstance(labels, dict):
        errors["status_labels"] = "Status labels must be an object."
        return
    for status in labels:
        if status not in STATUSES:
            errors[f"status_labels.{status}"] = "Unknown status."
    supplied = set()
    for status in STATUSES:
        if status not in labels:
            continue
        where = f"status_labels.{status}"
        value = labels[status]
        if not isinstance(value, str):
            errors[where] = "A label must be text."
            continue
        text = value.strip()
        if not text:
            errors[where] = "A label is required."
            continue
        if len(text) > MAX_LABEL_LENGTH:
            errors[where] = f"A label must be at most {MAX_LABEL_LENGTH} characters."
            continue
        supplied.add(status)
        config["status_labels"][status] = text

    # Duplicates are checked against the *effective* map, not just the entries
    # the caller sent: renaming "Under Review" to "Processing" collides with a
    # status the caller never mentioned. The error lands on the row the admin
    # edited, so the settings screen can point at it.
    groups = {}
    for status in STATUSES:
        groups.setdefault(config["status_labels"][status].casefold(), []).append(status)
    for statuses in groups.values():
        if len(statuses) < 2:
            continue
        edited = [s for s in statuses if s in supplied]
        for status in edited or statuses[1:]:
            others = [s for s in statuses if s != status]
            errors[f"status_labels.{status}"] = (
                f"That label is already used by {others[0]}."
            )


def _validate_cancellation(raw, config, errors) -> None:
    if "cancellation_enabled" not in raw:
        return
    value = raw["cancellation_enabled"]
    if not isinstance(value, bool):
        errors["cancellation_enabled"] = "Must be true or false."
        return
    config["cancellation_enabled"] = value


def _validate_disabled(raw, config, errors) -> None:
    if "disabled_transitions" not in raw:
        return
    pairs = raw["disabled_transitions"]
    if not isinstance(pairs, list):
        errors["disabled_transitions"] = "Disabled transitions must be a list of [from, to] pairs."
        return
    seen = []
    for index, entry in enumerate(pairs):
        where = f"disabled_transitions[{index}]"
        if not isinstance(entry, (list, tuple)) or len(entry) != 2:
            errors[where] = "Each entry must be a [from, to] pair."
            continue
        source, target = entry
        if not isinstance(source, str) or not isinstance(target, str):
            errors[where] = "Both statuses must be text."
            continue
        if source not in STATUSES or target not in STATUSES:
            errors[where] = "Both statuses must be canonical."
            continue
        if source in TERMINAL:
            errors[where] = f"{label_for(config, source)} is a final status and has no outgoing transitions."
            continue
        if target not in VALID_TRANSITIONS.get(source, set()):
            errors[where] = (
                f"There is no transition from {label_for(config, source)} "
                f"to {label_for(config, target)}."
            )
            continue
        pair = (source, target)
        if pair not in seen:
            seen.append(pair)
    config["disabled_transitions"] = [list(pair) for pair in seen]


def _validate_remarks(raw, config, errors) -> None:
    if "required_remarks" not in raw:
        return
    remarks = raw["required_remarks"]
    if not isinstance(remarks, dict):
        errors["required_remarks"] = "Required remarks must be an object."
        return
    for status, value in remarks.items():
        where = f"required_remarks.{status}"
        if status not in STATUSES:
            errors[where] = "Unknown status."
            continue
        if not isinstance(value, bool):
            errors[where] = "Must be true or false."
            continue
        if status == "Submitted":
            # False is the default and harmless; only *requiring* a remark on
            # the initial status is meaningless (nothing moves into it).
            if value:
                errors[where] = (
                    "Submitted is the initial status; no request moves into it."
                )
            continue
        if status in ALWAYS_REQUIRED_REMARKS and not value:
            errors[where] = (
                f"Remarks are always required when moving to {label_for(config, status)}."
            )
            continue
        config["required_remarks"][status] = value


# --------------------------------------------------------------------------
# the safety gate
# --------------------------------------------------------------------------

def stranding_errors(db, barangay_id, config) -> list:
    """Every reason this configuration would strand a request.

    Returns ``[{"status": ..., "message": ...}]``. Each message names the
    status so an admin can act on the refusal instead of guessing.

    Three checks (plan section 7.1):

    1. A status that currently holds active requests keeps at least one
       enabled outgoing transition.
    2. Every status reachable from ``Submitted`` still reaches an end state.
       Reachability, not just immediate successors: disabling
       ``Submitted -> Under Review`` strands the *next* submission even when
       nothing is ``Submitted`` today.
    3. ``Submitted`` itself keeps a path to ``Completed``/``Rejected``.
       Withdrawal is not a workflow: a queue where the only exit is
       cancellation is refused.
    """
    effective = effective_transitions(config)
    cancel_on = bool(config.get("cancellation_enabled", True))
    exits = set(WORKFLOW_TERMINALS) | ({"Cancelled"} if cancel_on else set())

    found = {}

    def add(status, message):
        found.setdefault(status, message)

    # 1. live requests keep an exit
    if db is not None and barangay_id is not None:
        rows = (
            db.query(DocumentRequest.status, func.count(DocumentRequest.id))
            .filter(DocumentRequest.barangay_id == barangay_id)
            .group_by(DocumentRequest.status)
            .all()
        )
        for status, count in rows:
            if not count or status not in STATUSES or status in TERMINAL:
                continue
            if not effective.get(status):
                add(
                    status,
                    f"{label_for(config, status)} still holds {count} active "
                    "request(s) and would have no remaining transition.",
                )

    # 2. everything reachable from Submitted keeps a path to an end state
    reachable = _reachable(effective, "Submitted")
    for status in ACTIVE_STATUSES:
        if status not in reachable:
            continue
        if not _can_reach(effective, status, exits):
            add(
                status,
                f"{label_for(config, status)} would have no path to a final "
                "status, so requests would be stranded there.",
            )

    # 3. the queue itself must still be able to finish, not only be withdrawn
    if not _can_reach(effective, "Submitted", WORKFLOW_TERMINALS):
        add(
            "Submitted",
            "Submitted would have no path to Completed or Rejected; "
            "every new request would be stranded.",
        )

    return [{"status": status, "message": message} for status, message in found.items()]


def _reachable(effective, start) -> set:
    seen = set()
    stack = [start]
    while stack:
        status = stack.pop()
        if status in seen:
            continue
        seen.add(status)
        stack.extend(effective.get(status, ()))
    return seen


def _can_reach(effective, start, targets) -> bool:
    if start in targets:
        return True
    seen = set()
    stack = [start]
    while stack:
        status = stack.pop()
        if status in targets:
            return True
        if status in seen:
            continue
        seen.add(status)
        stack.extend(effective.get(status, ()))
    return False


# --------------------------------------------------------------------------
# API payloads
# --------------------------------------------------------------------------

def settings_json(config) -> dict:
    """What ``GET /api/admin/barangay`` reports as ``workflow``.

    Includes the full canonical pair list with an ``enabled`` flag so the
    settings screen renders a grid from the server instead of re-deriving the
    transition map.
    """
    effective = effective_transitions(config)
    return {
        "status_labels": {status: label_for(config, status) for status in STATUSES},
        "cancellation_enabled": bool(config.get("cancellation_enabled", True)),
        "disabled_transitions": [list(pair) for pair in config.get("disabled_transitions") or []],
        "required_remarks": {status: remarks_required(config, status) for status in STATUSES},
        "statuses": [
            {
                "key": status,
                "label": label_for(config, status),
                "terminal": status in TERMINAL,
                "requires_remarks": remarks_required(config, status),
            }
            for status in STATUSES
        ],
        "pairs": [
            {
                "from": source,
                "to": target,
                "label_from": label_for(config, source),
                "label_to": label_for(config, target),
                "enabled": target in effective.get(source, set()),
            }
            for source in STATUSES
            for target in STATUSES
            if target in VALID_TRANSITIONS.get(source, set())
        ],
    }


def diff_summary(before, after) -> str:
    """A compact before/after line for the ``workflow.published`` audit row.

    Labels, disabled pairs, flags and remark changes — not the whole blob
    twice, which would make the audit list unreadable.
    """
    parts = []

    labels = []
    for status in STATUSES:
        old = label_for(before, status)
        new = label_for(after, status)
        if old != new:
            labels.append(f"{status}: '{old}' -> '{new}'")
    if labels:
        parts.append("labels " + ", ".join(labels))

    old_disabled = {tuple(pair) for pair in before.get("disabled_transitions") or []}
    new_disabled = {tuple(pair) for pair in after.get("disabled_transitions") or []}
    added = [pair for pair in after.get("disabled_transitions") or [] if tuple(pair) not in old_disabled]
    removed = [pair for pair in before.get("disabled_transitions") or [] if tuple(pair) not in new_disabled]
    if added:
        parts.append("disabled +" + ", ".join(f"{a}->{b}" for a, b in added))
    if removed:
        parts.append("enabled " + ", ".join(f"{a}->{b}" for a, b in removed))

    if bool(before.get("cancellation_enabled", True)) != bool(
        after.get("cancellation_enabled", True)
    ):
        parts.append(
            "cancellation " + ("on" if after.get("cancellation_enabled") else "off")
        )

    raised = [
        status
        for status in STATUSES
        if not remarks_required(before, status) and remarks_required(after, status)
    ]
    lowered = [
        status
        for status in STATUSES
        if remarks_required(before, status) and not remarks_required(after, status)
    ]
    if raised:
        parts.append("remarks required +" + ", ".join(raised))
    if lowered:
        parts.append("remarks optional " + ", ".join(lowered))

    return "; ".join(parts) or "No changes."
