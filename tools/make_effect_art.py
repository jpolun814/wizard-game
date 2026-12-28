"""Draws the spell and creature effects that PixelFx shows (sizes and frame counts in scripts/fx/pixel_art.gd), each at the very size the game shows it,
so no node is enlarged. Never edit those PNGs by hand: change this file and run it.

    python tools/make_effect_art.py

Every effect is a field of numbers over the frame, cut into a few flat colors:
  fire       a flame shape (a signed distance, https://iquilezles.org/articles/distfunctions2d/) broken up by fractal noise
             (https://iquilezles.org/articles/fbm/) that scrolls upward (the classic fire effect, https://lodev.org/cgtutor/fire.html)
  lightning  midpoint displacement (https://krazydad.com/bestiary/bestiary_lightning.html)
  swirls     the same noise read in polar coordinates, turned along a spiral
Each loop closes: what scrolls or turns comes back round to where it began after the last frame.
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "fx")
TAU = math.tau

# hottest first
FIRE = [(255, 244, 204), (255, 208, 96), (250, 146, 44), (224, 90, 30), (180, 46, 28), (112, 24, 34)]
BOLT = [(255, 255, 255), (255, 248, 204), (250, 214, 112), (206, 140, 60)]
WHITES = [(255, 255, 255), (226, 232, 238), (178, 188, 204), (128, 138, 160)]  # tinted by the game
ICE = [(244, 253, 255), (172, 232, 248), (92, 184, 232), (46, 112, 188), (28, 58, 120)]
MUD = [(188, 154, 104), (146, 112, 70), (106, 78, 48), (72, 50, 30), (46, 32, 20)]
SHIELD = [(214, 240, 255), (132, 190, 255), (82, 128, 226), (52, 74, 166)]


# ---------------------------------------------------------------- fields

def grid(w, h):
    yy, xx = np.mgrid[0:h, 0:w].astype(float)
    return xx + 0.5, yy + 0.5


def lattice(x, y, table):
    """Value noise from a table of random numbers that repeats both ways."""
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - x0, y - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    rows, cols = table.shape
    at = lambda i, j: table[j % rows, i % cols]
    top = at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx
    low = at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx
    return top * (1 - fy) + low * fy


def noise(x, y, cell_x, cell_y, seed, repeat_x=64, repeat_y=64):
    """Two octaves of value noise, about -1 to 1. It repeats every repeat_x cells across and repeat_y cells down, so a scroll of that many cells closes."""
    rng = np.random.RandomState(seed)
    a = rng.rand(repeat_y, repeat_x) * 2 - 1
    b = rng.rand(repeat_y * 2, repeat_x * 2) * 2 - 1
    return lattice(x / cell_x, y / cell_y, a) * 0.68 + lattice(2 * x / cell_x, 2 * y / cell_y, b) * 0.32


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def cut(value, colors, steps, alpha=None):
    """A picture from a field: where it reaches steps[i] it takes colors[i] (the first that fits), and below the last it is clear."""
    px = np.zeros((*value.shape, 4), np.uint8)
    for level, color in reversed(list(zip(steps, colors))):
        px[value >= level] = (*color, 255)
    if alpha is not None:
        px[..., 3] = np.where(px[..., 3] > 0, np.clip(alpha, 0, 255), 0).astype(np.uint8)
    return px


def over(base, top):
    out = base.copy()
    sel = top[..., 3] > 0
    out[sel] = top[sel]
    return out


def strip(name, frames):
    h, w = frames[0].shape[:2]
    assert w * len(frames) <= 16384, (name, w * len(frames))
    sheet = Image.new("RGBA", (w * len(frames), h))
    for i, frame in enumerate(frames):
        sheet.paste(Image.fromarray(frame), (i * w, 0))
    sheet.save(os.path.join(OUT, name + ".png"), optimize=True)
    print('\t"%s": {"size": Vector2(%d, %d), "frames": %d},' % (name, w, h, len(frames)))


# ---------------------------------------------------------------- fire

def flame_frame(w, h, k, count, seed, heat_scale=1.0):
    """One frame of a flame standing on the bottom edge: a drop shape, fat low down, with tongues torn off it by noise that climbs."""
    x, y = grid(w, h)
    up = (h - y) / h  # 0 at the foot, 1 at the top
    across = (x - w / 2.0) / (w / 2.0)
    cell = float(np.clip(w * 0.3, 5.0, 14.0))
    rise = k / count * 8 * cell * 1.5  # eight cells in a loop
    lean = noise(x, y + rise, cell * 1.6, cell * 1.5, seed + 5, repeat_y=8) * (up ** 1.1) * 0.55
    wide = np.where(up < 0.22, 0.62 + 1.5 * up, 0.95 * np.clip((1.0 - up) / 0.78, 0, 1) ** 0.85)
    body = 1.0 - np.abs(across + lean) / np.maximum(wide, 0.02)
    torn = noise(x, y + rise, cell, cell * 1.5, seed, repeat_y=8)
    heat = body * 0.95 + torn * (0.25 + 0.95 * up) - 0.5 * up ** 2 + 0.05
    heat -= smooth(0.0, 0.06, 0.05 - up) * 0.4  # the foot is rounded off
    heat[(wide <= 0.02) | (np.abs(across) > 0.96) | (y < 1.5)] = -1
    px = cut(heat * heat_scale, FIRE, (1.02, 0.78, 0.55, 0.36, 0.2, 0.08))
    return px


FIRE_HEIGHTS = (32, 40, 48, 56, 64, 80, 96, 112, 124)


def fire_width(h):
    return max(14, int(round(h * 0.4 / 2)) * 2)


def flames():
    """A standing flame in each height the game lights: fire_<height> and, for a fire of many, a second shape fire_<height>_b."""
    for h in FIRE_HEIGHTS:
        for tag, seed in (("", 11), ("_b", 31)):
            strip("fire_%d%s" % (h, tag), [flame_frame(fire_width(h), h, k, 8, seed + h) for k in range(8)])


def fire_wall():
    """A broad curtain of flame, for the walls that close the last world: three flames side by side on one foot."""
    w, h = 84, 154
    frames = []
    for k in range(8):
        px = np.zeros((h, w, 4), np.uint8)
        for left, wide, tall, seed, shift in ((0, 46, 112, 51, 3), (40, 44, 128, 61, 5), (12, 60, 154, 71, 0)):
            part = flame_frame(wide, tall, (k + shift) % 8, 8, seed)
            layer = np.zeros_like(px)
            layer[h - tall:, left:left + wide] = part
            # the hotter color wins where two flames cross
            rank = lambda a: np.select([(a[..., :3] == c).all(-1) & (a[..., 3] > 0) for c in FIRE], range(len(FIRE), 0, -1), 0)
            sel = rank(layer) > rank(px)
            px[sel] = layer[sel]
        frames.append(px)
    strip("fire_wall", frames)


def ember():
    """The fleck of fire that flies off whatever burns: a small hot teardrop (the particle effects stretch it a little each way)."""
    art = ["..4....",
           "..43...",
           ".4324..",
           ".32124.",
           "4210124",
           "3210013",
           "4321134",
           ".43334.",
           "..444.."]
    px = np.zeros((len(art), len(art[0]), 4), np.uint8)
    for j, row in enumerate(art):
        for i, c in enumerate(row):
            if c != ".":
                px[j, i] = (*FIRE[int(c)], 255)
    strip("ember", [px])


# ---------------------------------------------------------------- shots

def fireball():
    """The molten rock a volcano or a lava lake throws: flies to the right, its middle at x 50, y 16, with fire streaming off behind."""
    w, h = 64, 32
    x, y = grid(w, h)
    frames = []
    rng = random.Random(8)
    for k in range(9):
        shift = k / 9 * 8 * 9
        t = np.clip((x - 2) / 48.0, 0, 1)
        half = np.where(x <= 50, 1.0 + 11.0 * t ** 1.4, np.sqrt(np.clip(12.0 ** 2 - (x - 50) ** 2, 0, None)))
        wave = noise(x + shift, y, 9, 6, 12, repeat_x=8)
        lift = np.sin((x + shift) * TAU / 36.0) * (1 - t) * 3.0
        d = 1.0 - np.abs(y - 16 - lift) / np.maximum(half, 0.01)
        heat = d * (0.5 + 0.5 * t) + wave * (0.75 - 0.55 * t)
        heat[(x > 62) | (half <= 0)] = -1
        px = cut(heat, FIRE[1:], (0.82, 0.62, 0.44, 0.26, 0.1))
        # the rock: dark, turning, its cracks glowing
        turn = k / 9 * TAU
        a = np.arctan2(y - 16, x - 50)
        r = np.hypot(x - 50, y - 16)
        edge = 8.6 + np.sin(3 * (a - turn)) * 0.9 + np.sin(5 * (a - turn) + 1.7) * 0.6
        u, v = 50 + r * np.cos(a - turn), 16 + r * np.sin(a - turn)
        seam = np.abs(noise(u, v, 6, 6, 4)) < 0.13
        lit = (x - 50) * 0.5 - (y - 16) * 0.8 > 2
        rock = np.zeros_like(px)
        rock[r <= edge] = (62, 30, 30, 255)
        rock[(r <= edge) & lit] = (96, 50, 40, 255)
        rock[(r <= edge) & seam] = (*FIRE[2], 255)
        rock[(r <= edge - 4) & seam] = (*FIRE[1], 255)
        rock[(r <= edge) & (r > edge - 1.2)] = (*FIRE[2], 255)
        px = over(px, rock)
        for i in range(6):  # sparks left behind
            sx = (rng.uniform(2, 30) - k * 4.0) % 30 + 1
            sy = 16 + rng.uniform(-11, 11)
            px[int(sy) % h, int(sx)] = (*FIRE[1 + i % 3], 255)
        frames.append(px)
    strip("fireball", frames)


def magic_bolt():
    """A creature's shot, in grays for the game to color: a bright mote with two sparks wheeling round it and a short wake behind (it flies to the right)."""
    w = h = 32
    x, y = grid(w, h)
    frames = []
    for k in range(6):
        turn = k / 6 * TAU
        r = np.hypot(x - 20, y - 16)
        a = np.arctan2(y - 16, x - 20)
        value = 1.35 - r / 7.0 + 0.16 * np.sin(4 * a + turn * 2)
        t = np.clip((x - 2) / 18.0, 0, 1)
        tail = (1.0 - np.abs(y - 16 - np.sin(x * 0.55 + turn) * 2.2 * (1 - t)) / (0.6 + 3.8 * t)) * t
        tail[x > 20] = 0
        value = np.maximum(value, tail * 0.75)
        px = cut(value, WHITES, (0.85, 0.55, 0.32, 0.14))
        for i in range(2):
            ang = turn / 2 + i * math.pi
            sx, sy = 20 + math.cos(ang) * 8.5, 16 + math.sin(ang) * 8.5
            for dx, dy, c in ((0, 0, 0), (1, 0, 1), (-1, 0, 1), (0, 1, 1), (0, -1, 1)):
                px[int(sy) + dy, int(sx) + dx] = (*WHITES[c], 255)
        frames.append(px)
    strip("magic_bolt", frames)


