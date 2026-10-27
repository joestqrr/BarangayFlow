# One-off: retint the `logo_mark` layer inside assets/lottie/splash.json so its
# inner artwork matches assets/branding/logo_mark.svg (line-style barangay hall:
# roof gable + 3 pillars + teal flow wave on the primary tile) instead of the
# generic document icon. Layer position/scale/opacity animations are preserved.
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEST = ROOT / "assets/lottie/splash.json"

# Tile is 52x52 (spans -26..26 in layer space); brand viewBox is 160x160.
K = 52 / 160


def brand_point(x: float, y: float) -> list[float]:
    return [round(x * K - 26, 4), round(y * K - 26, 4)]


def straight_shape(name, points):
    return {
        "ty": "sh",
        "bm": 0,
        "hd": False,
        "nm": name,
        "d": 1,
        "ks": {
            "a": 0,
            "k": {
                "c": False,
                "i": [[0, 0]] * len(points),
                "o": [[0, 0]] * len(points),
                "v": points,
            },
        },
    }


def tr():
    return {
        "ty": "tr",
        "a": {"a": 0, "k": [0, 0]},
        "s": {"a": 0, "k": [100, 100]},
        "sk": {"a": 0, "k": 0},
        "p": {"a": 0, "k": [0, 0]},
        "r": {"a": 0, "k": 0},
        "sa": {"a": 0, "k": 0},
        "o": {"a": 0, "k": 100},
    }


def stroke_group(name, name_shape, points, color):
    stroke = {
        "ty": "st",
        "bm": 0,
        "hd": False,
        "nm": "stroke",
        "lc": 2,  # round caps (matches the SVG)
        "lj": 2,  # round joins
        "ml": 4,
        "o": {"a": 0, "k": 100},
        "w": {"a": 0, "k": round(8 * K, 4)},  # 8 viewBox units scaled to tile
        "c": {"a": 0, "k": color},
    }
    return {
        "ty": "gr",
        "bm": 0,
        "hd": False,
        "nm": name,
        "it": [straight_shape(name_shape, [brand_point(x, y) for x, y in points]), stroke, tr()],
    }


def bezier_shape(name, quads):
    """Chain of quadratic segments -> Lottie cubic bezier (2/3 conversion),
    matching the SVG's wave curvature. Lottie stores, for vertex k, `o[k]` =
    out-control of the segment leaving v[k] and `i[k]` = in-control of the
    segment arriving at v[k], both relative to that vertex."""
    v = [brand_point(*quads[0][0])]
    out = []
    inn = [[0, 0]]  # no segment arrives at the first vertex
    for j, (p0, cq, p1) in enumerate(quads):
        c1 = [p0[i] + 2 / 3 * (cq[i] - p0[i]) for i in (0, 1)]
        c2 = [p1[i] + 2 / 3 * (cq[i] - p1[i]) for i in (0, 1)]
        # brand_point(x,y) is linear, so offsets scale by K directly.
        out.append([round((c1[i] - p0[i]) * K, 4) for i in (0, 1)])
        inn.append([round((c2[i] - p1[i]) * K, 4) for i in (0, 1)])
        v.append(brand_point(*p1))
    out.append([0, 0])  # no segment leaves the last vertex
    return {
        "ty": "sh",
        "bm": 0,
        "hd": False,
        "nm": name,
        "d": 1,
        "ks": {"a": 0, "k": {"c": False, "i": inn, "o": out, "v": v}},
    }


WHITE = [1, 1, 1]
WAVE = [0.1765, 0.8314, 0.749]  # 2DD4BF

groups = [
    stroke_group("mark_roof", "roof", [(34, 58), (80, 30), (126, 58)], WHITE),
    *[
        stroke_group(
            f"mark_pillar{idx + 1}",
            "pillar",
            [(x, 72), (x, 104)],
            WHITE,
        )
        for idx, x in enumerate((52.0, 80.0, 108.0))
    ],
    {
        "ty": "gr",
        "bm": 0,
        "hd": False,
        "nm": "mark_wave",
        "it": [
            bezier_shape(
                "wave",
                [
                    ((30.0, 128.0), (42.5, 115.0), (55.0, 128.0)),
                    ((55.0, 128.0), (67.5, 141.0), (80.0, 128.0)),
                    ((80.0, 128.0), (92.5, 115.0), (105.0, 128.0)),
                    ((105.0, 128.0), (117.5, 141.0), (130.0, 128.0)),
                ],
            ),
            {
                "ty": "st",
                "bm": 0,
                "hd": False,
                "nm": "stroke",
                "lc": 2,
                "lj": 2,
                "ml": 4,
                "o": {"a": 0, "k": 100},
                "w": {"a": 0, "k": round(8 * K, 4)},
                "c": {"a": 0, "k": WAVE},
            },
            tr(),
        ],
    },
]


def main() -> None:
    d = json.loads(DEST.read_text())
    layer = next(l for l in d["layers"] if l.get("nm") == "logo_mark")
    tile = next(g for g in layer["shapes"] if g.get("nm") == "bg")
    # Group order is front-to-back; keep the tile behind the redrawn mark.
    layer["shapes"] = [*groups, tile]
    DEST.write_text(json.dumps(d, separators=(",", ":")))
    print("replaced logo_mark artwork with the brand mark")


if __name__ == "__main__":
    main()
