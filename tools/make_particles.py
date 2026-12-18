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
import json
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


def smoke_lumps(seed: int, count: int, spread: float = 1.0):
    """Soft lumps that make up the cloud: centre x, centre y, radius, strength.

    `spread` pushes the lumps out from the centre and grows them; 1.0 is the pixel cloud.
    """
    rng = random.Random(seed)
    out = []
    for _ in range(count):
        angle = rng.uniform(0, math.tau)
        dist = rng.uniform(0, 12) * spread
        out.append((31.5 + math.cos(angle) * dist, 31.5 + math.sin(angle) * dist * 0.7,
                    rng.uniform(9, 16) * spread, rng.uniform(0.7, 1.0)))
    return out


def smoke_density(x: float, y: float, cloud) -> float:
    """0..1 from the union of the lumps, each falling off smoothly to its edge."""
    best = 0.0
    for cx, cy, radius, strength in cloud:
        d = math.hypot(x - cx, y - cy) / radius
        if d < 1.0:
            best = max(best, strength * (1.0 - d * d) ** 1.4)
    return best


def cloud_grid(levels: int, colour=(235, 235, 235), spread: float = 1.0) -> Image.Image:
    """The 64 x 64 cloud of nine soft lumps from a fixed seed, with a faint mottle, alpha in `levels`."""
    n, lumps, seed = 64, 9, 12
    cloud = smoke_lumps(seed, lumps, spread)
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


# Kenney's soft originals on main, measured: the alpha peak, the brightest colour and the total alpha
# mass (sum of alpha x brightest colour / 255). The soft set is fitted to these so it keeps their weight.
SOFT_TARGETS = {
    "smoke_01": {"peak": 188, "rgb": 206, "mass": 179956.0},
    "smoke_04": {"peak": 199, "rgb": 216, "mass": 345567.6},
    "slash_01": {"peak": 210, "rgb": 223, "mass": 110102.7},
}


def mass_of(image: Image.Image) -> float:
    """Total alpha weight of a picture: sum of alpha x brightest colour / 255."""
    total = 0.0
    for r, g, b, a in image.getdata():
        if a:
            total += a * max(r, g, b) / 255.0
    return total


PIXEL_GRID = 32      # the cut is 32 x 32 blocks, drawn back at 128
PIXEL_ALPHA_LEVELS = 4   # opacity in this many steps (0 is clear)
PIXEL_COLOUR_LEVELS = 6


def snap(value: int, levels: int) -> int:
    """Round a 0..255 value to the nearest of `levels` even steps."""
    step = 255.0 / (levels - 1)
    return int(round(round(value / step) * step))


def pixel_cut(image: Image.Image) -> Image.Image:
    """Cut a soft picture into chunky pixels: 32 x 32 blocks, few alpha and colour levels.

    Each block is the premultiplied average of its cells, so clear edges do not drag their colour
    in. The result is drawn back at the same size, with hard pixel edges. This is the pipeline
    that made the pack's pixel set, moved here so every pixel texture comes from one helper.
    """
    image = image.convert("RGBA")
    size = image.size
    px = image.load()
    small = Image.new("RGBA", (PIXEL_GRID, PIXEL_GRID))
    w, h = size[0] // PIXEL_GRID, size[1] // PIXEL_GRID
    for gy in range(PIXEL_GRID):
        for gx in range(PIXEL_GRID):
            bx, by = gx * size[0] // PIXEL_GRID, gy * size[1] // PIXEL_GRID
            r = g = b = a = 0.0
            for y in range(by, by + h):
                for x in range(bx, bx + w):
                    pr, pg, pb, pa = px[x, y]
                    r += pr * pa
                    g += pg * pa
                    b += pb * pa
                    a += pa
            count = w * h
            if a <= 0:
                small.putpixel((gx, gy), (0, 0, 0, 0))
                continue
            alpha = snap(int(a / count), PIXEL_ALPHA_LEVELS)
            if alpha == 0:
                small.putpixel((gx, gy), (0, 0, 0, 0))
                continue
            colour = (snap(int(r / a), PIXEL_COLOUR_LEVELS), snap(int(g / a), PIXEL_COLOUR_LEVELS),
                      snap(int(b / a), PIXEL_COLOUR_LEVELS))
            small.putpixel((gx, gy), colour + (alpha,))
    return small.resize(size, Image.NEAREST)


GLOW_STOPS_FILE = os.path.join(ROOT, "tools", "particle_glows.json")


def glow_stops(name: str) -> list:
    """The stop table for a round glow, from tools/particle_glows.json (shared with make_soft_glows.gd)."""
    with open(GLOW_STOPS_FILE, encoding="utf-8") as f:
        return json.load(f)[name]


