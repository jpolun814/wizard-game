"""Draws the Flaming Sphere and Supernova cores: boiling molten fire orbs with dark crusted ember
fissures and ragged dithering flame rims, so rotation reads clearly without looking like a jagged
pinwheel. Our own work, drawn pixel by pixel.

    python -I tools/make_sun_art.py

Writes art/fx/sun.png (32x32), art/fx/sun_x2.png (64x64, Flaming Sphere), and art/fx/sun_big.png (160x160, Supernova).
"""
import math
import os

from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "fx", "sun.png")
SIZE = 32

# Cool dark ember crust -> crimson fire -> blazing orange -> gold -> white-hot heart
RAMP = [
    (74, 16, 18),
    (138, 28, 16),
    (198, 66, 20),
    (242, 126, 32),
    (255, 194, 78),
    (255, 238, 182),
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


def _fbm(x: float, y: float, seed: int) -> float:
    return (
        _vnoise(x, y, seed) * 0.56
        + _vnoise(x * 2.07 + 3.1, y * 2.07 - 1.7, seed + 19) * 0.28
        + _vnoise(x * 4.13 - 2.3, y * 4.13 + 4.9, seed + 37) * 0.16
    )


def _tone(value: float, x: int, y: int) -> tuple:
    v = max(0.0, min(0.999, value)) * (len(RAMP) - 1)
    idx = int(v)
    if v - idx > (BAYER[y & 3][x & 3] + 0.5) / 16.0:
        idx += 1
    return RAMP[min(idx, len(RAMP) - 1)]


def _render_orb(size: int, seed: int, detail: float, flare_count: int) -> Image.Image:
    """Builds a molten fire orb with rolling convection cells, glowing fissures, and a soft flame corona."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mid = (size - 1) * 0.5
    radius = size * 0.39

    for y in range(size):
        for x in range(size):
            dx = (x - mid) / radius
            dy = (y - mid) / radius
            r = math.hypot(dx, dy)
            if r > 1.24:
                continue

            ang = math.atan2(dy, dx)
            # Softly undulating organic silhouette (no harsh triangular spikes)
            corona_n = _fbm(math.cos(ang) * 1.9 + 5.0, math.sin(ang) * 1.9 + 5.0, seed + 5)
            rim = 0.96 + (corona_n - 0.5) * 0.22 + 0.04 * math.sin(flare_count * ang + corona_n * 3.0)
            rr = r / rim

            if rr > 1.18:
                continue

            # Map onto a slightly curved sphere so fissures wrap naturally when it rolls
            z = math.sqrt(max(0.0, 1.0 - min(1.0, rr * rr)))
            u = dx * (1.25 - 0.32 * z) * detail
            v = dy * (1.25 - 0.32 * z) * detail

            # Boiling magma cells + bright cracks between dark ember patches
            cell = _fbm(u + 1.4, v - 0.8, seed)
            ridge = 1.0 - abs(_fbm(u * 1.65 - 2.1, v * 1.65 + 1.3, seed + 23) * 2.0 - 1.0)
            crack = ridge ** 2.4

            # Slightly off-center hot heart so rotation reads clearly as it rolls
            hot_off = math.hypot(dx - 0.16, dy + 0.14)
            core = max(0.0, 1.0 - hot_off * 0.95) ** 1.35

            if rr > 0.92:
                # Outer feathery flame licks
                fade = max(0.0, 1.0 - (rr - 0.92) / 0.26)
                bayer = (BAYER[y & 3][x & 3] + 0.5) / 16.0
                if fade * (0.45 + 0.75 * corona_n) < bayer:
                    continue
                val = 0.08 + 0.42 * fade * (0.5 + 0.6 * cell)
                img.putpixel((x, y), _tone(val, x, y) + (255,))
                continue

            # Interior: deep glowing veins over darker cooling crust, blazing hot at the center
            heat = (
                0.24 * (1.0 - rr)
                + 0.44 * core
                + 0.36 * crack
                + 0.22 * (cell - 0.38)
            )
            # Darken the very rim slightly so the orb holds a grounded silhouette
            heat -= max(0.0, rr - 0.72) * 0.65
            img.putpixel((x, y), _tone(heat, x, y) + (255,))

    return img


def main() -> None:
    out_dir = os.path.dirname(OUT)
    # 1x (32x32)
    _render_orb(SIZE, seed=17, detail=2.1, flare_count=7).save(os.path.join(out_dir, "sun.png"))
    print("wrote sun.png")
    # 2x (64x64) drawn crisply at 32x32 pixels -> scaled nearest, or native 64x64 for Flaming Sphere
    _render_orb(SIZE * 2, seed=17, detail=2.3, flare_count=9).save(os.path.join(out_dir, "sun_x2.png"))
    print("wrote sun_x2.png")
    # Supernova (160x160)
    _render_orb(160, seed=41, detail=3.1, flare_count=13).save(os.path.join(out_dir, "sun_big.png"))
    print("wrote sun_big.png")


if __name__ == "__main__":
    main()
