"""Draws art/props/ice_fill.png: the glacial ice that pond, ice plug and icicle are shaded from.

Our own drawing (no pack picture is read). Smooth periodic noise on a 32x32 torus gives
clear blue-cyan ice; diagonal sheen streaks run across it. Everything wraps at the
edges, so the tile repeats without seams, which pond.gd and ice_plug.gd rely on.
A fixed seed makes the output identical every run.
Run: uv run --isolated --with pillow python -I tools/make_ice_fill.py
"""
import os
import random

from PIL import Image

S = 32
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "props", "ice_fill.png")
RAMP = [(120, 170, 204), (176, 216, 236), (216, 236, 248), (244, 251, 255)]  # pale ice: lighter than the pond so the bridge reads on it


def ramp(t):
    """Blend through RAMP, t in 0..1."""
    t = min(max(t, 0.0), 0.9999)
    pos = t * (len(RAMP) - 1)
    i = int(pos)
    f = pos - i
    a, b = RAMP[i], RAMP[i + 1]
    return tuple(int(round(a[k] + (b[k] - a[k]) * f)) for k in range(3))


def wrap_noise(seed, cells):
    """Smooth value noise that repeats every S pixels; cells must divide S."""
    rng = random.Random(seed)
    grid = [[rng.random() for _ in range(cells)] for _ in range(cells)]
    out = [[0.0] * S for _ in range(S)]
    for y in range(S):
        for x in range(S):
            fx = x * cells / S
            fy = y * cells / S
            x0, y0 = int(fx), int(fy)
            tx, ty = fx - x0, fy - y0
            sx = tx * tx * (3 - 2 * tx)
            sy = ty * ty * (3 - 2 * ty)
            x1, y1 = (x0 + 1) % cells, (y0 + 1) % cells
            x0, y0 = x0 % cells, y0 % cells
            top = grid[y0][x0] + (grid[y0][x1] - grid[y0][x0]) * sx
            bot = grid[y1][x0] + (grid[y1][x1] - grid[y1][x0]) * sx
            out[y][x] = top + (bot - top) * sy
    return out


def main():
    n1, n2, n3 = wrap_noise(11, 4), wrap_noise(12, 8), wrap_noise(13, 16)
    img = Image.new("RGB", (S, S))
    for y in range(S):
        for x in range(S):
            t = 0.55 * n1[y][x] + 0.3 * n2[y][x] + 0.15 * n3[y][x]
            if (x + 3 * y) % S in (4, 5) and n1[y][x] > 0.45:
                t = min(1.0, t + 0.3)  # a sheen streak
            img.putpixel((x, y), ramp(t))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT, optimize=True)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