def radial(stops: list) -> Image.Image:
    """A 128 px round picture from stops [distance / 64, alpha, grey], the same reading as the engine's gradient.

    grey (0..1) is optional; a stop without it is white. Between stops both values are interpolated.
    """
    image = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    px = image.load()
    for y in range(CANVAS):
        for x in range(CANVAS):
            r = math.hypot(x + 0.5 - 64.0, y + 0.5 - 64.0) / 64.0
            if r >= 1.0:
                continue
            for s0, s1 in zip(stops, stops[1:]):
                if s0[0] <= r <= s1[0]:
                    t = 0.0 if s1[0] == s0[0] else (r - s0[0]) / (s1[0] - s0[0])
                    alpha = s0[1] + (s1[1] - s0[1]) * t
                    grey = (s0[2] if len(s0) > 2 else 1.0) * (1 - t) + (s1[2] if len(s1) > 2 else 1.0) * t
                    if alpha > 0:
                        level = int(round(grey * 255))
                        px[x, y] = (level, level, level, int(round(alpha * 255)))
                    break
    return image


def grid_draw(cell) -> Image.Image:
    """Draw on the 32 x 32 grid: cell(gx, gy) gives (grey, alpha) for one block; alpha is 0, 85, 170 or 255."""
    small = Image.new("RGBA", (PIXEL_GRID, PIXEL_GRID), (0, 0, 0, 0))
    for gy in range(PIXEL_GRID):
        for gx in range(PIXEL_GRID):
            grey, alpha = cell(gx, gy)
            if alpha:
                small.putpixel((gx, gy), (grey, grey, grey, alpha))
    return finish(small)


def draw_disc() -> Image.Image:
    """A dim round disc with a slightly brighter rim: a flat fill, one block of rim at its edge."""
    radius = 13.0  # in blocks; the disc is 26 blocks across

    def cell(gx, gy):
        r = math.hypot(gx + 0.5 - 16, gy + 0.5 - 16)
        if r < radius - 1:
            return 51, 85
        if r < radius:
            return 153, 85
        return 0, 0

    return grid_draw(cell)


def draw_halo_ring() -> Image.Image:
    """A bright hollow ring with a soft halo outside it: the ring, then two steps of fading halo."""

    def cell(gx, gy):
        r = math.hypot(gx + 0.5 - 16, gy + 0.5 - 16)
        if 9.0 <= r < 10.0:
            return 255, 255
        if 10.0 <= r < 11.0:
            return 204, 85
        return 0, 0

    return grid_draw(cell)


def draw_flare_grid() -> Image.Image:
    """A small bright core with a one-block-tall streak across it, stepping down in brightness along its length."""

    def cell(gx, gy):
        dx, dy = abs(gx - 15.5), abs(gy - 15.5)
        if dy < 1 and dx < 1:
            return 204, 170
        if dy < 1 and dx < 3:
            return 204, 170 if dx < 2 else 85
        if dy < 1 and dx < 6:
            return 153, 85
        if max(dx, dy) < 2:
            return 153, 85
        return 0, 0

    return grid_draw(cell)


def draw_speckle(seed: int, radius: float, density: float, falloff: float = 1.0,
                 greys=(102, 153, 204)) -> Image.Image:
    """A cloud of dirt: specks are dense in the middle and thin out to a ragged edge.

    A block at distance r from the centre has chance density * (1 - r / radius) ** falloff of being
    a speck, so there is no hard round edge. Each speck is one of the greys, alpha 85 or 170.
    """
    rng = random.Random(seed)

    def cell(gx, gy):
        r = math.hypot(gx + 0.5 - 16, gy + 0.5 - 16)
        if r >= radius:
            return 0, 0
        chance = density * (1.0 - r / radius) ** falloff
        if rng.random() >= chance:
            return 0, 0
        return rng.choice(greys), rng.choice((85, 170))

    return grid_draw(cell)


def draw_scorch(seed: int = 4, core: float = 2.0, halo: float = 7.0, density: float = 0.5) -> Image.Image:
    """A burn mark: a bright core with a ragged grey haze of specks that thin out with distance."""
    rng = random.Random(seed)

    def cell(gx, gy):
        r = math.hypot(gx + 0.5 - 16, gy + 0.5 - 16)
        if r < core:
            return 255, 255
        if r >= halo:
            return 0, 0
        chance = density * (1.0 - (r - core) / (halo - core))
        if rng.random() >= chance:
            return 0, 0
        return 153, rng.choice((85, 170))

    return grid_draw(cell)


