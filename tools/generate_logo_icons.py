# Rasterize the official BarangayFlow brand mark to every launcher-icon size
# the project ships: Android mipmaps, iOS appiconset, macOS appiconset, web
# (192/512 + maskable) and the Windows .ico.
#
# Geometry is copied 1:1 from assets/branding/barangayflow_logo_markWHITE.svg
# (viewBox 104x104): a -4 degree rotated 96x96 tile, corner radius 34, filled
# with the indigo gradient #4F46E5 -> #3B33B8, carrying white 4.6-unit rounded
# strokes — roof gable, three pillars, flow wave. Keep this file in sync with
# the SVG (the app renders the SVG itself through FlowLogoMark).
#
# Run: python tools/generate_logo_icons.py
from __future__ import annotations

import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

# viewBox is 104x104 with the tile centered on the origin.
VIEW_BOX = 104.0
TILE = 96.0
RADIUS = 34.0
STROKE = 4.6
ROTATE_DEG = -4.0                        # SVG `rotate(-4)` (clockwise on screen)

GRADIENT_FROM = (0x4F, 0x46, 0xE5)        # #4F46E5
GRADIENT_TO = (0x3B, 0x33, 0xB8)          # #3B33B8
WHITE = (255, 255, 255, 255)
IOS_BACKDROP = (255, 255, 255, 255)       # iOS rejects icons with alpha

ROOF = [(-25.0, -8.0), (0.0, -27.0), (25.0, -8.0), (-25.0, -8.0)]  # `...Z`
PILLARS_X = [-14.0, 0.0, 14.0]
PILLAR_Y = (0.0, 16.0)
WAVE_QUADS = [  # `M-27 25 q6.75 -6 13.5 0 t13.5 0 t13.5 0 t13.5 0`
    ((-27.0, 25.0), (-20.25, 19.0), (-13.5, 25.0)),
    ((-13.5, 25.0), (-6.75, 31.0), (0.0, 25.0)),
    ((0.0, 25.0), (6.75, 19.0), (13.5, 25.0)),
    ((13.5, 25.0), (20.25, 31.0), (27.0, 25.0)),
]

ICONS_ROOT = Path(__file__).resolve().parent.parent