def laser_bolt():
    """A sentinel's laser, long and thin, flying to the right; grays for the game to color."""
    w, h = 96, 20
    x, y = grid(w, h)
    frames = []
    for k in range(4):
        along = np.clip(1.0 - np.abs(x - 48) / 46.0, 0, 1)
        half = 6.0 * along ** 0.45 + noise(x + k * 12, y, 6, 8, 7, repeat_x=8) * 1.6
        value = 1.0 - np.abs(y - 10) / np.maximum(half, 0.01)
        value[along <= 0] = -1
        frames.append(cut(value, WHITES, (0.62, 0.4, 0.2, 0.05)))
    strip("laser_bolt", frames)


def blast_ring():
    """Where a creature's shot bursts: a flash, then a broken ring flying outward. Grays for the game to color."""
    w = h = 64
    x, y = grid(w, h)
    r = np.hypot(x - 32, y - 32)
    a = np.arctan2(y - 32, x - 32)
    frames = []
    rng = random.Random(3)
    rays = [(rng.uniform(0, TAU), rng.uniform(0.7, 1.0)) for _ in range(11)]
    for k in range(8):
        p = (k + 1) / 8.0
        rad = 6 + 24 * (1 - (1 - p) ** 2)
        thick = 6.5 * (1 - p) + 0.8
        gaps = noise(a / TAU * 14, r * 0, 1, 1, 22, repeat_x=14)
        value = 1.0 - np.abs(r - rad) / thick + gaps * p * 1.3
        value[np.abs(r - rad) > thick] = -1
        if k < 3:
            value = np.maximum(value, 1.4 - r / (11.0 - k * 2.5))
        px = cut(value - p * 0.45, WHITES, (0.5, 0.25, 0.02, -0.25))
        for ang, reach in rays:
            for step in range(4):
                d = rad * reach + 3 - step
                sx, sy = 32 + math.cos(ang) * d, 32 + math.sin(ang) * d
                if 0 <= sx < w and 0 <= sy < h and step < 4 * (1 - p) + 1:
                    px[int(sy), int(sx)] = (*WHITES[min(step, 3)], 255)
        frames.append(px)
    strip("blast_ring", frames)