def draw_orb_ring(ring_r: float = 10.0, orb_r: float = 2.0) -> Image.Image:
    """Eight dim orbs in a ring: each orb is a flat disc, and each orb has its own grey (cycled)."""
    greys = (51, 102, 153)
    centres = [(16 + math.cos(k * math.tau / 8) * ring_r, 16 + math.sin(k * math.tau / 8) * ring_r)
               for k in range(8)]

    def cell(gx, gy):
        for k, (cx, cy) in enumerate(centres):
            if math.hypot(gx + 0.5 - cx, gy + 0.5 - cy) < orb_r:
                return greys[k % 3], 85
        return 0, 0

    return grid_draw(cell)


def draw_trace(half_length: float = 6.0) -> Image.Image:
    """A thin vertical trail one block wide: bright at its middle, stepping down to dim at both ends."""

    def cell(gx, gy):
        if gx != 15:
            return 0, 0
        d = abs(gy + 0.5 - 16) / half_length
        if d >= 1.0:
            return 0, 0
        return (204, 170) if d < 0.5 else (153, 85)

    return grid_draw(cell)


def draw_spark_streak(half_length: float = 13.0) -> Image.Image:
    """A single diagonal streak from lower left to upper right: white in the middle, dimmer at its ends."""
    ax, ay, bx, by = 16 - half_length * 0.7071, 16 + half_length * 0.7071, 16 + half_length * 0.7071, 16 - half_length * 0.7071
    dx, dy = bx - ax, by - ay
    length_sq = dx * dx + dy * dy

    def cell(gx, gy):
        px, py = gx + 0.5, gy + 0.5
        t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / length_sq))
        near = math.hypot(px - (ax + t * dx), py - (ay + t * dy))
        if near >= 1.0:
            return 0, 0
        if abs(t - 0.5) < 0.2:
            return 255, 255
        return (255, 170) if abs(t - 0.5) < 0.35 else (204, 85)

    return grid_draw(cell)


def draw_flame(half_width: float = 3.0, top: float = 10.0, bottom: float = 30.0) -> Image.Image:
    """A flame tongue: a teardrop, widest a third of the way up from its base, a point at the top,
    with a small white core and grey edges."""

    def cell(gx, gy):
        t = (gy + 0.5 - top) / (bottom - top)  # 0 at the tip, 1 at the base
        if t < 0 or t > 1:
            return 0, 0
        half = half_width * math.sin(math.pi * (t ** 0.8)) ** 0.8
        d = abs(gx + 0.5 - 16)
        if d >= half:
            return 0, 0
        if d < half * 0.3 and t > 0.4:
            return 255, 255
        return (204, 170) if d < half * 0.7 else (153, 85)

    return grid_draw(cell)


def draw_twirl(start: float, sweep: float, r_in: float, r_out: float,
               bright: tuple = (0.15, 0.7), core: tuple = (0.3, 0.5)) -> Image.Image:
    """A swirl arc in polar coordinates about the centre: from `start` degrees through `sweep` degrees.

    The arc is in the same place and runs the same way as main's, so a spinning twirl turns the same
    way. The outer edge is brighter, and the middle of the arc (`bright`, as fractions of the sweep)
    is brighter than its two dim tails.
    """

    def cell(gx, gy):
        dx, dy = gx + 0.5 - 16, gy + 0.5 - 16
        r = math.hypot(dx, dy)
        if not (r_in <= r < r_out):
            return 0, 0
        t = ((math.degrees(math.atan2(dy, dx)) - start) % 360.0) / sweep
        if t > 1.0:
            return 0, 0
        strong = bright[0] <= t <= bright[1]
        if r >= (r_in + r_out) / 2:
            if core[0] <= t <= core[1]:
                return 255, 255  # the white tip of the swirl
            return (204, 170) if strong else (204, 85)
        return (153, 85)

    return grid_draw(cell)


HOLE_SEED = 5


def hole_noise(size: int = CANVAS) -> list:
    """A smooth seeded noise field, 0..1 with a maximum of 1, for holes in a soft cloud.

    Two random grids (8 x 8 and 16 x 16) are scaled up smoothly and averaged, so the holes are
    of a few sizes, the way Kenney's clouds are, rather than one bubble pattern.
    """
    rng = random.Random(HOLE_SEED)
    fields = []
    for cells in (8, 16):
        grid = Image.new("F", (cells, cells))
        grid.putdata([rng.random() for _ in range(cells * cells)])
        fields.append(grid.resize((size, size), Image.BICUBIC))
    values = [(a + b) / 2 for a, b in zip(fields[0].getdata(), fields[1].getdata())]
    top = max(values)
    return [v / top for v in values]


