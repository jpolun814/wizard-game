"""Draws art/ui/mirror_frame.png (280 x 432): the gothic pointed-arch Magic Mirror frame
for LikenessPanel, matching the waiting room's magic_mirror.png (black iron, beaded silver,
side thorns, crescent moon peak, teardrop finial, deep seafoam-green misty glass).

Run with: uv run --offline --isolated --with pillow --with numpy python tools/make_mirror_frame.py
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
W, H = 280, 480

IRON_DARK = (24, 20, 34, 255)
IRON = (36, 32, 48, 255)
IRON_LIGHT = (76, 70, 98, 255)
SILVER_DARK = (92, 100, 124, 255)
SILVER_MID = (156, 166, 188, 255)
SILVER = (218, 228, 240, 255)
GOLD_HINT = (196, 168, 106, 255)


def arch(inset: float) -> list[tuple[float, float]]:
    """Pointed gothic arch outline `inset` pixels inside the outer iron edge."""
    left = 24.0 + inset
    right = (W - 25.0) - inset
    base = 432.0 - inset
    spring = 214.0
    span = right - left
    curve = []
    steps = 48
    for i in range(steps + 1):
        x = left + (span * 0.5) * (i / steps)
        y = spring - math.sqrt(max(span * span - (right - x) ** 2, 0.0)) * 0.80
        curve.append((x, y))
    return [(left, base)] + curve + [(left + right - x, y) for x, y in reversed(curve[:-1])] + [(right, base)]


def build() -> Image.Image:
    yy, xx = np.mgrid[0:H, 0:W]
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    # Outer drop rim shadow for depth against the panel background
    d.polygon(arch(-3), fill=(10, 6, 18, 180))

    # Side thorns echoing magic_mirror.png
    for side, x_edge in ((-1, 24), (1, W - 25)):
        for y in (256, 334, 392):
            d.polygon(
                [
                    (x_edge, y - 18),
                    (x_edge + side * 19, y - 22),
                    (x_edge + side * 8, y - 7),
                    (x_edge, y + 8),
                ],
                fill=IRON,
            )
            d.line([(x_edge, y - 16), (x_edge + side * 17, y - 21)], fill=IRON_LIGHT, width=2)
            d.line([(x_edge, y + 6), (x_edge + side * 7, y - 7)], fill=IRON_DARK, width=2)

    # Layered iron & silver pointed arch molding
    d.polygon(arch(0), fill=IRON_DARK)
    d.polygon(arch(2), fill=IRON)
    d.line(arch(3), fill=IRON_LIGHT, width=2)
    d.polygon(arch(8), fill=SILVER_DARK)
    d.polygon(arch(11), fill=SILVER_MID)
    # Bright top-left lit silver bevel
    silver_pts = arch(11)
    d.line(silver_pts[: len(silver_pts) // 2 + 4], fill=SILVER, width=2)
    d.polygon(arch(16), fill=IRON_DARK)
    d.polygon(arch(18), fill=IRON)

    # Beaded silver rivets along the iron band
    bead_pts = arch(5)
    for i in range(2, len(bead_pts) - 2, 5):
        bx, by = int(round(bead_pts[i][0])), int(round(bead_pts[i][1]))
        d.rectangle([bx - 1, by - 1, bx + 1, by + 1], fill=SILVER_MID)
        d.point((bx - 1, by - 1), fill=SILVER)

    # Subtle bottom pedestal plinth under the glass
    d.rectangle([42, 424, W - 43, 438], fill=IRON_DARK)
    d.rectangle([46, 426, W - 47, 434], fill=SILVER_DARK)
    d.line([(48, 427), (W - 49, 427)], fill=SILVER_MID, width=1)

    # Mask for the glass interior
    hole = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(hole).polygon(arch(22), fill=(255, 255, 255, 255))
    inside = np.array(hole)[..., 3] > 0

    arr = np.array(im)
    # Deep seafoam-green darkened gothic glass with soft radial glow behind the wizard
    cx, cy = W * 0.5, 288.0
    dist = np.hypot((xx - cx) / 108.0, (yy - cy) / 160.0)
    radial = np.clip(1.0 - dist, 0.0, 1.0)
    # Soft Bayer 4x4 dithering on the glass gradient
    bayer = np.array([
        [0, 8, 2, 10],
        [12, 4, 14, 6],
        [3, 11, 1, 9],
        [15, 7, 13, 5],
    ], dtype=float) / 16.0 - 0.5
    dith = bayer[yy & 3, xx & 3] * 0.08
    g_val = np.clip(radial + dith, 0.0, 1.0)

    ramp = np.array([
        [10, 28, 34],
        [14, 42, 48],
        [19, 58, 64],
        [26, 78, 82],
        [34, 98, 98],
    ], dtype=np.uint8)
    idx = np.clip((g_val * (len(ramp) - 1)).astype(int), 0, len(ramp) - 1)
    for c in range(3):
        arr[..., c] = np.where(inside, ramp[idx, c], arr[..., c])
    arr[..., 3] = np.where(inside, 232, arr[..., 3])

    # Faint diagonal glass sheen, gently dithered at its ends
    sheen_fade = np.clip(1.0 - np.abs(yy - 210.0) / 56.0, 0.0, 1.0)
    sheen = inside & (np.abs((xx + (yy - 48) * 0.55) - 196.0) < 4.5 * sheen_fade) & (sheen_fade > (bayer[yy & 3, xx & 3] + 0.5))
    arr[sheen] = (54, 114, 112, 236)
    sheen2 = inside & (np.abs((xx + (yy - 48) * 0.55) - 210.0) < 1.8 * sheen_fade) & (sheen_fade > (bayer[yy & 3, xx & 3] + 0.6))
    arr[sheen2] = (86, 158, 150, 240)

    # Subtle stone floor ledge inside the bottom of the arch so the wizard stands solidly
    floor_top = 390
    ledge_mask = inside & (yy >= floor_top)
    arr[ledge_mask] = (24, 20, 34, 248)
    rim_mask = inside & (yy >= floor_top) & (yy < floor_top + 2)
    arr[rim_mask] = (72, 92, 104, 255)
    # Subtle stone slab seams
    seam_y = yy - floor_top
    for sx in (76, 118, 162, 204):
        seam = inside & (yy >= floor_top + 2) & (np.abs((xx + seam_y * 0.35) - sx) < 1.0)
        arr[seam] = (14, 10, 22, 255)

    im = Image.fromarray(arr)
    d = ImageDraw.Draw(im)

    # Crisp dark bevel inside the glass rim
    d.line(arch(22), fill=(8, 22, 28, 255), width=2)

    # Crescent moon crest at the peak
    peak = int(min(y for _, y in arch(0)))
    mx = W // 2
    d.rectangle([mx - 3, peak - 12, mx + 3, peak + 4], fill=SILVER_DARK)
    d.rectangle([mx - 1, peak - 10, mx + 1, peak + 2], fill=SILVER_MID)
    moon = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    md = ImageDraw.Draw(moon)
    md.ellipse([mx - 22, peak - 44, mx + 22, peak - 2], fill=SILVER_MID)
    md.ellipse([mx - 19, peak - 56, mx + 19, peak - 14], fill=(0, 0, 0, 0))
    im.alpha_composite(moon)
    d = ImageDraw.Draw(im)
    d.arc([mx - 21, peak - 43, mx + 21, peak - 3], 35, 145, fill=SILVER, width=2)
    # Small gold pin star in the crescent cradle
    d.line([(mx - 4, peak - 24), (mx + 4, peak - 24)], fill=GOLD_HINT, width=1)
    d.line([(mx, peak - 28), (mx, peak - 20)], fill=GOLD_HINT, width=1)
    d.point((mx, peak - 24), fill=(255, 240, 198, 255))

    # Silver teardrop finial at the base
    d.rectangle([mx - 12, 432, mx + 12, 440], fill=SILVER_MID)
    d.polygon([(mx - 9, 440), (mx + 9, 440), (mx + 4, 460), (mx, 470), (mx - 4, 460)], fill=SILVER_DARK)
    d.line([(mx - 5, 442), (mx - 1, 464)], fill=SILVER, width=2)
    d.polygon([(mx - 2, 444), (mx + 2, 444), (mx, 456)], fill=(64, 152, 148, 255))

    return im


if __name__ == "__main__":
    out_path = os.path.join(ROOT, "art", "ui", "mirror_frame.png")
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    img = build()
    img.save(out_path)
    print("wrote", out_path, img.size)