def dark_orb():
    """The magic a creature gathers before it shoots, at the three sizes it swells through: a dark heart in a churning bright rim. Grays for the game."""
    for side in (16, 32, 48):
        x, y = grid(side, side)
        half = side / 2.0
        r = np.hypot(x - half, y - half) / half
        a = np.arctan2(y - half, x - half)
        frames = []
        for k in range(6):
            swirl = a / TAU * 7 + r * 2.5 - k / 6.0 * 7
            torn = noise(swirl, r * 3, 1, 1, 40 + side, repeat_x=7)
            rim = 1.0 - np.abs(r - 0.62) / 0.3 + torn * 0.7
            rim[r > 0.99] = -1
            px = cut(rim, WHITES, (0.8, 0.55, 0.3, 0.1))
            heart = np.zeros_like(px)
            heart[r < 0.46 + torn * 0.08] = (30, 20, 44, 255)
            heart[r < 0.2 + torn * 0.1] = (70, 54, 96, 255)
            frames.append(over(px, heart))
        strip("dark_orb_%d" % side, frames)


def wind_bolt():
    """A gust: three curling streaks of air racing to the right. Pale, for the game to color."""
    w = h = 32
    frames = []
    for k in range(6):
        img = Image.new("RGBA", (w, h))
        d = ImageDraw.Draw(img)
        for row, (cy, length, lag, curl) in enumerate(((9, 20, 0, -1), (17, 28, 3, 1), (24, 16, 1, 1))):
            head = 3 + ((k * 4 + lag * 5) % 24) + 5
            points = [(head - i, cy + math.sin(i * 0.32 + row) * 1.6) for i in range(length)]
            hx, hy = points[0]
            hook = [(hx + math.sin(t / 8.0 * 4.4) * 3.2, hy + curl * (1 - math.cos(t / 8.0 * 4.4)) * 2.6) for t in range(9)]
            for i in range(len(points) - 1):
                tone = WHITES[0] if i < length * 0.35 else WHITES[1] if i < length * 0.7 else WHITES[2]
                d.line([points[i], points[i + 1]], fill=(*tone, 255), width=2 if i < length * 0.5 else 1)
            d.line(hook, fill=(*WHITES[0], 255), width=1)
        frames.append(np.array(img))
    strip("wind_bolt", frames)


