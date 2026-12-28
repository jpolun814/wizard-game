"""Draws art/fx/portal_purple.png: a gothic rift portal, 24 frames of 128 x 128 in one strip.
`portal.gd` cuts the strip into the portal's states:
  frames 0-7    open: the rift burns and swirls on (a seamless loop)
  frame 8       closed: a thin cracked seam of violet light
  frames 8-15   opening: the seam tears open into the gothic lancet rift (frame 15 flows into 0)
  frames 16-23  closing: the rift collapses back to a seam and disperses into drifting ash sparks (23 empty)

Design: a pointed gothic lancet tear (narrow at top and bottom, slightly wider at the waist) rather than
a flat ellipse. A pitch-dark void heart sits inside curled violet/indigo smoke wisps and a flickering
inner rim of cold pale fire. No hard cartoon outline: edges break into ordered Bayer dither and single
drifting pixel sparks.

Run with: python -I tools/make_portal_art.py"""
import math
import os

from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SIZE = 128
FRAMES = 24
CX, CY = 64.0, 71.0   # matches portal.gd ground placement
RX, RY = 24.0, 48.0   # half-width and half-height when open

# Dark obsidian void -> deep plum -> gothic violet -> cold lilac -> pale witch-light
RAMP = [
    (12, 6, 20),
    (28, 14, 44),
    (56, 30, 82),
    (96, 56, 134),
    (148, 102, 186),
    (204, 168, 228),
    (242, 228, 252),
]
BAYER = [
    [0, 8, 2, 10],
    [12, 4, 14, 6],
    [3, 11, 1, 9],
    [15, 7, 13, 5],
]


def _hash2(ix: int, iy: int, seed: int) -> float:
    n = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def _vnoise(x: float, y: float, seed: int) -> float:
    x0, y0 = math.floor(x), math.floor(y)
    fx, fy = x - x0, y - y0
    fx = fx * fx * (3.0 - 2.0 * fx)
    fy = fy * fy * (3.0 - 2.0 * fy)
    a = _hash2(x0, y0, seed)
    b = _hash2(x0 + 1, y0, seed)
    c = _hash2(x0, y0 + 1, seed)
    d = _hash2(x0 + 1, y0 + 1, seed)
    return (a * (1.0 - fx) + b * fx) * (1.0 - fy) + (c * (1.0 - fx) + d * fx) * fy


def _loop_noise(x: float, y: float, ph: float, seed: int) -> float:
    """Smooth noise that loops cleanly over ph in [0, 1)."""
    ang = ph * math.tau
    ox, oy = math.cos(ang) * 1.15, math.sin(ang) * 1.15
    return (
        _vnoise(x + ox, y + oy, seed) * 0.62
        + _vnoise(x * 2.1 - oy * 1.6, y * 2.1 + ox * 1.6, seed + 17) * 0.38
    )


def _tone(value: float, x: int, y: int) -> tuple:
    v = min(max(value, 0.0), 0.999) * (len(RAMP) - 1)
    base = int(v)
    if v - base > (BAYER[y & 3][x & 3] + 0.5) / 16.0:
        base += 1
    return RAMP[min(base, len(RAMP) - 1)]


def _lancet_dist(dx: float, dy: float, rx: float, ry: float) -> float:
    """Normalized distance inside a pointed gothic arch/rift (0 center, 1 rim)."""
    ny = dy / max(ry, 1.0)
    # Taper narrower toward top and bottom points for a tear/arch silhouette.
    taper = max(0.18, 1.0 - 0.62 * (ny * ny))
    nx = dx / max(rx * taper, 1.0)
    return math.hypot(nx, ny)


