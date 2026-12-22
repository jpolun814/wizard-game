"""Generate ginormous world-tree jungle assets at 1:1 world pixel size.

Outputs into art/props/jungle/:
  - trunk_base_a.png, trunk_base_b.png     (448 x 256)  cathedral buttress roots (~210px shaft)
  - trunk_mid_a.png, trunk_mid_b.png       (256 x 256)  seamless colossal bark shaft (~210px wide)
  - bough_{short,mid,long,curved,rising,drooping}.png  mossy limbs, shaped as JungleTree.BOUGHS
  - canopy_crown_a.png, canopy_crown_b.png (704 x 288)  sweeping treetop arena; deck y = 64
  - swamp_mud.png                          (128 x  40)  seamless glossy wet jungle mud
"""

from __future__ import annotations

import math
import random
from pathlib import Path
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "art" / "props" / "jungle"

TRANSPARENT = (0, 0, 0, 0)

# Bark ramp (deep charcoal-espresso -> warm moonlit umber)
BARK_OUTLINE = (10, 8, 7, 255)
BARK_DEEP = (20, 15, 12, 255)
BARK_DARK = (34, 25, 19, 255)
BARK_MID = (52, 39, 29, 255)
BARK_LIGHT = (74, 56, 40, 255)
BARK_RIM = (98, 79, 57, 255)

# Moss ramp (dark muted olive -> soft sage crest)
MOSS_DARK = (18, 36, 22, 255)
MOSS_MID = (32, 60, 32, 255)
MOSS_LIGHT = (52, 90, 44, 255)
MOSS_RIM = (82, 124, 64, 255)

# Foliage ramp (deepest canopy shadow -> moonlit emerald leaf tip)
LEAF_OUTLINE = (8, 16, 13, 255)
LEAF_DEEP = (13, 28, 21, 255)
LEAF_DARK = (21, 46, 32, 255)
LEAF_MID = (34, 72, 46, 255)
LEAF_LIGHT = (54, 102, 62, 255)
LEAF_RIM = (84, 136, 82, 255)

# Wet swamp mud ramp
MUD_DEEP = (14, 12, 9, 255)
MUD_DARK = (26, 22, 15, 255)
MUD_MID = (42, 35, 23, 255)
MUD_OLIVE = (52, 54, 32, 255)
MUD_SHEEN = (92, 108, 72, 255)
MUD_SPEC = (136, 156, 108, 255)


def put(img: Image.Image, x: int, y: int, col: tuple[int, int, int, int]) -> None:
    if 0 <= x < img.width and 0 <= y < img.height:
        img.putpixel((x, y), col)


def get_a(img: Image.Image, x: int, y: int) -> int:
    if 0 <= x < img.width and 0 <= y < img.height:
        return img.getpixel((x, y))[3]
    return 0


def add_outline(img: Image.Image, col: tuple[int, int, int, int]) -> None:
    pts = []
    for y in range(img.height):
        for x in range(img.width):
            if get_a(img, x, y) == 0:
                if (
                    get_a(img, x - 1, y) > 0
                    or get_a(img, x + 1, y) > 0
                    or get_a(img, x, y - 1) > 0
                    or get_a(img, x, y + 1) > 0
                ):
                    pts.append((x, y))
    for x, y in pts:
        img.putpixel((x, y), col)