# ---------------------------------------------------------------- the great effects

# how wide and high a wizard's, a bear's and a golem's bodies are (FormBody, whose test holds the strips to them)
WIZARD_BOX = (24, 74)
SHIELD_BOXES = {"shield": WIZARD_BOX, "shield_bear": (96, 61), "shield_golem": (89, 105)}


def shield():
    """The Barrier round a wizard, a bear and a golem, one strip for each size it is shown at: past the corners of each body as far as it passes a
    wizard's (BarrierBubble.radius_round)."""
    for name, box in SHIELD_BOXES.items():
        shield_strip(name, 2 * round((96 + math.hypot(*box) - math.hypot(*WIZARD_BOX)) / 2))


def shield_strip(name, side):
    """A bubble of pale glass, bright at the rim, with two glints travelling round it (drawn added onto what is behind). Only its radius grows with
    its side: the rim, the film and the glints are as thick in pixels at every size."""
    half = side // 2
    x, y = grid(side, side)
    r = np.hypot(x - half, y - half)
    a = np.arctan2(y - half, x - half)
    cells = round(12 * side / 96)  # of film round the bubble, so they stay as long
    frames = []
    for k in range(6):
        t = k / 6.0
        edge = half - 3.0 + np.sin(a * 3 + t * TAU) * 0.8 + np.sin(a * 5 - t * TAU) * 0.6
        film = noise(a / TAU * cells + t * cells, r / 9.0, 1, 1, 77, repeat_x=cells)
        value = np.zeros_like(r)
        rim = smooth(edge - 13, edge, r) + film * 0.25 * smooth(edge - 20, edge - 4, r)
        value = np.where(r <= edge, rim, 0)
        px = cut(value, SHIELD, (0.93, 0.7, 0.42, 0.2))
        px[..., 3] = np.where(px[..., 3] > 0, np.select([value >= 0.93, value >= 0.7, value >= 0.42], [255, 220, 165], 90), 0)
        for glint in (t * TAU / 2 - 2.3, t * TAU / 2 - 2.3 + math.pi):
            d = np.angle(np.exp(1j * (a - glint)))
            arc = (np.abs(r - edge + 6) < 1.6) & (np.abs(d) < 0.42 - np.abs(r - edge + 6) * 0.12)
            px[arc] = (255, 255, 255, 220)
        frames.append(px)
    strip(name, frames)