def fit_alpha(image: Image.Image, peak: int, mass: float, shape: float = 1.0) -> Image.Image:
    """Keep the outline, but set the peak alpha to `peak` and the alpha weight to `mass`.

    The alpha is raised to `shape` (above 1 it thins the faint haze, which shrinks the footprint),
    then multiplied by hole_noise raised to a power k: a bigger k makes more holes and so lowers the
    weight. k is found by bisection over 0..6, then the result is checked: if its weight misses
    `mass` by more than 2%, it raises, so a shape that cannot reach its target is never saved quietly.
    """
    alpha = image.getchannel("A")
    top = max(alpha.getextrema()[1], 1)
    unit = [(a / top) ** shape for a in alpha.getdata()]
    colours = [max(r, g, b) / 255.0 for r, g, b, _ in image.getdata()]
    noise = hole_noise(image.width)

    def values_for(k: float) -> list:
        raw = [u * (n ** k) if u > 0 else 0.0 for u, n in zip(unit, noise)]
        scale = peak / max(max(raw), 1e-9)
        return [int(round(v * scale)) for v in raw]

    def weight(k: float) -> float:
        return sum(v * c for v, c in zip(values_for(k), colours))

    low, high = 0.0, 6.0
    for _ in range(40):
        mid = (low + high) / 2
        if weight(mid) > mass:
            low = mid
        else:
            high = mid
    k = (low + high) / 2
    got = weight(k)
    if abs(got / mass - 1.0) > 0.02:
        raise ValueError("fit_alpha: weight %.0f misses the target %.0f by more than 2%%" % (got, mass))
    out = image.copy()
    out.putalpha(Image.frombytes("L", image.size, bytes(values_for(k))))
    return out


# How far the soft cloud's lumps are spread (see smoke_lumps); chosen so the cloud's visible
# footprint matches Kenney's soft cloud.
SOFT_SMOKE_SPREAD = 1.3


def draw_soft_smoke() -> Image.Image:
    """The same cloud with smooth alpha and smooth edges, for the soft (non-pixel) smoke.

    Fitted to Kenney's soft cloud: its peak alpha, its brightest colour and its total alpha mass.
    """
    target = SOFT_TARGETS["smoke_01"]
    # The mottle repeats in diagonal stripes on the 64 grid; a light blur hides them once scaled up.
    image = cloud_grid(256, colour=(target["rgb"],) * 3, spread=SOFT_SMOKE_SPREAD)
    image = image.resize((CANVAS, CANVAS), Image.BILINEAR).filter(ImageFilter.GaussianBlur(2))
    return fit_alpha(image, target["peak"], target["mass"])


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


def draw_puff(smooth: bool = False, greys=PUFF_GREYS, spread: float = 1.0, seed: int = 3) -> Image.Image:
    """A dusty puff: overlapping discs, each 2 x 2 block a random one of four greys.

    The pixel version has hard edges and two alpha steps. The smooth version has the same discs and
    greys, with the alpha fading out over the last fifth of each disc and the picture scaled up
    smoothly, for the soft smoke.
    """
    n, lumps = 32, 7
    rng = random.Random(seed)
    discs = []
    for _ in range(lumps):
        angle = rng.uniform(0, math.tau)
        dist = rng.uniform(0, 7) * spread
        discs.append((15.5 + math.cos(angle) * dist, 15.5 + math.sin(angle) * dist,
                      rng.uniform(4.5, 7.5) * spread))
    blocks = {}
    for by in range(0, n, PUFF_BLOCK):
        for bx in range(0, n, PUFF_BLOCK):
            blocks[(bx, by)] = rng.choice(greys)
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
        # Scaled up and softened, so the blocks of grey do not show as squares.
        soft = image.resize((CANVAS, CANVAS), Image.BICUBIC).filter(ImageFilter.GaussianBlur(3))
        target = SOFT_TARGETS["smoke_04"]
        return fit_alpha(soft, target["peak"], target["mass"])
    return finish(image)


def draw_soft_slash(shape: float = 2.75) -> Image.Image:
    """A soft crescent: the bright arc of a slash, thick at its middle and thin at both ends.

    `shape` is the fit's alpha power (see fit_alpha); the pixel slash uses a lower one, because the
    4 x 4 cut thins the faint edge.
    """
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
            alpha = 255 * fade * min(along, 1.0)
            if alpha > 1.0:
                px[x, y] = (223, 223, 223, int(round(alpha)))
    target = SOFT_TARGETS["slash_01"]
    # shape 2.75 thins the arc's faint edges so its footprint is close to Kenney's (box 0.83 on the gate);
    # above about 2.75 the weight without holes falls under the target and the fit raises
    return fit_alpha(image, target["peak"], target["mass"], shape=shape)


