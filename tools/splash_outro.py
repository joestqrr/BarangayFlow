# Author a staggered outro into assets/lottie/splash.json (comp stays 252
# frames @60fps = 4.2s, so the splash_test duration gate is untouched):
#   1. seal_check still pops once at the end (gentle pulse ~frames 218-234);
#   2. every content layer then exits on its own beat — a staggered dissolving
#      wave — instead of one full-frame fade. Timeline bits (labels, nodes,
#      flow_line) go first in the artwork's left-to-right story order, then
#      chip -> doc_card with the seal sliding out after its pulse, then
#      tagline -> title -> logo_mark. The brand leaves last; by frame 250
#      only the canvas-tone bg remains, so the handoff lands on a plain page.
#
# The old approach (a full-canvas `outro_fade` veil, frames 216-248) was
# replaced: a veil going opaque mid-stagger washes the per-layer fades out,
# making the stagger invisible. If an older splash.json still carries the
# veil layer, this script strips it (idempotent migration).
#
# Exit keyframes must NOT use a hold (`h: 1`): a hold pins THIS keyframe's
# value until the next keyframe, which turns the fade into an instant pop
# (the same bug the original veil fade had in its last 4 frames). The pre-exit
# hold you want comes free — a track holds its last keyframe's value until
# the next keyframe anyway.
#
# Exit fades reuse the veil's balanced ease-in-out (o x 0.42 / y 0,
# i x 0.58 / y 1). The artwork's default motion curve (o x 0.16 / y 1)
# accelerates so fast a 10-frame drop reads as a blink; exits want a soft
# landing so each layer starts dissolving before it's clearly "gone".
#
# To eyeball rendered frames, run tools/gen_outro_check.py and open
# tools/outro_check.html in a browser (window.seek(frame)); it plays the
# inlined animation with lottie-web, independent of Flutter tooling.
# Idempotent: running twice won't double-apply. Run:
# python tools/splash_outro.py
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEST = ROOT / "assets/lottie/splash.json"

# Smooth ease-in-out pair used by the artwork itself.
EASE = {"o": {"x": [0.16], "y": [1]}, "i": {"x": [0.3], "y": [1]}}
OUTRO_START = 216.0
OP = 252.0

# Background must match the app canvas (AppTokens.canvas), not pure white,
# so the staggered exit lands on the same tone the home screen shows.
CANVAS = [round(0xF6 / 255, 4), round(0xF5 / 255, 4), round(0xF1 / 255, 4)]
CANVAS_HEX = "#F6F5F1"

# Balanced ease-in-out for exits: soft enough that a ~10-frame fade reads as
# a dissolve, not a blink. (Same curve the old veil fade used — it was proven
# in this doc against the seal pulse already.)
EXIT_EASE = {"o": {"x": [0.42], "y": [0]}, "i": {"x": [0.58], "y": [1]}}

# Staggered exit plan per layer: (fade start, fade end, scale-to). A scale
# target of None means fade only; shape layers also shrink to 94% as they go,
# echoing their scale-in entrances without competing with the seal pulse.
#
# Beat order:
#   * flow_line + labels/nodes wave left-to-right (the story dissolves ahead
#     of its frame), tint_band follows the nodes;
#   * chip_release pops off the card, doc_card and the just-pulsed seal fade;
#   * text chrome goes bottom-up (tagline -> title) and logo_mark last.
EXITS: dict[str, tuple[float, float, float | None]] = {
    "flow_line": (206.0, 220.0, None),
    "lbl1": (208.0, 218.0, None),
    "node_submitted": (208.0, 220.0, 94.0),
    "lbl2": (212.0, 222.0, None),
    "node_review": (212.0, 224.0, 94.0),
    "lbl3": (216.0, 226.0, None),
    "node_ready": (216.0, 228.0, 94.0),
    "tint_band": (218.0, 230.0, None),
    "chip_attachment": (226.0, 238.0, 94.0),
    "doc_card": (230.0, 244.0, None),
    "tagline": (232.0, 244.0, None),
    "title": (236.0, 248.0, None),
    "seal_check": (236.0, 246.0, None),
    "logo_mark": (240.0, 250.0, None),
}