def vortex():
    """The black hole's singularity, 300 px across: a dark void eye wrapped in shredded violet dust
    streams, ordered Bayer dither, and a broken glowing photon ring. Violet-white for the game to darken.
    Rendered natively at 300x300 (1 art pixel = 1 world pixel)."""
    side, count = 300, 24
    x, y = grid(side, side)
    r = np.hypot(x - side * 0.5, y - side * 0.5) / (side * 0.41)
    a = np.arctan2(y - side * 0.5, x - side * 0.5)
    colors = [
        (244, 232, 255),
        (188, 150, 236),
        (124, 82, 184),
        (72, 42, 128),
        (38, 18, 70),
    ]
    bayer = np.array([
        [0, 8, 2, 10],
        [12, 4, 14, 6],
        [3, 11, 1, 9],
        [15, 7, 13, 5],
    ], dtype=float) / 16.0
    by = np.arange(side)[:, None] & 3
    bx = np.arange(side)[None, :] & 3
    dither = (bayer[by, bx] - 0.5) * 0.14
    frames = []
    for k in range(count):
        t = k / count
        ang_loop = t * TAU
        # Logarithmic inflow warped by asymmetric noise so arms break into torn filaments
        wind = a / TAU + np.log(np.maximum(r, 0.06)) * 0.62
        warp = noise(
            np.cos(a) * (1.8 + r * 2.4) + np.cos(ang_loop) * 0.8,
            np.sin(a) * (1.8 + r * 2.4) + np.sin(ang_loop) * 0.8,
            1.1, 1.1, 19, repeat_x=12, repeat_y=12,
        )
        # Mix 2 broad arms + 5 finer shredded streaks + crisp 1px micro-wisps looping cleanly
        # Wind multipliers are exact multiples of repeat_x so there is no seam at a = +/-pi.
        broad = np.sin((wind * 2.0 - t) * TAU + warp * 2.6)
        shred = np.sin((wind * 5.0 - t * 2.0) * TAU + warp * 3.8)
        dust = noise(wind * 18.0 - t * 6.0, r * 8.5, 1.0, 1.0, 5, repeat_x=6, repeat_y=12)
        grit = noise(wind * 36.0 - t * 12.0, r * 18.0, 1.0, 1.0, 13, repeat_x=12, repeat_y=16)
        micro = noise(wind * 72.0 - t * 24.0, r * 34.0, 1.0, 1.0, 29, repeat_x=24, repeat_y=24)

        fade_out = smooth(1.16, 0.42, r)
        accretion = (0.36 * broad + 0.28 * shred + 0.42 * dust + 0.22 * grit + 0.14 * micro + 0.44) * fade_out

        # Uneven glowing photon ring cradling the dark event horizon
        horizon_r = 0.21 + 0.022 * np.sin(a * 3.0 - ang_loop) + 0.018 * warp
        photon = np.exp(-((r - horizon_r - 0.028) / 0.048) ** 2) * (0.72 + 0.42 * np.sin(a - ang_loop + warp))

        value = accretion + photon * 0.85 + dither
        value[r > 1.16] = 0.0
        px = cut(value, colors, (0.98, 0.74, 0.52, 0.34, 0.19))

        # Pitch-dark abyss eye with ragged edge rather than a sterile circle
        void = r < horizon_r
        px[void] = (8, 3, 18, 255)
        # Broken pale sparks skimming the event horizon
        glint = (r >= horizon_r) & (r < horizon_r + 0.016) & ((photon + dust * 0.3) > 0.70)
        px[glint] = (*colors[0], 255)

        frames.append(px)
    strip("vortex", frames)


