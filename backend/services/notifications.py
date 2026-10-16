"""Notification dispatch seam (Phase 8 integration).

In-app Notification rows are authoritative and always written by the
workflow service. Push/email providers are pluggable: implement a provider
with a `send(notification)` method and register it with
`register_provider`. Nothing is wired by default — no paid service is
used without an explicit cost/privacy check (see docs/requirements.md §8).

Providers only ever receive the Notification row (id, title, body);
account secrets and tokens are never passed to them.
"""

import logging

logger = logging.getLogger("barangayflow.notifications")

_providers: dict[str, object] = {}


def register_provider(channel: str, provider: object) -> None:
    """Register a push/email provider. `provider` needs `send(notification)`."""
    if not hasattr(provider, "send"):
        raise ValueError("Provider needs a send(notification) method.")
    _providers[channel] = provider


def clear_providers() -> None:
    """Remove all providers (used by tests)."""
    _providers.clear()


def dispatch(notification) -> None:
    """Fan out one Notification row to registered providers (best-effort).

    In-app delivery already happened (the row is committed); a provider
    failure must never break the request workflow, so errors are logged
    with the notification id only — never bodies, tokens, or PII.
    """
    for channel, provider in list(_providers.items()):
        try:
            provider.send(notification)  # type: ignore[attr-defined]
        except Exception:  # noqa: BLE001 — providers are best-effort
            try:
                logger.warning(
                    "Notification provider %r failed for notification %s.",
                    channel,
                    getattr(notification, "id", "?"),
                )
            except Exception:  # noqa: BLE001 — logging must never break flow
                pass
