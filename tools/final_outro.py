# Author a staggered outro into assets/lottie/barangayflow_splashFINAL WHITE.json
# (comp stays 240 frames @60fps = 4.0s, so the splash_test duration gate is
# untouched):
#   every content layer exits on its own beat — a staggered dissolving wave —
#   instead of freezing on the final lockup. Without this the artwork plays to
#   frame 216, holds STATIC for 24 frames, and only then crossfades: a dead
#   ~0.9s of stillness. With it, ambient bits (blooms, orbits) leave first,
#   then doc cards and the tracker, then mark + wordmark + tagline last; by
#   frame 240 only the canvas-tone bg (#FBFAF8 = AppTokens.phoneBg) remains,
#   so the handoff crossfade lands on a plain page with no freeze.
#
# Same rules as the earlier tools/splash_outro.py (which authored the old
# splash.json, since replaced by this FINAL asset):
#   * Exit keyframes must NOT use a hold (`h: 1`) — a hold pins the value and
#     turns the fade into an instant pop.
#   * Exit fades use the balanced ease-in-out (o x 0.42 / y 0, i x 0.58 / y 1);
#     the artwork's default curve (o x 0.16 / y 1) reads as a blink.
#   * bg is never touched: the handoff tone parity is the whole point.
#
# Idempotent: running twice won't double-apply. Run:
#   python tools/final_outro.py
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEST = ROOT / "assets/lottie/barangayflow_splashFINAL WHITE.json"

# Balanced ease-in-out for exits: soft enough that a ~12-frame fade reads as
# a dissolve, not a blink.
EXIT_EASE = {"o": {"x": [0.42], "y": [0]}, "i": {"x": [0.58], "y": [1]}}

# Staggered exit plan per layer: (fade start, fade end, scale-to). A scale
# target of None means fade only; layers with a scale entrance (blooms, mark,
# mark shadow) also shrink to 94% as they go, echoing how they arrived.
#
# Beat order — the scene dissolves back-to-front, brand leaves last:
#   * ambient blooms go first (orange -> lilac -> floor), then the orbits;
#   * doc cards and the settled tracker follow;
#   * mark + its shadow leave together, then wordmark, tagline last.
EXITS: dict[str, tuple[float, float, float | None]] = {
    "bloom orange": (214.0, 226.0, 94.0),
    "bloom lilac": (216.0, 228.0, 94.0),
    "bloom floor": (218.0, 230.0, 94.0),
    "orbits": (220.0, 232.0, None),
    "doc back": (222.0, 234.0, None),
    "doc front": (224.0, 236.0, None),
    "tracker": (226.0, 238.0, None),
    "mark shadow": (226.0, 239.0, 94.0),
    "mark": (226.0, 239.0, 94.0),
    "wordmark": (229.0, 240.0, None),
    "tagline": (231.0, 240.0, None),
}


def _kf(t: float, s: list, ease: dict | None) -> dict:
    kf = {"t": t, "s": s}
    if ease is not None:
        kf["o"] = ease["o"]
        kf["i"] = ease["i"]
    return kf


def add_exit_fade(opacity: dict, start: float, end: float) -> bool:
    """Append a hold-then-dissolve exit (base opacity -> 0) to a layer.

    Handles both a static opacity and an existing keyframe track: exit
    keyframes are appended after the last one, so every frame before `start`
    is untouched. No hold flags — see module notes.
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
    d = json.loads(DEST.read_text(encoding="utf-8"))
    layers = d["layers"]

    applied = 0
    for name, (start, end, target) in EXITS.items():
        layer = next(l for l in layers if l["nm"] == name)
        if add_exit_fade(layer["ks"]["o"], start, end):
            applied += 1
            if target is not None and add_exit_scale(
                layer["ks"]["s"], start, end, target
            ):
                print(f"exit fade+scale {name} {start}-{end}")
            else:
                print(f"exit fade {name} {start}-{end}")

    DEST.write_text(json.dumps(d, separators=(",", ":")), encoding="utf-8")
    print(
        f"staggered outro written ({applied}/{len(EXITS)} layers) — "
        "handoff now lands on the bare canvas tone"
    )


if __name__ == "__main__":
    main()