def _kf(t: float, s: list, ease: dict | None) -> dict:
    kf = {"t": t, "s": s}
    if ease is not None:
        kf["o"] = ease["o"]
        kf["i"] = ease["i"]
    return kf


def add_exit_fade(opacity: dict, start: float, end: float) -> bool:
    """Append a hold-then-dissolve exit (base opacity -> 0) to a layer.

    Handles both a static opacity and an existing keyframe track trivially:
    exit keyframes are appended after the last one, so every frame before
    `start` is untouched. No hold flags — see module notes.
    """
    if opacity.get("a") == 0:
        base = opacity["k"][0] if isinstance(opacity["k"], list) else opacity["k"]
        opacity["a"] = 1
        opacity["k"] = [_kf(start, [base], EXIT_EASE), _kf(end, [0], None)]
        return True
    keys = opacity["k"]
    if any(k["t"] == start for k in keys):
        return False
    keys.append(_kf(start, [keys[-1]["s"][0]], EXIT_EASE))
    keys.append(_kf(end, [0], None))
    return True


def add_exit_scale(scale: dict, start: float, end: float, target: float) -> bool:
    """Shrink the layer to `target`% over start..end (values keep their dims)."""
    if scale.get("a") == 0:
        s = scale["k"]
        spot = list(s)
        prop_track = [_kf(start, spot, EXIT_EASE)]
    else:
        keys = scale["k"]
        if any(k["t"] == start for k in keys):
            return False
        spot = list(keys[-1]["s"])
        prop_track = keys
        prop_track.append(_kf(start, spot, EXIT_EASE))
    shrink = [spot[0] * target / 100.0, spot[1] * target / 100.0, *spot[2:]]
    prop_track.append(_kf(end, shrink, None))
    scale["a"] = 1
    scale["k"] = prop_track
    return True


def main() -> None:
    d = json.loads(DEST.read_text())
    layers = d["layers"]

    # 0) Background parity + strip the old single-fade veil if a previous run
    #    left it behind — the staggered exits replace it entirely.
    for layer in layers:
        if (
            layer["nm"] == "bg"
            and layer.get("ty") == 1
            and str(layer.get("sc", "")).lower() == "#ffffff"
        ):
            layer["sc"] = CANVAS_HEX
    if any(layer["nm"] == "outro_fade" for layer in layers):
        layers = [layer for layer in layers if layer["nm"] != "outro_fade"]
        d["layers"] = layers
        print("removed old outro_fade veil layer")

    # 1) Seal pulse — extend the existing seal_check scale keyframe chain with
    #    a gentle pop inserted before the final hold at 252. Unmoved from the
    #    original outro authoring; the haptic tick keys off frame 226.
    seal = next(l for l in layers if l["nm"] == "seal_check")
    scale = seal["ks"]["s"]["k"]
    already = any(k["t"] == 226 for k in scale)
    if not already:
        keep = [k for k in scale if k["t"] < 216]
        final = [k for k in scale if k["t"] > OUTRO_START]
        out_scale = [
            *keep,
            {"t": 218, "s": [100, 100, 100], "o": EASE["o"], "i": EASE["i"]},
            {"t": 226, "s": [106, 106, 100], "o": EASE["o"], "i": EASE["i"]},
            {"t": 234, "s": [100, 100, 100], "o": EASE["o"], "i": EASE["i"]},
            *final,
        ]
        seal["ks"]["s"]["k"] = out_scale

    # 2) Staggered per-layer exits (skip layers the plan covers twice).
    for name, (start, end, target) in EXITS.items():
        layer = next(l for l in layers if l["nm"] == name)
        if add_exit_fade(layer["ks"]["o"], start, end):
            if target is not None and add_exit_scale(layer["ks"]["s"], start, end, target):
                print(f"exit fade+scale {name} {start}-{end}")
            else:
                print(f"exit fade {name} {start}-{end}")

    DEST.write_text(json.dumps(d, separators=(",", ":")))
    print("staggered outro written (seal pulse + per-layer exit wave)")


if __name__ == "__main__":
    main()
