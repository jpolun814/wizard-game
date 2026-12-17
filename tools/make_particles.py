"""Draws our own particles for the game: the pixel set in art/particles_px/ (circle_05, smoke_01, star_04,
spark_04, smoke_04) and the soft set in art/particles/ (smoke_01, smoke_04, slash_01).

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

from PIL import Image, ImageDraw, ImageFilter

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


def cloud_grid(levels: int) -> Image.Image:
    """The 64 x 64 cloud of nine soft lumps from a fixed seed, with a faint mottle, alpha in `levels`."""
    n, lumps, seed = 64, 9, 12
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
    return image


def draw_smoke() -> Image.Image:
    """The pixel cloud: 12 alpha steps, hard pixel edges."""
    return finish(cloud_grid(12))


def draw_soft_smoke() -> Image.Image:
    """The same cloud with smooth alpha and smooth edges, for the soft (non-pixel) smoke.

    Its peak alpha is 188, the Kenney cloud's peak, so it is not brighter than the picture it replaces.
    """
    # The mottle repeats in diagonal stripes on the 64 grid; a light blur hides them once scaled up.
    image = cloud_grid(256).resize((CANVAS, CANVAS), Image.BILINEAR).filter(ImageFilter.GaussianBlur(2))
    alpha = image.getchannel("A").point(lambda a: int(round(a * 188 / 255)))
    image.putalpha(alpha)
    return image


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


def draw_puff(smooth: bool = False) -> Image.Image:
    """A dusty puff: overlapping discs, each 2 x 2 block a random one of four greys.

    The pixel version has hard edges and two alpha steps. The smooth version has the same discs and
    greys, with the alpha fading out over the last fifth of each disc and the picture scaled up
    smoothly, for the soft smoke.
    """
    n, seed, lumps = 32, 3, 7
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
            if smooth:
                alpha = 170 * min((1.0 - reach) / 0.2, 1.0)
            else:
                alpha = 170 if reach < 0.8 else 85
            image.putpixel((x, y), (grey, grey, grey, int(round(alpha))))
    if smooth:
        # Scaled up, then softened, so the blocks of grey do not show as squares.
        return image.resize((CANVAS, CANVAS), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
    return finish(image)


def draw_soft_slash() -> Image.Image:
    """A soft crescent: the bright arc of a slash, thick at its middle and thin at both ends."""
    image = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    px = image.load()
    outer_c, outer_r = (64.0, 36.0), 60.0
    inner_c, inner_r = (64.0, 22.0), 55.0
    for y in range(CANVAS):
        for x in range(CANVAS):
            px_, py_ = x + 0.5, y + 0.5
            d_out = math.hypot(px_ - outer_c[0], py_ - outer_c[1]) - outer_r
            d_in = inner_r - math.hypot(px_ - inner_c[0], py_ - inner_c[1])
            band = min(-d_out, -d_in)  # inside the outer circle and outside the inner one
            if band <= 0.0:
                continue
            fade = min(band / 5.0, 1.0)  # soft edges, about 5 px wide
            # brightest at the bottom of the arc, dimmer towards the two ends
            along = max(0.0, (py_ - 40.0) / 60.0)
            ends = min(max(1.0 - abs(px_ - 64.0) / 42.0, 0.0), 1.0)
            alpha = 210 * fade * min(along + 0.25, 1.0) * ends
            if alpha > 1.0:
                px[x, y] = (235, 235, 235, int(round(alpha)))
    return image


# The pixel set, in art/particles_px.
TEXTURES = {
    "circle_05.png": draw_dot,
    "smoke_01.png": draw_smoke,
    "star_04.png": draw_star,
    "spark_04.png": draw_spark,
    "smoke_04.png": draw_puff,
}

# The soft set in art/particles: smooth clouds and the slash, not pixel art.
SOFT_OUT_DIR = os.path.join(ROOT, "art", "particles")
SOFT_TEXTURES = {
    "smoke_01.png": draw_soft_smoke,
    "smoke_04.png": lambda: draw_puff(smooth=True),
    "slash_01.png": draw_soft_slash,
}


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    for name, draw in TEXTURES.items():
        path = os.path.join(OUT_DIR, name)
        draw().save(path, optimize=True)
        print("wrote", path)
    for name, draw in SOFT_TEXTURES.items():
        path = os.path.join(SOFT_OUT_DIR, name)
        draw().save(path, optimize=True)
        print("wrote", path)


if __name__ == "__main__":
    main()