def ring():
    """A Push: a ring of driven air bursting outward to 112 px across. White for the game to color."""
    side = 120
    x, y = grid(side, side)
    r = np.hypot(x - 60, y - 60)
    a = np.arctan2(y - 60, x - 60)
    frames = []
    count = 15
    for k in range(count):
        p = (k + 1) / count
        out = 1 - (1 - p) ** 2.4
        rad = 8 + 48 * out
        thick = 9.0 * (1 - p) + 1.0
        streaks = noise(a / TAU * 30, r * 0 + k * 0.15, 1, 1, 9, repeat_x=30)
        value = 1.0 - np.abs(r - rad + thick * 0.4) / thick + streaks * (0.25 + p * 0.9)
        value[(r > rad + 2 + np.maximum(streaks, 0) * 3) | (r < rad - thick * 2.4)] = -1
        inner = 1.0 - np.abs(r - rad * 0.62) / (thick * 0.35) + streaks * 1.1 - 0.35 - p * 0.4
        px = cut(np.maximum(value, inner) - p * 0.35, WHITES, (0.62, 0.4, 0.16, -0.08))
        frames.append(px)
    strip("ring", frames)


def blast_small():
    """An explosion about 60 px across: a white flash, a ball of fire boiling outward, then smoke breaking up."""
    side = 64
    x, y = grid(side, side)
    r = np.hypot(x - 32, y - 32)
    smoke = [(112, 92, 90), (78, 62, 68), (52, 42, 50)]
    frames = []
    for k in range(8):
        p = k / 7.0
        rad = 11 + 19 * (1 - (1 - p) ** 2.2)
        boil = noise(x, y - k * 2.5, 9, 9, 17) * 0.8 + noise(x, y - k * 1.5, 4, 4, 19) * 0.3
        d = 1.0 - r / rad + boil * 0.55
        heat = d * 1.7 + 0.45 - p * 1.35
        px = np.zeros((side, side, 4), np.uint8)
        cloud = (d > 0.04) & (boil + d * 0.8 > (p - 0.55) * 1.7)
        px[cloud] = (*smoke[2], 255)
        px[cloud & (d + (32 - y) / 90.0 > 0.28)] = (*smoke[1], 255)
        px[cloud & (d + (32 - y) / 60.0 > 0.55)] = (*smoke[0], 255)
        fire = cut(heat, FIRE, (1.25, 0.95, 0.7, 0.48, 0.3, 0.15))
        fire[~cloud] = 0
        px = over(px, fire)
        if k == 0:
            px[r < 14] = (*FIRE[0], 255)
        if p > 0.6:
            px[..., 3] = (px[..., 3] * (1.0 - (p - 0.6) * 1.3)).astype(np.uint8)
        frames.append(px)
    strip("blast_small", frames)


