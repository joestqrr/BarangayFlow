"""Drive the resident "request a document" flow in Chrome and capture screenshots.

Screenshots land in docs/screenshots/request-document-flow/.

Requires the API on :5000 and the release web build served on :8080
(`python -m http.server 8080` from build/web).

Flutter CanvasKit paints to a canvas, so every interaction goes through the
semantics tree: locate the node by its text, then click its centre with the
mouse (element.click() does not reach Flutter's gesture system).
"""
import re
import sys
import time
from pathlib import Path

from playwright.sync_api import sync_playwright

BASE = "http://localhost:8080"
OUT = Path(__file__).resolve().parent.parent / "docs" / "screenshots" / "request-document-flow"
EMAIL = "maria.santos@example.com"
# Demo credentials come from the checked-in demo script instead of a literal.
_docs = (Path(__file__).resolve().parent.parent / "docs" / "demo-script.md").read_text(encoding="utf-8")
PASSWORD = re.search(r"maria\.santos@example\.com`\s*/\s*`([^`]+)`", _docs).group(1)
DOC_TYPE = "Barangay Clearance Official certification"
PURPOSE = "Employment requirement"
REQUEST_TYPE = "Employment"


def nodes(page):
    out = []
    for el in page.query_selector_all("flt-semantics"):
        txt = re.sub(r"\s+", " ", (el.inner_text() or "").replace("\n", " ")).strip()
        if txt:
            out.append((txt, el.get_attribute("role"), el))
    return out


def dump(page, tag):
    print(f"--- {tag} ---")
    for txt, role, _ in nodes(page):
        if len(txt) < 90:
            print(f"  [{role}] {txt!r}")


def wait_for_text(page, pattern, timeout=20000):
    rx = re.compile(pattern, re.I)
    deadline = time.time() + timeout / 1000
    while time.time() < deadline:
        if any(rx.search(t) for t, _, _ in nodes(page)):
            return True
        page.wait_for_timeout(300)
    dump(page, f"missing {pattern!r}")
    raise RuntimeError(f"text never appeared: {pattern!r}")


def shot(page, name):
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / f"{name}.png"
    page.screenshot(path=str(path))
    print("shot ->", path.name)


def tap(page, el, wait=900):
    box = el.bounding_box()
    if not box:
        raise RuntimeError("element has no box")
    page.mouse.click(box["x"] + box["width"] / 2, box["y"] + box["height"] / 2)
    page.wait_for_timeout(wait)


def tap_text(page, pattern, role=None, timeout=20000, pick="smallest"):
    rx = re.compile(pattern, re.I)
    deadline = time.time() + timeout / 1000
    while time.time() < deadline:
        hits = [
            (0 if (role and r == role) else 1, len(t), el)
            for t, r, el in nodes(page)
            if rx.search(t)
        ]
        if hits:
            hits.sort(key=lambda h: (h[0], h[1]))
            errors = []
            for _, _, el in hits[:4]:
                try:
                    tap(page, el)
                    return True
                except Exception as exc:  # stale node, retry with next match
                    errors.append(str(exc))
            print("retry, errors:", errors[:2])
        page.wait_for_timeout(400)
    raise RuntimeError(f"tap_text failed for {pattern!r}")


def fill_fields(page, pairs):
    """Flutter web keeps a single live text-editing element, so read every
    field's box up front, then click each by coordinate and type."""
    boxes = {
        el.get_attribute("aria-label"): el.bounding_box()
        for el in page.query_selector_all("input[aria-label], textarea[aria-label]")
    }
    for label, value in pairs:
        box = boxes.get(label)
        if box is None:
            raise RuntimeError(f"field {label!r} not found; have {list(boxes)}")
        page.mouse.click(box["x"] + box["width"] / 2, box["y"] + box["height"] / 2)
        page.wait_for_timeout(400)
        page.keyboard.type(value, delay=12)
        page.wait_for_timeout(300)


def main(explore=False):
    with sync_playwright() as pw:
        browser = pw.chromium.launch(channel="chrome", headless=True)
        ctx = browser.new_context(
            viewport={"width": 402, "height": 874},
            device_scale_factor=2,
            is_mobile=True,
            has_touch=True,
        )
        page = ctx.new_page()
        page.goto(BASE, wait_until="load")
        page.wait_for_timeout(6000)
        page.wait_for_selector("flt-semantics-placeholder", timeout=60000)
        page.eval_on_selector("flt-semantics-placeholder", "el => el.click()")
        page.wait_for_timeout(1500)

        # ── setup: sign in as the demo resident (not part of the capture) ──
        fill_fields(page, [("you@example.com", EMAIL), ("Your password", PASSWORD)])
        tap_text(page, r"^Sign in$", role="button")
        wait_for_text(page, r"^Request a Document", timeout=25000)
        page.wait_for_timeout(2500)

        # 1. Home — the entry point of the flow
        dump(page, "home")
        shot(page, "01-home")

        # 2. Document catalog
        tap_text(page, r"^Request a Document", role="button")
        page.wait_for_timeout(2500)
        dump(page, "choose")
        shot(page, "02-choose-a-document")

        # 3. Requirements for the chosen type
        tap_text(page, rf"^{DOC_TYPE}", role="button")
        page.wait_for_timeout(2500)
        dump(page, "requirements")
        shot(page, "03-requirements")

        # 4. Request details form (step 1 of 2)
        tap_text(page, r"^Start request$", role="button")
        page.wait_for_timeout(2500)
        dump(page, "form")
        shot(page, "04-request-details-empty")

        fill_fields(page, [("e.g. Employment requirement", PURPOSE)])
        # The dropdown menu excludes semantics, so drive it from the keyboard:
        # the first item (Employment) is highlighted on open, Enter confirms.
        tap_text(page, r"^Select a request type$", role="button")
        page.wait_for_timeout(1000)
        page.keyboard.press("Enter")
        page.wait_for_timeout(1200)
        dump(page, "form filled")
        shot(page, "05-request-details-filled")

        # 5. Review step
        tap_text(page, r"^Review Request$", role="button")
        page.wait_for_timeout(2000)
        dump(page, "review")
        shot(page, "06-review")

        # 6. Submit -> success screen with the reference number
        tap_text(page, r"^Submit Request$", role="button")
        page.wait_for_timeout(4500)
        dump(page, "success")
        shot(page, "07-submitted")

        if explore:
            browser.close()
            return

        browser.close()


if __name__ == "__main__":
    main("--explore" in sys.argv)