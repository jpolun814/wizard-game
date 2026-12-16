"""Draws our own pixel particles for the game: art/particles_px/ circle_05, smoke_01, star_04, spark_04 and smoke_04.

Our own drawings, not pack pictures. Each one is drawn on a small grid and stored at 128 x 128 by
nearest-neighbour scaling, the canvas the game expects. Colours are grey with alpha only, because the
game tints every particle through its own colour. Each texture's footprint matches the Kenney
picture it replaces, so it keeps its size on screen.

  circle_05  the round soft dot (Black Hole's pull, Bathe, motes, drips, snowflakes, rain, hit bursts)
  smoke_01   a cloud of soft lumps (Smoke Screen, fog, geyser steam, mist banks)
  star_04    a four-point sparkle (ice, thunder and pickup bursts)
  spark_04   a jagged bolt fleck (Spark and the storm sparks)
  smoke_04   a dusty puff (Tornado, gas banks, rocket jumps, the smoke plume)

Run: uv run --isolated --with pillow python -I tools/make_particles.py
"""
import math
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "art", "particles_px")
CANVAS = 128


def step(alpha: float, levels: int) -> int:
    """Snap a 0..1 alpha to one of `levels` steps, 0..255."""
    level = int(round(min(max(alpha, 0.0), 1.0) * (levels - 1)))
    return level * 255 // (levels - 1)


def finish(image: Image.Image) -> Image.Image:
    """Scale a small grid up to the 128 px canvas with hard pixel edges."""
    return image.resize((CANVAS, CANVAS), Image.NEAREST)


def draw_dot() -> Image.Image:
    """A round soft dot: a smooth fade in 12 alpha steps, then a dark grey rim so it shows on snow."""
    n, centre, radius, levels = 32, 15.5, 8.0, 12
    fill, rim = (240, 240, 240), (60, 60, 60)
    image = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    for y in range(n):
        for x in range(n):
            d = math.hypot(x - centre, y - centre) / radius
            if d < 0.8:
                alpha = max((1.0 - (d / 0.8) ** 2) ** 0.6, 0.2)
                image.putpixel((x, y), fill + (step(alpha, levels),))
            elif d < 1.0:
                image.putpixel((x, y), rim + (step(1.0 - (d - 0.8) / 0.2 * 0.6, levels),))
    return finish(image)


def smoke_lumps(seed: int, count: int):
    """Soft lumps that make up the cloud: centre x, centre y, radius, strength."""
    rng = random.Random(seed)
    out = []
    for _ in range(count):
        angle = rng.uniform(0, math.tau)
        dist = rng.uniform(0, 12)
        out.append((31.5 + math.cos(angle) * dist, 31.5 + math.sin(angle) * dist * 0.7,
                    rng.uniform(9, 16), rng.uniform(0.7, 1.0)))
    return out


def smoke_density(x: float, y: float, cloud) -> float:
    """0..1 from the union of the lumps, each falling off smoothly to its edge."""
    best = 0.0
    for cx, cy, radius, strength in cloud:
        d = math.hypot(x - cx, y - cy) / radius
        if d < 1.0:
            best = max(best, strength * (1.0 - d * d) ** 1.4)
    return best


def draw_smoke() -> Image.Image:
    """A cloud of nine soft lumps from a fixed seed, with a faint mottle; mid-light grey."""
    n, lumps, seed, levels = 64, 9, 12, 12
    colour = (235, 235, 235)
    cloud = smoke_lumps(seed, lumps)
    image = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    for y in range(n):
        for x in range(n):
            a = smoke_density(x, y, cloud)
            if a <= 0.02:
                continue
            mottle = 0.88 + 0.24 * (((x * 7919 + y * 104729 + seed * 31) % 97) / 97.0)
            image.putpixel((x, y), colour + (step(min(a * mottle, 1.0), levels),))
    return finish(image)