def _quad_points(p0, c, p1, steps=32):
    pts = []
    for i in range(steps + 1):
        t = i / steps
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * c[0] + t ** 2 * p1[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * c[1] + t ** 2 * p1[1]
        pts.append((x, y))
    return pts


def wave_points():
    pts = [WAVE_QUADS[0][0]]
    for p0, c, p1 in WAVE_QUADS:
        pts.extend(_quad_points(p0, c, p1)[1:])
    return pts


def _gradient(px: int) -> Image.Image:
    """Diagonal #4F46E5 -> #3B33B8 ramp across the whole canvas."""
    # A linear ramp survives upscaling, so build it small and stretch it
    # instead of allocating float buffers at 2-4x icon resolution.
    gpx = min(px, 512)
    scale = gpx / VIEW_BOX
    yy, xx = np.mgrid[0:gpx, 0:gpx]
    # Gradient runs (-48,-48) -> (48,48) in viewBox units, i.e. along (1,1).
    t = (xx + yy - gpx + TILE * scale) / (2.0 * TILE * scale)
    t = np.clip(t, 0.0, 1.0).astype(np.float32)
    rgba = np.empty((gpx, gpx, 4), dtype=np.uint8)
    for channel in range(3):
        rgba[..., channel] = np.rint(
            GRADIENT_FROM[channel]
            + (GRADIENT_TO[channel] - GRADIENT_FROM[channel]) * t
        ).astype(np.uint8)
    rgba[..., 3] = 255
    grad = Image.fromarray(rgba, "RGBA")
    return grad if gpx == px else grad.resize((px, px), Image.BILINEAR)


def draw_mark(size: int, opaque: bool = False) -> Image.Image:
    """Official brand mark at `size` px; `opaque` bakes a white backdrop."""
    # 4x supersampling keeps the rotated tile edge smooth even at 1024.
    ss = 4
    px = size * ss
    scale = px / VIEW_BOX
    centre = px / 2.0

    mask = Image.new("L", (px, px), 0)
    half = TILE / 2.0 * scale
    ImageDraw.Draw(mask).rounded_rectangle(
        [centre - half, centre - half, centre + half, centre + half],
        radius=RADIUS * scale,
        fill=255,
    )
    canvas = Image.new("RGBA", (px, px), (0, 0, 0, 0))
    canvas.paste(_gradient(px), (0, 0), mask)
    d = ImageDraw.Draw(canvas)

    def pt(x: float, y: float) -> tuple[float, float]:
        return (centre + x * scale, centre + y * scale)

    def stroke(points, width: float = STROKE):
        """Round-capped, round-joined stroke in viewBox units.

        A round stroke is the Minkowski sum of its centerline with a disc, so
        stamping overlapping discs reproduces it exactly. PIL's own thick-line
        `joint="curve"` leaves hairline seams between segments, which show up
        as ticks across the wave — stamping has no seams at all.
        """
        pxs = [pt(x, y) for x, y in points]
        rad = width * scale / 2.0
        step = max(0.5, rad / 4.0)
        for (x0, y0), (x1, y1) in zip(pxs, pxs[1:]):
            length = math.hypot(x1 - x0, y1 - y0)
            n = max(1, int(length / step))
            for i in range(n):
                t = i / n
                x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
                d.ellipse([x - rad, y - rad, x + rad, y + rad], fill=WHITE)
        x, y = pxs[-1]
        d.ellipse([x - rad, y - rad, x + rad, y + rad], fill=WHITE)

    stroke(ROOF)
    for x in PILLARS_X:
        stroke([(x, PILLAR_Y[0]), (x, PILLAR_Y[1])])
    stroke(wave_points())

    # SVG rotate(-4) is counter-clockwise on screen; PIL rotates CCW for
    # positive angles. Everything above was drawn unrotated in the group's
    # local space, so rotating the composed canvas matches the SVG.
    canvas = canvas.rotate(-ROTATE_DEG, resample=Image.BICUBIC)

    if opaque:
        flat = Image.new("RGBA", canvas.size, IOS_BACKDROP)
        flat.alpha_composite(canvas)
        canvas = flat

    return canvas.resize((size, size), Image.LANCZOS)


def save(img: Image.Image, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    img.save(dest)
    print(f"wrote {dest.relative_to(ICONS_ROOT)} ({img.size[0]}px)")


def main() -> None:
    # web: square + maskable (the mark already sits inside the safe zone)
    for name, sz in [
        ("web/icons/Icon-192.png", 192),
        ("web/icons/Icon-512.png", 512),
        ("web/icons/Icon-maskable-192.png", 192),
        ("web/icons/Icon-maskable-512.png", 512),
        ("web/favicon.png", 32),
    ]:
        save(draw_mark(sz), ICONS_ROOT / name)

    # iOS appiconset — opaque, square; iOS applies the rounded mask itself.
    # Sizes come straight from Contents.json so the names always line up.
    appiconset = ICONS_ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    manifest = json.loads((appiconset / "Contents.json").read_text())
    done: dict[str, int] = {}
    for image in manifest["images"]:
        name = image["filename"]
        if name in done:
            continue
        points = float(image["size"].split("x")[0])
        px = round(points * int(image["scale"].rstrip("x")))
        done[name] = px
        save(draw_mark(px, opaque=True), appiconset / name)

    # macOS appiconset
    for sz in [16, 32, 64, 128, 256, 512, 1024]:
        save(draw_mark(sz), ICONS_ROOT / f"macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{sz}.png")

    # android mipmaps: mdpi 48, hdpi 72, xhdpi 96, xxhdpi 144, xxxhdpi 192
    for folder, sz in [
        ("mipmap-mdpi", 48), ("mipmap-hdpi", 72), ("mipmap-xhdpi", 96),
        ("mipmap-xxhdpi", 144), ("mipmap-xxxhdpi", 192),
    ]:
        save(draw_mark(sz), ICONS_ROOT / f"android/app/src/main/res/{folder}/ic_launcher.png")

    # windows .ico: [16..256]
    ico_sizes = [16, 24, 32, 48, 64, 128, 256]
    dest = ICONS_ROOT / "windows/runner/resources/app_icon.ico"
    draw_mark(256).save(dest, sizes=[(s, s) for s in ico_sizes])
    print(f"wrote {dest.relative_to(ICONS_ROOT)} ({len(ico_sizes)} sizes)")


if __name__ == "__main__":
    main()