def draw_leaf_cluster(
    img: Image.Image,
    cx: float,
    cy: float,
    rx: float,
    ry: float,
    rng: random.Random,
    bright: float = 0.0,
    seed: float = 0.0,
) -> None:
    for y in range(max(0, int(cy - ry - 5)), min(img.height, int(cy + ry + 5))):
        for x in range(max(0, int(cx - rx - 5)), min(img.width, int(cx + rx + 5))):
            dx = (x - cx) / max(1.0, rx)
            dy = (y - cy) / max(1.0, ry)
            ang = math.atan2(dy, dx)
            scallop = (
                math.sin(ang * 5.0 + seed) * 0.11
                + math.cos(ang * 9.0 - seed * 1.7) * 0.07
                + math.sin(x * 0.25 + y * 0.19) * 0.06
            )
            d = dx * dx + dy * dy
            if d > 1.0 + scallop:
                continue
            tone = -dy * 0.85 - dx * 0.26 + bright + rng.uniform(-0.18, 0.18)
            leaf_bit = math.sin(x * 0.48 + y * 0.36 + seed) * math.cos(x * 0.27 - y * 0.55)
            if (dy < -0.52 and d > 0.56 and leaf_bit > 0.05) or (dy < -0.25 and leaf_bit > 0.62 and bright > -0.1):
                col = LEAF_RIM
            elif tone > 0.50 or (tone > 0.26 and leaf_bit > 0.35):
                col = LEAF_LIGHT
            elif tone > 0.02:
                col = LEAF_MID
            elif tone > -0.46:
                col = LEAF_DARK
            else:
                col = LEAF_DEEP
            put(img, x, y, col)


def bark_pixel(
    x: int,
    y: int,
    left: int,
    right: int,
    rng: random.Random,
    seam_period: int = 0,
    phase_off: float = 0.0,
) -> tuple[int, int, int, int]:
    w = max(1, right - left)
    u = (x - left) / w
    p = (y / seam_period) * math.tau if seam_period > 0 else y * 0.045
    furrow = (
        math.sin(x * 0.16 + math.sin(p + phase_off) * 1.7)
        + 0.55 * math.sin(x * 0.36 - math.cos(p * 2.0 + phase_off) * 1.0)
        + 0.25 * math.sin(x * 0.72 + (p * 2.0 if seam_period > 0 else y * 0.05))
    )
    shade = 0.0
    if u < 0.06:
        shade -= 1.0
    elif u < 0.22:
        shade += 1.05
    elif u < 0.46:
        shade += 0.22
    elif u > 0.80:
        shade -= 1.25
    elif u > 0.62:
        shade -= 0.55
    val = shade + furrow * 0.65 + rng.uniform(-0.14, 0.14)
    if u < 0.12 and furrow > 0.45:
        return BARK_RIM
    if val > 0.90:
        return BARK_LIGHT
    if val > 0.14:
        return BARK_MID
    if val > -0.60:
        return BARK_DARK
    return BARK_DEEP