STAR_CENTRE = 15.5
STAR_LEVELS = 4
STAR_COLOUR = (204, 204, 204)


def star_alpha(dx: float, dy: float) -> float:
    """Full at the centre, falling to nothing five cells out along the four arms."""
    d = dx + dy
    if d <= 1:
        return 1.0
    if d <= 5:
        return 0.65 - 0.1 * (d - 2)
    return 0.0


def draw_star() -> Image.Image:
    """A four-point sparkle with a bright centre, on the footprint of the Kenney star it replaces."""
    n = 32
    image = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    for y in range(n):
        for x in range(n):
            a = star_alpha(abs(x - STAR_CENTRE), abs(y - STAR_CENTRE))
            if a > 0.02:
                image.putpixel((x, y), STAR_COLOUR + (step(a, STAR_LEVELS),))
    return finish(image)


# Each stroke: its points on the 32 grid, and its width in cells.
SPARK_STROKES = [
    ([(12, 3), (16, 10), (13, 14), (19, 22), (15, 28)], 1.0),
    ([(16, 10), (20, 12)], 0.8),
    ([(13, 14), (9, 17)], 0.8),
]
SPARK_SQUEEZE = 0.55  # the bolt is taller than the old spark; squeeze it to the same height


def draw_spark() -> Image.Image:
    """Three forked strokes of a broken bolt, squeezed to the footprint of the Kenney spark."""
    n, levels = 32, 4
    # Draw eight times finer, then average back down so the edges get soft steps.
    fine = Image.new("L", (n * 8, n * 8), 0)
    draw = ImageDraw.Draw(fine)
    for points, width in SPARK_STROKES:
        squeezed = [(x * 8 + 4, (16 + (y - 16) * SPARK_SQUEEZE) * 8 + 4) for x, y in points]
        draw.line(squeezed, fill=255, width=int(width * 8))
    coarse = fine.resize((n, n), Image.BOX)
    image = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    for y in range(n):
        for x in range(n):
            a = coarse.getpixel((x, y)) / 255.0
            if a > 0.05:
                image.putpixel((x, y), STAR_COLOUR + (step(a, levels),))
    return finish(image)


PUFF_GREYS = [51, 102, 153, 204]  # the four grey levels the Kenney puff used
PUFF_BLOCK = 2  # the grey is chosen per 2 x 2 block, so the puff is mottled, not flat


def draw_puff(seed: int = 3, lumps: int = 7) -> Image.Image:
    """A dusty puff: overlapping discs, each 2 x 2 block a random one of four greys."""
    n = 32
    rng = random.Random(seed)
    discs = []
    for _ in range(lumps):
        angle = rng.uniform(0, math.tau)
        dist = rng.uniform(0, 7)
        discs.append((15.5 + math.cos(angle) * dist, 15.5 + math.sin(angle) * dist,
                      rng.uniform(4.5, 7.5)))
    blocks = {}
    for by in range(0, n, PUFF_BLOCK):
        for bx in range(0, n, PUFF_BLOCK):
            blocks[(bx, by)] = rng.choice(PUFF_GREYS)
    image = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    for y in range(n):
        for x in range(n):
            reach = min(math.hypot(x - cx, y - cy) / r for cx, cy, r in discs)
            if reach > 1.0:
                continue
            grey = blocks[((x // PUFF_BLOCK) * PUFF_BLOCK, (y // PUFF_BLOCK) * PUFF_BLOCK)]
            image.putpixel((x, y), (grey, grey, grey, 170 if reach < 0.8 else 85))
    return finish(image)


TEXTURES = {
    "circle_05.png": draw_dot,
    "smoke_01.png": draw_smoke,
    "star_04.png": draw_star,
    "spark_04.png": draw_spark,
    "smoke_04.png": draw_puff,
}


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, draw in TEXTURES.items():
        path = os.path.join(OUT_DIR, name)
        draw().save(path, optimize=True)
        print("wrote", path)


if __name__ == "__main__":
    main()