# The pixel set, in art/particles_px.
TEXTURES = {
    "circle_05.png": draw_dot,
    "smoke_01.png": draw_smoke,
    "star_04.png": draw_star,
    "spark_04.png": draw_spark,
    "smoke_04.png": draw_puff,
    # the soft slash cut to pixels; shape 2.5 keeps its footprint through the 4 x 4 cut (see the gate)
    "slash_01.png": lambda: pixel_cut(draw_soft_slash(shape=2.5)),
    # the round glows: the pixel cut of their fitted stops. light_01 has its own pixel stops with a
    # wider faint halo, so the light shaft keeps the spread and brightness of the pack's picture; the
    # soft light_01.tres (the lamp) is unchanged.
    "circle_01.png": draw_disc,
    "circle_02.png": draw_halo_ring,
    "circle_03.png": lambda: pixel_cut(radial(glow_stops("circle_03"))),
    "flare_01.png": draw_flare_grid,
    "light_01.png": lambda: pixel_cut(radial(glow_stops("light_01_pixel"))),
    # the ground and burn shapes, drawn on the grid: a speckle cloud of dirt (seeded) and a burn mark
    "dirt_01.png": lambda: draw_speckle(1, 12.0, 1.0, 1.0),
    "dirt_02.png": lambda: draw_speckle(2, 13.0, 1.0, 1.0),
    "scorch_02.png": lambda: draw_scorch(4, 2.0, 8.0, 1.0),
    # the streaks and the flame: drawn on the grid
    "magic_02.png": lambda: draw_orb_ring(9.0, 2.5),
    "trace_01.png": lambda: draw_trace(10.0),
    "spark_01.png": lambda: draw_spark_streak(13.0),
    "flame_05.png": lambda: draw_flame(3.5, 8.0, 24.0),
    # the swirls: one polar drawer, at main's angles so a spinning twirl turns the same way
    "twirl_01.png": lambda: draw_twirl(210, 180, 10.0, 14.0, (0.15, 0.7), (0.3, 0.5)),
    "twirl_02.png": lambda: draw_twirl(270, 120, 10.0, 14.0, (0.25, 0.75)),
    # the clouds: draw_puff with its own seed and spread (smoke_07 is the veil's haze)
    "smoke_02.png": lambda: draw_puff(False, PUFF_GREYS, 0.95, 4),
    "smoke_07.png": lambda: draw_puff(False, PUFF_GREYS, 1.2, 9),
}

# The soft set in art/particles: smooth clouds and the slash, not pixel art.
SOFT_OUT_DIR = os.path.join(ROOT, "art", "particles")
SOFT_TEXTURES = {
    "smoke_01.png": draw_soft_smoke,
    "smoke_04.png": lambda: draw_puff(smooth=True),
    "slash_01.png": draw_soft_slash,
}


# The menu's motes: small round orbs of light that drift out from the words and signs of the menu.
# Each is drawn at the size it is shown (one art pixel to one screen pixel, scaled by whole numbers
# in the menu), so no pixel is lost. A bright lilac core with a faint outer halo, so it reads as
# light
# on the pale parchment; a dark rim made the earlier motes look like specks of dirt.
MOTE_CORE = (252, 240, 255)
MOTE_MID = (214, 168, 255)
MOTE_HALO = (176, 120, 255)


def draw_mote(size: int) -> Image.Image:
    """A round orb `size` pixels across: bright centre, lilac body, faint violet halo outside it."""
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    centre = (size - 1) / 2.0
    for y in range(size):
        for x in range(size):
            dist = math.hypot(x - centre, y - centre)
            if dist <= size / 2.0 - 1.5:
                colour, alpha = MOTE_CORE, 255
            elif dist <= size / 2.0 - 0.5:
                colour, alpha = MOTE_MID, 230
            elif dist <= size / 2.0 + 0.5:
                colour, alpha = MOTE_HALO, 90
            else:
                continue
            image.putpixel((x, y), colour + (alpha,))
    return image


MENU_TEXTURES = {
    "mote_5.png": lambda: draw_mote(5),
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
    for name, draw in MENU_TEXTURES.items():
        path = os.path.join(OUT_DIR, name)
        draw().save(path, optimize=True)
        print("wrote", path)


if __name__ == "__main__":
    main()