def draw_moss_drape(
    img: Image.Image, x: int, y_start: int, length: int, width: int, rng: random.Random
) -> None:
    for dy in range(length):
        t = dy / max(1, length - 1)
        w = max(1, round(width * (1.0 - t * 0.78)))
        sway = round(math.sin(dy * 0.28 + x * 0.22) * (1.2 if dy > 4 else 0.0))
        for dx in range(-(w // 2), (w + 1) // 2):
            if dy <= 2 and dx <= 0:
                col = MOSS_LIGHT
            elif t < 0.44:
                col = MOSS_MID if rng.random() < 0.8 else MOSS_LIGHT
            elif t < 0.78:
                col = MOSS_DARK
            else:
                col = LEAF_DEEP
            put(img, x + dx + sway, y_start + dy, col)


# what the lengths of trunk share, so that any one stacks seamlessly on any other
SWAY, PHASE = 5.0, 0.0


def build_trunk_mid(seed: int, knot_xy: tuple[int, int]) -> Image.Image:
    rng = random.Random(seed)
    img = Image.new("RGBA", (256, 256), TRANSPARENT)
    cx = 128
    phase_off, sway_amp, vine_dir = PHASE, SWAY, 1
    for y in range(256):
        t = y / 256.0 * math.tau
        shift = round(math.sin(t) * sway_amp)
        half_w = 104 + round(math.sin(t * 2.0 + phase_off) * 4.5)
        left = cx + shift - half_w
        right = cx + shift + half_w
        for x in range(left, right + 1):
            put(img, x, y, bark_pixel(x, y, left, right, rng, seam_period=256, phase_off=phase_off))
        if (y + seed) % 41 < 4:
            side = -1 if ((y + seed) // 41) % 2 == 0 else 1
            ex = (left - 1) if side < 0 else (right + 1)
            put(img, ex, y, BARK_DARK if side > 0 else BARK_MID)
            put(img, ex + side, y, BARK_OUTLINE)

    # Heavy moss blankets hugging the lit flank
    for my, mh in ((48, 48), (168, 60)):
        for y in range(my - mh // 2, my + mh // 2):
            t = abs(y - my) / max(1.0, mh * 0.5)
            mw = max(2, round((1.0 - t * t) * 20.0 + math.sin(y * 0.35 + seed) * 3.5))
            shift = round(math.sin((y / 256.0) * math.tau) * sway_amp)
            half_w = 104 + round(math.sin((y / 256.0) * math.tau * 2.0 + phase_off) * 4.5)
            left = cx + shift - half_w
            for dx in range(mw):
                col = MOSS_RIM if dx <= 1 else (MOSS_LIGHT if dx <= 5 else (MOSS_MID if dx <= 12 else MOSS_DARK))
                put(img, left + dx, y, col)

    # Massive dark hollow / knot-hole
    kx, ky = knot_xy
    for dy in range(-22, 23):
        for dx in range(-16, 17):
            d = (dx / 16.0) ** 2 + (dy / 22.0) ** 2
            if d <= 1.0:
                put(img, kx + dx, ky + dy, BARK_OUTLINE if d < 0.55 else BARK_DEEP)
            elif d <= 1.32 and dx < 0:
                put(img, kx + dx, ky + dy, BARK_LIGHT)

    # Thick winding creeper wrapping across the colossal shaft
    for y in range(256):
        vx = cx + round(math.sin(y / 256.0 * math.tau * 2.0) * 86.0 * vine_dir)
        for dx in range(-2, 3):
            c = MOSS_LIGHT if dx <= -1 else (MOSS_MID if dx <= 1 else MOSS_DARK)
            put(img, vx + dx, y, c)
        if y % 20 == 0:
            draw_leaf_cluster(img, vx + (10 if vine_dir > 0 else -10), y, 9.0, 5.2, rng, bright=0.05, seed=y)

    # Hanging aerial roots framing the sides
    for off in (-114, 114):
        rx = cx + off
        for dy in range(28, 210):
            wob = round(math.sin(dy * 0.08 + off) * 2.4)
            put(img, rx + wob, dy, BARK_DARK)
            put(img, rx + wob - 1, dy, BARK_MID)

    add_outline(img, BARK_OUTLINE)
    return img


def build_trunk_base(seed: int, asym: float) -> Image.Image:
    rng = random.Random(seed)
    img = Image.new("RGBA", (448, 256), TRANSPARENT)
    cx = 224
    for y in range(256):
        t = y / 255.0
        flare_l = (t ** 1.95) * (104.0 + asym)
        flare_r = (t ** 2.05) * (104.0 - asym)
        # (no wobble at the top, where the first length of trunk stands on it)
        left = cx - round(104.0 + flare_l + math.sin(t * 9.0 + seed) * 5.0 * t)
        right = cx + round(104.0 + flare_r + math.cos(t * 8.0 + seed) * 5.0 * t)
        for x in range(left, right + 1):
            # the same grain as the length above: 96 is how much wider this picture is, each side
            col = bark_pixel(x - 96, y, left - 96, right - 96, rng, seam_period=256, phase_off=PHASE)
            if t > 0.58:
                for arch_off, arch_w in ((-82 + asym * 0.4, 24), (86 - asym * 0.3, 22)):
                    ax = abs(x - (cx + arch_off))
                    curve = (t - 0.58) / 0.42
                    if ax < arch_w and curve > (ax / arch_w) ** 1.55 + 0.16 + math.sin(x * 0.25) * 0.06:
                        col = TRANSPARENT
            if col != TRANSPARENT:
                put(img, x, y, col)

    # Moss blankets across root shoulders
    draw_leaf_cluster(img, cx - 102, 152, 30, 14, rng, bright=-0.08, seed=seed)
    draw_leaf_cluster(img, cx + 98, 166, 32, 14, rng, bright=-0.22, seed=seed + 3)
    draw_leaf_cluster(img, cx - 48, 188, 22, 10, rng, bright=-0.18, seed=seed + 7)

    # Colossal walk-through basal cavern hollow
    for dy in range(138, 256):
        for dx in range(-36, 37):
            ny = (dy - 226) / 86.0
            nx = dx / 35.0
            if nx * nx + ny * ny <= 1.0:
                put(img, cx + dx, dy, BARK_OUTLINE if nx * nx + ny * ny < 0.72 else BARK_DEEP)

    # Sweeping outer buttress root toes
    for side in (-1, 1):
        base_x = cx + side * 124
        for step in range(74):
            u = step / 73.0
            rx = base_x + side * round(u * 82.0)
            ry = 158 + round((u ** 1.2) * 96.0 + math.sin(u * 7.0) * 3.0)
            rad = max(4, round(15.0 - u * 6.0))
            for dy in range(-rad, rad + 1):
                for dx in range(-rad, rad + 1):
                    if dx * dx + dy * dy <= rad * rad:
                        c = BARK_RIM if dy == -rad and dx <= 0 else (BARK_LIGHT if dy < 0 else (BARK_MID if dy < 4 else BARK_DEEP))
                        put(img, rx + dx, ry + dy, c)

    add_outline(img, BARK_OUTLINE)
    return img


# must match JungleTree.BOUGHS: the walking surface's height above the trunk end at each column's edge
BOUGHS = {
    "short": [0, 0, 0, 0, 0, 0, 0],
    "mid": [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    "long": [0, -2, -4, -6, -7, -8, -8, -8, -8, -7, -6, -4, -2, 0, 0, 0],
    "curved": [0, -8, -14, -16, -14, -8, 0, 10, 22, 36, 50, 64],
    "rising": [0, 10, 19, 29, 38, 48, 58, 67, 77, 86, 96],
    "drooping": [0, -10, -19, -29, -38, -48, -58, -67, -77, -86, -96],
}
ART_PAD, ART_ROOT, COL = 12, 16, 32  # as in jungle_tree.gd


def build_bough(name: str, seed: int, girth: float, brace: float) -> Image.Image:
    """A mossy limb running right from the trunk, its top following the walking surface."""
    rng = random.Random(seed)
    lift = BOUGHS[name]
    length = (len(lift) - 1) * COL
    w = ART_ROOT + length + 30
    base = ART_PAD + max(0, max(lift))
    h = base - min(0, min(lift)) + round(girth + brace) + 48
    img = Image.new("RGBA", (w, h), TRANSPARENT)

    def deck(x: int) -> int:
        along = min(max(x - ART_ROOT, 0), length - 1) / COL
        i = int(along)
        return base - round(lift[i] + (lift[i + 1] - lift[i]) * (along - i))

    for x in range(ART_ROOT + length):
        u = x / float(ART_ROOT + length)
        thick = girth * (1.0 - 0.58 * u ** 1.08) + math.sin(u * 11.0 + seed) * 2.6
        thick += max(0.0, 1.0 - x / 90.0) ** 1.8 * brace
        top, thick = deck(x), max(10, round(thick))
        for y in range(top, min(h, top + thick)):
            v = (y - top) / float(thick)
            moss = 0.24 + math.sin(x * 0.14 + seed) * 0.09 + math.cos(x * 0.31) * 0.04
            if v < moss * 0.45:
                col = MOSS_RIM if rng.random() < 0.55 else MOSS_LIGHT
            elif v < moss:
                col = MOSS_LIGHT if rng.random() < 0.5 else MOSS_MID
            elif v < moss + 0.12:
                col = MOSS_DARK if rng.random() < 0.55 else BARK_LIGHT
            else:
                furrow = math.sin(x * 0.12 + (y - top) * 0.34 + seed) + rng.uniform(-0.16, 0.16)
                col = BARK_DEEP if v > 0.78 else (BARK_MID if furrow > 0.28 else BARK_DARK)
            put(img, x, y, col)
        if x % 8 == 0 and rng.random() < 0.55:
            put(img, x, top - 1, MOSS_RIM)

    # hanging moss, then the leaves at the tip and a tuft or two along the underside
    drapes = max(1, length // 90)
    for k in range(drapes):
        mx = round(ART_ROOT + 34 + (length - 56) * (k + rng.random()) / drapes)
        low = next((y for y in range(h - 1, 0, -1) if get_a(img, mx, y) > 0), deck(mx) + 16)
        draw_moss_drape(img, mx, low, rng.randint(12, 38), rng.randint(3, 6), rng)
    for _ in range(length // 170):
        tx = rng.randint(ART_ROOT + 70, ART_ROOT + length - 60)
        draw_leaf_cluster(img, tx, deck(tx) + round(girth * 0.62), rng.randint(13, 20), rng.randint(9, 13),
                          rng, bright=-0.2, seed=tx)
    end = ART_ROOT + length
    r = max(17.0, min(30.0, length * 0.085))
    draw_leaf_cluster(img, end - 4, deck(end) + 14, r, r * 0.62, rng, bright=0.12, seed=seed)
    draw_leaf_cluster(img, end - 16, deck(end) + 24, r * 0.8, r * 0.55, rng, bright=-0.1, seed=seed + 2)
    add_outline(img, BARK_OUTLINE)
    return img


def build_crown(seed: int, asym: float) -> Image.Image:
    """Ginormous world-tree canopy arena; walkable deck at y=64."""
    rng = random.Random(seed)
    w, h = 704, 288
    img = Image.new("RGBA", (w, h), TRANSPARENT)
    cx = w // 2
    deck_y = 64

    # (no trunk of its own: the lengths under it run right up to the deck, and their grain is unbroken)
    for side in (-1, 1):
        reach = 268.0 + side * asym
        for step in range(280):
            u = step / 279.0
            bx = cx + side * round(u * reach)
            by = round((h - 22) * ((1.0 - u) ** 1.45) + (deck_y + 58) * (1.0 - (1.0 - u) ** 1.45))
            thick = round(42.0 * (1.0 - u * 0.54))
            for dy in range(-thick // 2, thick // 2 + 1):
                col = BARK_LIGHT if dy < -thick // 4 else (BARK_MID if dy < thick // 6 else BARK_DEEP)
                put(img, bx, by + dy, col)

    under = [
        (cx - 258 + asym * 0.4, 152, 82, 54, -0.62),
        (cx + 252 + asym * 0.3, 156, 80, 52, -0.65),
        (cx - 152, 170, 108, 56, -0.68),
        (cx + 158, 168, 106, 54, -0.68),
        (cx, 178, 134, 58, -0.72),
    ]
    for lx, ly, rx, ry, b in under:
        draw_leaf_cluster(img, lx, ly, rx, ry, rng, bright=b, seed=seed + lx)

    mid = [
        (cx - 280, 104, 68, 46, -0.18),
        (cx - 190, 114, 96, 54, -0.05),
        (cx - 88, 120, 104, 56, -0.12),
        (cx + 24, 118, 108, 56, -0.08),
        (cx + 136, 120, 102, 54, -0.18),
        (cx + 226, 112, 88, 50, -0.22),
        (cx + 290, 102, 58, 42, -0.28),
    ]
    for lx, ly, rx, ry, b in mid:
        draw_leaf_cluster(img, lx, ly, rx, ry, rng, bright=b, seed=seed + ly)

    if seed % 2 == 0:
        spires = [
            (cx - 246, 56, 66, 40, 0.22),
            (cx - 152, 34, 74, 42, 0.36),
            (cx - 50, 56, 50, 24, 0.14),
            (cx + 82, 56, 48, 22, 0.12),
            (cx + 182, 42, 66, 36, 0.24),
            (cx + 266, 60, 54, 34, 0.12),
        ]
    else:
        spires = [
            (cx - 260, 58, 58, 36, 0.18),
            (cx - 170, 44, 62, 36, 0.28),
            (cx - 72, 58, 46, 22, 0.12),
            (cx + 58, 54, 50, 24, 0.18),
            (cx + 162, 32, 78, 44, 0.38),
            (cx + 252, 56, 60, 38, 0.20),
        ]
    for lx, ly, rx, ry, b in spires:
        draw_leaf_cluster(img, lx, ly, rx, ry, rng, bright=b, seed=seed + lx * 0.3)

    for x in range(44, w - 44):
        edge = min(x - 44, (w - 44) - x)
        depth = 12 + round(math.sin(x * 0.14 + seed) * 2.5 + math.cos(x * 0.31) * 1.4)
        if edge < 32:
            depth = max(4, round(depth * (edge / 32.0)))
        for dy in range(depth):
            if dy == 0:
                col = MOSS_RIM if rng.random() < 0.65 else LEAF_RIM
            elif dy <= 3:
                col = MOSS_LIGHT if rng.random() < 0.58 else LEAF_LIGHT
            elif dy <= 6:
                col = MOSS_MID if rng.random() < 0.55 else LEAF_MID
            elif dy <= 9:
                col = MOSS_DARK if rng.random() < 0.6 else BARK_DARK
            else:
                col = BARK_DEEP
            put(img, x, deck_y + dy, col)
        if x % 12 == 0 and rng.random() < 0.55 and edge > 18:
            put(img, x, deck_y - 1, MOSS_RIM)

    for mx, ml, mw in (
        (86, 48, 6), (154, 30, 4), (228, 56, 7), (420, 40, 5), (502, 58, 7), (590, 36, 5)
    ):
        low_y = deck_y + 56
        for y in range(h - 1, deck_y + 18, -1):
            if get_a(img, mx, y) > 0:
                low_y = y
                break
        draw_moss_drape(img, mx, low_y, ml + (seed % 9), mw, rng)

    add_outline(img, LEAF_OUTLINE)
    return img


# Rope bridge: tan rope and weathered slats, lighter than the bark so that it stands out
ROPE_LIGHT = (176, 146, 96, 255)
ROPE_MID = (128, 100, 64, 255)
ROPE_DARK = (80, 60, 40, 255)
SLAT_LIGHT = (140, 104, 66, 255)
SLAT_MID = (104, 74, 48, 255)
SLAT_DARK = (68, 48, 32, 255)


def build_bridge_slat(seed: int) -> Image.Image:
    """One board of the deck, seen edge on and a little from above."""
    rng = random.Random(seed)
    img = Image.new("RGBA", (11, 8), TRANSPARENT)
    for x in range(1, 10):
        for y in range(1, 6 + (1 if x % 4 == 0 else 0)):
            col = SLAT_LIGHT if y == 1 else (SLAT_DARK if y >= 4 else SLAT_MID)
            if y > 1 and rng.random() < 0.16:
                col = SLAT_DARK
            put(img, x, y, col)
    put(img, 3, 2, BARK_OUTLINE)
    put(img, 7, 2, BARK_OUTLINE)
    add_outline(img, BARK_OUTLINE)
    return img


def build_bridge_rope() -> Image.Image:
    """A short length of twisted rope, laid end to end along a curve."""
    img = Image.new("RGBA", (4, 5), TRANSPARENT)
    for x in range(4):
        put(img, x, 0, BARK_OUTLINE)
        put(img, x, 4, BARK_OUTLINE)
        for y in (1, 2, 3):
            twist = (x + y) % 4
            put(img, x, y, ROPE_LIGHT if twist == 0 else (ROPE_DARK if twist == 2 else ROPE_MID))
    return img


def build_bridge_cord() -> Image.Image:
    """A thin upright tie from the hand rope to the deck (its pattern repeats every 4 rows)."""
    img = Image.new("RGBA", (4, 48), TRANSPARENT)
    for y in range(48):
        put(img, 0, y, BARK_OUTLINE)
        put(img, 1, y, ROPE_MID if y % 4 < 2 else ROPE_DARK)
        put(img, 2, y, ROPE_LIGHT if y % 4 == 0 else ROPE_MID)
        put(img, 3, y, BARK_OUTLINE)
    return img


def build_bridge_post() -> Image.Image:
    """The stake at each end that the ropes are lashed to."""
    img = Image.new("RGBA", (10, 44), TRANSPARENT)
    for y in range(2, 43):
        for x in range(2, 8):
            put(img, x, y, SLAT_LIGHT if x == 2 else (SLAT_DARK if x >= 6 else SLAT_MID))
    for top in (5, 34):
        for y in range(top, top + 5):
            for x in range(1, 9):
                put(img, x, y, ROPE_DARK if (x + y) % 3 == 0 else (ROPE_LIGHT if y == top else ROPE_MID))
    add_outline(img, BARK_OUTLINE)
    return img


def build_swamp_mud() -> Image.Image:
    rng = random.Random(505)
    w, h = 128, 40
    img = Image.new("RGBA", (w, h), TRANSPARENT)
    for x in range(w):
        u = (x / float(w)) * math.tau
        for y in range(h):
            v = y / max(1.0, float(h - 1))
            n = math.sin(u * 3.0 + y * 0.38) + math.cos(u * 6.0 - y * 0.25)
            if y == 0:
                col = MUD_SPEC if math.sin(u * 4.0) > 0.25 else MUD_SHEEN
            elif y == 1:
                col = MUD_SHEEN if n > 0.0 else MUD_OLIVE
            elif v < 0.22:
                col = MUD_OLIVE if n > 0.25 else MUD_MID
            elif v < 0.55:
                col = MUD_MID if n > 0.35 else MUD_DARK
            else:
                col = MUD_DARK if (v < 0.80 and n > 0.2) else MUD_DEEP
            if rng.random() < 0.07 and v > 0.12:
                col = MUD_DEEP
            put(img, x, y, col)

    for bx, by, brx, bry in ((18, 9, 7, 2), (56, 14, 9, 3), (96, 8, 6, 2), (114, 21, 7, 2), (38, 22, 6, 2)):
        for dy in range(-bry, bry + 1):
            for dx in range(-brx, brx + 1):
                d = (dx / brx) ** 2 + (dy / bry) ** 2
                px = (bx + dx) % w
                py = by + dy
                if 0 <= py < h and d <= 1.0:
                    if dy == -bry and abs(dx) < brx * 0.65:
                        put(img, px, py, MUD_SPEC)
                    elif d > 0.55:
                        put(img, px, py, MUD_SHEEN if dy < 0 else MUD_DEEP)
                    else:
                        put(img, px, py, MUD_DARK)
    return img


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    pieces = {
        "trunk_base_a.png": build_trunk_base(201, -10.0),
        "trunk_base_b.png": build_trunk_base(219, 14.0),
        "trunk_mid_a.png": build_trunk_mid(101, (118, 118)),
        "trunk_mid_b.png": build_trunk_mid(117, (144, 152)),
        "bough_short.png": build_bough("short", 305, 32.0, 30.0),
        "bough_mid.png": build_bough("mid", 319, 38.0, 40.0),
        "bough_long.png": build_bough("long", 347, 46.0, 52.0),
        "bough_curved.png": build_bough("curved", 331, 42.0, 40.0),
        "bough_rising.png": build_bough("rising", 359, 40.0, 58.0),
        "bough_drooping.png": build_bough("drooping", 373, 44.0, 24.0),
        "canopy_crown_a.png": build_crown(400, 18.0),
        "canopy_crown_b.png": build_crown(413, -22.0),
        "swamp_mud.png": build_swamp_mud(),
        "bridge_slat.png": build_bridge_slat(611),
        "bridge_rope.png": build_bridge_rope(),
        "bridge_cord.png": build_bridge_cord(),
        "bridge_post.png": build_bridge_post(),
    }
    for name, img in pieces.items():
        path = OUT / name
        img.save(path)
        print(f"Wrote {path.relative_to(OUT.parents[2])} ({img.width}x{img.height})")


if __name__ == "__main__":
    main()