def lightning():
    """A bolt from the middle of the bottom edge up to the top, forked, in the lengths the game crackles."""
    for tall in (100, 140, 200, 300, 440):
        wide = tall // 2
        rng = random.Random(tall)
        frames = []
        for k in range(7):
            img = Image.new("RGBA", (wide, tall))
            d = ImageDraw.Draw(img)

            def path(a, b, sway, depth):
                points = [a, b]
                for _ in range(depth):  # midpoint displacement
                    made = [points[0]]
                    for p, q in zip(points, points[1:]):
                        length = math.dist(p, q) or 1.0
                        off = rng.uniform(-sway, sway)
                        made.append(((p[0] + q[0]) / 2 - (q[1] - p[1]) / length * off, (p[1] + q[1]) / 2 + (q[0] - p[0]) / length * off))
                        made.append(q)
                    points, sway = made, sway * 0.55
                return [(min(max(px, 3), wide - 4), min(max(py, 2), tall - 1)) for px, py in points]

            main = path((wide / 2, tall - 1), (wide / 2 + rng.uniform(-wide * 0.18, wide * 0.18), 4), wide * 0.2, 6)
            forks = []
            for _ in range(4):
                i = rng.randrange(8, len(main) - 8)
                start = main[i]
                side = rng.choice((-1, 1))
                end = (start[0] + side * rng.uniform(0.15, 0.38) * wide, start[1] - rng.uniform(0.08, 0.2) * tall)
                forks.append(path(start, end, wide * 0.08, 4))
            fade = 1.0 if k < 4 else 1.0 - (k - 3) * 0.24
            grow = min(1.0, 0.55 + k * 0.45)
            shown = main[:max(2, int(len(main) * grow))]
            for points, widths in [(f, (3, 1, 0)) for f in forks if k > 0 and k < 6] + [(shown, (7, 4, 2))]:
                for color, width in zip((BOLT[3], BOLT[2], BOLT[0]), widths):
                    width = int(round(width * fade))
                    if width > 0:
                        alpha = 120 if color == BOLT[3] else 255
                        d.line(points, fill=(*color, alpha), width=width, joint="curve")
            frames.append(np.array(img))
        strip("lightning_%d" % tall, frames)