def _draw_rift(ph: float, ry: float, rx: float, flash: float = 0.0) -> Image.Image:
    """Renders the rift natively at 128x128 (1 art pixel = 1 world pixel)."""
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    open_ratio = min(1.0, ry / RY)

    for y in range(SIZE):
        for x in range(SIZE):
            dx = (x + 0.5) - CX
            dy = (y + 0.5) - CY
            rho = _lancet_dist(dx, dy, rx, ry)
            if rho > 1.45:
                continue

            phi = math.atan2(dy / max(ry, 1.6), dx / max(rx, 1.6))
            # Asymmetric ragged noise along the rift edge, plus a fine 1px break-up layer
            edge_n = _loop_noise(dx * 0.08, dy * 0.06, ph, 11)
            edge_fine = _loop_noise(dx * 0.19, dy * 0.15, ph, 29)
            edge_jag = (edge_n - 0.5) * 0.28 + (edge_fine - 0.5) * 0.07
            # Subtle upward flame-like flicker at top/bottom tips
            flicker = 0.08 * math.sin(phi * 5.0 + ph * math.tau * 2.0) * open_ratio
            r_eff = rho + edge_jag + flicker

            if r_eff > 1.24:
                continue

            # Outer dissolving mist (transparent 1x1 Bayer dither halo)
            if r_eff > 0.94:
                fade = 1.0 - (r_eff - 0.94) / 0.30
                n_wisp = _loop_noise(dx * 0.11, dy * 0.09, ph, 43)
                strength = fade * (0.45 + 0.75 * n_wisp)
                bayer = (BAYER[y & 3][x & 3] + 0.5) / 16.0
                if strength < bayer * 0.95:
                    continue
                col = _tone(0.16 + 0.34 * fade + flash * 0.4, x, y)
                alpha = 255 if fade > 0.35 else 210
                img.putpixel((x, y), col + (alpha,))
                continue

            # Inside the rift: bright jagged witch-light rim fading into swirling dark void
            rim_band = math.exp(-((r_eff - 0.84) / 0.11) ** 2)
            # Broken swirling filaments inside the void (richer energy curling inward)
            swirl_a = phi + r_eff * 4.2 - ph * math.tau
            swirl_n = _loop_noise(
                math.cos(swirl_a) * (1.2 + r_eff * 2.4),
                math.sin(swirl_a) * (1.2 + r_eff * 2.4) + dy * 0.04,
                ph,
                71,
            )
            fine_wisp = _loop_noise(
                math.cos(swirl_a * 1.5) * (2.6 + r_eff * 4.2),
                math.sin(swirl_a * 1.5) * (2.6 + r_eff * 4.2) + dy * 0.09,
                ph,
                97,
            )
            fine_arc = max(0.0, math.sin(2.0 * phi - 5.6 * r_eff + ph * math.tau + edge_n * 3.0))
            inner_glow = (0.34 * swirl_n + 0.16 * fine_wisp + 0.42 * (fine_arc ** 1.8)) * (0.45 + 0.55 * r_eff)

            # Deep obsidian eye only in the tight center so wisps read clearly under additive blending
            void_mask = min(1.0, max(0.0, (r_eff - 0.12) / 0.24))
            val = (0.14 + inner_glow) * void_mask + rim_band * (0.76 + 0.20 * edge_n)
            # Slight pale shimmer running up the rim
            shimmer = 0.5 + 0.5 * math.sin(dy * 0.09 - ph * math.tau * 2.0 + phi)
            val += rim_band * shimmer * 0.18 + flash * 0.55

            # Tiny bright vertical fissure at center when nearly closed
            if open_ratio < 0.35:
                val = max(val, 0.78 + flash * 0.2)

            img.putpixel((x, y), _tone(val, x, y) + (255,))

    # Crisp 1px drifting embers around the open/opening rim
    if ry > 8.0:
        sparks = [
            (0.3, 1, 1.05), (0.7, 1, 1.14), (1.1, 2, 1.18), (1.5, 1, 1.22),
            (1.9, 1, 1.10), (2.6, 1, 1.24), (3.0, 2, 1.12), (3.4, 2, 1.08),
            (4.1, 1, 1.20), (4.5, 1, 1.14), (4.9, 1, 1.12), (5.6, 2, 1.16),
        ]
        for idx, (a0, turns, dist) in enumerate(sparks):
            ang = a0 + ph * math.tau * turns
            drift = 0.08 * math.sin(ph * math.tau * 2.0 + idx * 1.7)
            px = int(round(CX + rx * (dist + drift) * math.cos(ang)))
            py = int(round(CY + ry * (dist - 0.04 + drift) * math.sin(ang) - 3.0))
            if 0 <= px < SIZE and 0 <= py < SIZE:
                col = RAMP[6] if idx % 3 == 0 else RAMP[5] if idx % 2 == 0 else RAMP[4]
                img.putpixel((px, py), col + (255,))
                if idx % 3 == 0 and py + 1 < SIZE:
                    img.putpixel((px, py + 1), RAMP[3] + (255,))
                    if py + 2 < SIZE:
                        img.putpixel((px, py + 2), RAMP[2] + (210,))

    return img


def _puff(t: float) -> Image.Image:
    """Dissolving ash-violet sparks thrown out as the closed seam vanishes."""
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    if t >= 1.0:
        return img
    for i in range(64):
        a = math.tau * i / 64.0 + _hash2(i, 3, 9) * 0.35
        reach = (4.0 + 26.0 * t) * (0.45 + 0.65 * _hash2(i, 7, 13))
        if _hash2(i, 11, 19) < t * 0.72:
            continue
        px = int(round(CX + reach * 1.35 * math.cos(a)))
        py = int(round(CY + reach * 0.85 * math.sin(a) - 7.0 * t))
        if 0 <= px < SIZE and 0 <= py < SIZE:
            col = RAMP[5] if i % 4 == 0 else RAMP[4] if i % 2 == 0 else RAMP[2]
            img.putpixel((px, py), col + (255,))
    return img


def _eased(t: float) -> float:
    return t * t * (3.0 - 2.0 * t)


def frame(f: int) -> Image.Image:
    if f < 8:
        return _draw_rift(f / 8.0, RY, RX)
    if f < 16:
        t = (f - 8) / 7.0
        et = _eased(t)
        ry = 1.8 + (RY - 1.8) * et
        rx = 14.0 + (RX - 14.0) * et
        ph = (f - 16) / 8.0
        return _draw_rift(ph, ry, rx, flash=0.45 * (1.0 - t))
    if f <= 20:
        t = (f - 16) / 4.0
        et = _eased(t)
        ry = RY - (RY - 1.8) * et
        rx = RX - (RX - 14.0) * et
        ph = (f - 8) / 8.0
        return _draw_rift(ph, ry, rx, flash=0.35 * t)
    if f <= 22:
        t = (f - 20) / 3.0
        img = _puff(t)
        if f == 21:
            seam = _draw_rift(0.0, 1.8, 12.0, flash=0.6)
            img = Image.alpha_composite(seam, img)
        return img
    return Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))


if __name__ == "__main__":
    strip = Image.new("RGBA", (SIZE * FRAMES, SIZE), (0, 0, 0, 0))
    for f in range(FRAMES):
        strip.paste(frame(f), (f * SIZE, 0))
    out_path = os.path.join(ROOT, "art", "fx", "portal_purple.png")
    strip.save(out_path)
    print("wrote portal", strip.size)
