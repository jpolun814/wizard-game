"""Draws art/particles_px/smoke_01.png: the smoke that Smoke Screen, the fog, geyser steam and the
mist banks use.

Our own drawing, not a pack picture. Drawn on a 64 x 64 grid as a cluster of soft lumps (nine of
them, from a fixed seed, so the same cloud comes out every run), with a faint mottle so the cloud is
not one flat grey. The alpha falls off in 12 steps. Stored at 128 x 128 by nearest-neighbour
scaling x2, the canvas the game expects. Colour is mid grey with alpha only, because the game
tints every particle through its own colour, and a mid grey still shows on bright snow.
Run: uv run --isolated --with pillow python -I tools/make_smoke_puff.py
"""
import math
import os
import random

from PIL import Image

N = 64
LUMPS = 9
SEED = 12
LEVELS = 12
COLOUR = (235, 235, 235)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "particles_px", "smoke_01.png")


def step(alpha: float) -> int:
    """Snap a 0..1 alpha to one of LEVELS steps, 0..255."""
    level = int(round(min(max(alpha, 0.0), 1.0) * (LEVELS - 1)))
    return level * 255 // (LEVELS - 1)


def lumps(seed: int, count: int):
    """Soft lumps that make up the cloud: centre x, centre y, radius, strength."""
    rng = random.Random(seed)
    out = []
    for _ in range(count):
        angle = rng.uniform(0, math.tau)
        dist = rng.uniform(0, 12)
        out.append((31.5 + math.cos(angle) * dist, 31.5 + math.sin(angle) * dist * 0.7,
                    rng.uniform(9, 16), rng.uniform(0.7, 1.0)))
    return out


def density(x: float, y: float, cloud) -> float:
    """0..1 from the union of the lumps, each falling off smoothly to its edge."""
    best = 0.0
    for cx, cy, radius, strength in cloud:
        d = math.hypot(x - cx, y - cy) / radius
        if d < 1.0:
            best = max(best, strength * (1.0 - d * d) ** 1.4)
    return best


def main() -> None:
    cloud = lumps(SEED, LUMPS)
    image = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    for y in range(N):
        for x in range(N):
            a = density(x, y, cloud)
            if a <= 0.02:
                continue
            mottle = 0.88 + 0.24 * (((x * 7919 + y * 104729 + SEED * 31) % 97) / 97.0)
            image.putpixel((x, y), COLOUR + (step(min(a * mottle, 1.0)),))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    image.resize((128, 128), Image.NEAREST).save(OUT, optimize=True)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