def ice_burst():
    """Ice snapping shut: shards of ice shooting out from the middle and shattering into frost, 75 and 150 px across."""
    for side in (100, 200):
        reach = side * 0.375
        rng = random.Random(side)
        count = 24
        shards = [(i / (11 if side == 100 else 17) * TAU + rng.uniform(-0.2, 0.2), rng.uniform(0.6, 1.0), rng.uniform(0.07, 0.13))
                  for i in range(11 if side == 100 else 17)]
        flecks = [(rng.uniform(0, TAU), rng.uniform(0.3, 1.15), rng.uniform(0, 1)) for _ in range(side // 3)]
        frames = []
        for k in range(count):
            p = k / (count - 1)
            img = Image.new("RGBA", (side, side))
            d = ImageDraw.Draw(img)
            out = min(1.0, p / 0.3)
            out = 1 - (1 - out) ** 2
            gone = max(0.0, (p - 0.5) / 0.5)
            c = side / 2.0
            for ang, length, fat in shards:
                tip = reach * length * out
                root = tip * (0.1 + 0.9 * gone)
                thick = reach * fat * (1 - gone * 0.7)
                at = lambda dist, off: (c + math.cos(ang) * dist - math.sin(ang) * off, c + math.sin(ang) * dist + math.cos(ang) * off)
                mid = root + (tip - root) * 0.55
                if tip - root > 1.5:
                    d.polygon([at(root, 0), at(mid, thick), at(tip, 0), at(mid, -thick)], fill=(*ICE[2], 255), outline=(*ICE[3], 255))
                    d.polygon([at(root, 0), at(mid, thick * 0.75), at(tip - 1, 0)], fill=(*ICE[1], 255))
                    d.line([at(root + 1, 0), at(tip - 1, 0)], fill=(*ICE[0], 255), width=1)
            if p < 0.3:
                glow = reach * 0.3 * (1 - p / 0.3) + 2
                d.ellipse([c - glow, c - glow, c + glow, c + glow], fill=(*ICE[0], 255))
            for ang, far, when in flecks:
                if p > 0.15 + when * 0.3 and p < 0.75 + when * 0.25:
                    dist = reach * far * (0.5 + 0.6 * p)
                    fx, fy = int(c + math.cos(ang) * dist), int(c + math.sin(ang) * dist + 6 * p * p)
                    d.point((fx, fy), fill=(*ICE[0], 255))
                    if when > 0.65:
                        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                            d.point((fx + dx, fy + dy), fill=(*ICE[1], 255))
            px = np.array(img)
            if p > 0.7:
                px[..., 3] = (px[..., 3] * (1.0 - (p - 0.7) / 0.3 * 0.85)).astype(np.uint8)
            frames.append(px)
        strip("ice_burst_%d" % side, frames)


def mud_bubbles():
    """Bubbles of marsh gas swelling out of mud and bursting. The mud's surface is 10 px under the middle of the frame."""
    w, h, count, floor = 56, 40, 32, 30
    spots = [(11, 6.0, 0), (30, 9.0, 11), (45, 5.0, 21), (21, 3.5, 25), (40, 3.0, 5)]  # across, radius, when it starts
    frames = []
    for k in range(count):
        img = Image.new("RGBA", (w, h))
        d = ImageDraw.Draw(img)
        for cx, radius, start in spots:
            age = ((k - start) % count) / count
            if age < 0.55:  # swelling
                r = radius * (0.3 + 0.7 * age / 0.55)
                top = floor - r * 1.25
                d.chord([cx - r, top, cx + r, top + r * 2.3], 150, 390, fill=(*MUD[2], 255), outline=(*MUD[4], 255))
                if r > 2.5:
                    d.arc([cx - r + 1.5, top + 1.5, cx + r - 1.5, top + r * 2.0], 190, 290, fill=(*MUD[0], 255))
                d.line([cx - r - 1, floor, cx + r + 1, floor], fill=(*MUD[1], 255))
            elif age < 0.8:  # burst: a splash of drops and a ring left on the surface
                t = (age - 0.55) / 0.25
                for i in range(7):
                    ang = -math.pi * (0.08 + 0.84 * i / 6.0)
                    dist = radius * (0.8 + 1.0 * t)
                    x = cx + math.cos(ang) * dist
                    y = floor - radius * 0.8 + math.sin(ang) * dist + 9 * t * t
                    if y < floor:
                        d.rectangle([x, y, x + (1 if radius > 4 and t < 0.6 else 0), y + (1 if radius > 4 and t < 0.6 else 0)], fill=(*MUD[i % 2], 255))
                d.arc([cx - radius * (1 + t), floor - 2, cx + radius * (1 + t), floor + 2], 0, 360, fill=(*MUD[1], int(255 * (1 - t))))
        frames.append(np.array(img))
    strip("bubbles", frames)


def main():
    flames()
    fire_wall()
    ember()
    fireball()
    magic_bolt()
    laser_bolt()
    blast_ring()
    dark_orb()
    wind_bolt()
    shield()
    vortex()
    ring()
    blast_small()
    lightning()
    ice_burst()
    mud_bubbles()


if __name__ == "__main__":
    main()
