"""The graveyard's stonework, drawn with the same rig and canvas as the other props (props.py): four grave markers for the grave fields, and the gargoyle
and flame pillar that flank a crypt. Original designs. Each stands on the bottom edge of its picture. Run it from anywhere:

    python tools/wizard_parts/scenery.py                 # all of them
    python tools/wizard_parts/scenery.py graves pillar   # some

It writes art/props/grave_1..4.png, gargoyle.png and crypt_pillar.png. Never edit those PNGs by hand: change this file and run it.
"""
import math
import os
import random
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rig  # noqa: E402
from rig import ramp  # noqa: E402
from props import ART, canvas, curve, limb  # noqa: E402

# lightest to darkest, all dim: they stand against a night sky
STONE = ramp("#62667a", "#434660", "#2a2b46", "#121024")
SLATE = ramp("#565074", "#3a3458", "#241f3e", "#100c20")
IRON = ramp("#6a5a62", "#443844", "#2a202e", "#120c18")
RUST = ramp("#8a5238", "#643428", "#401e20", "#1e0c12")
MOSS = ramp("#4c6a42", "#2e4a34", "#1a3028", "#0a1818")
FIRE = ramp("#e8ffd8", "#8cf0a0", "#2cb078", "#0c5048")
EYE = (150, 255, 170)


def path(name):
    return os.path.join(ART, "props", name + ".png")


def line(cv, a, b, color, r=0.55):
    """A thin mark on what is already drawn: a crack, a carving, a joint."""
    m, _ = cv.capsule(a, b, r)
    cv.px[m & (cv.px[..., 3] > 0), :3] = color


def weather(cv, seed, color, count):
    """Pits and flecks scattered over what is drawn."""
    rng = random.Random(seed)
    ys, xs = np.nonzero(cv.px[..., 3])
    for _ in range(count):
        i = rng.randrange(len(xs))
        cv.px[ys[i], xs[i], :3] = color


def moss(cv, seed, x, y, spread, count):
    """Moss crept over the stone round a point."""
    rng = random.Random(seed)
    for _ in range(count):
        m, _ = cv.ellipse((x + rng.gauss(0, spread), y + rng.gauss(0, spread * 0.4)), rng.uniform(0.8, 2.0), rng.uniform(0.6, 1.3))
        m &= cv.px[..., 3] > 0
        cv.px[m, :3] = MOSS[rng.randint(0, 2)]


def shape(cv, pts, colors, lit=None, bias=0.0):
    """A flat-sided piece. lit = (middle, half width) lights it across from its left, so it reads as cut stone."""
    m, s = cv.poly(pts)
    if lit is not None:
        s = (lit[0] - rig.xx) / lit[1] * 0.8
    cv.paint((m, s), colors, hi=0.3, lo=-0.35, bias=bias)


# ------------------------------------------------------------------- grave markers
def ringed_cross():
    cv = canvas(23, 40)
    shape(cv, [(4, 36), (19, 36), (21, 40), (2, 40)], STONE, (11, 10), -0.2)
    ring, _ = cv.ellipse((11.5, 12), 9.2, 9.2)
    hole, _ = cv.ellipse((11.5, 12), 5.6, 5.6)
    cv.paint((ring & ~hole, (23.5 - rig.xx - rig.yy) / 14.0), STONE, hi=0.3, lo=-0.3, bias=-0.15)
    shape(cv, [(9, 1), (14, 1), (14, 37), (9, 37)], STONE, (11.5, 3))
    shape(cv, [(1, 9), (22, 9), (22, 15), (1, 15)], STONE, (11.5, 12))
    cv.paint(cv.ellipse((11.5, 12), 2.4, 2.4), STONE, hi=0.1, lo=-0.5)
    line(cv, (2, 14), (21, 14), STONE[2])
    for y in (21, 26, 31):
        line(cv, (10, y), (13, y + 2), STONE[2])
        line(cv, (13, y), (10, y + 2), STONE[2])
    moss(cv, 1, 11, 38, 4, 14)
    moss(cv, 2, 5, 9, 2, 5)
    weather(cv, 3, STONE[2], 16)
    cv.save(path("grave_1"))


def obelisk():
    cv = canvas(19, 46)
    shape(cv, [(2, 39), (17, 39), (17, 43), (2, 43)], SLATE, (9, 9))
    shape(cv, [(0, 42), (19, 42), (19, 46), (0, 46)], SLATE, (9, 11), -0.25)
    shape(cv, [(6, 8), (13, 8), (15, 40), (4, 40)], SLATE, (9.5, 6))
    shape(cv, [(9.5, 0), (13, 8), (6, 8)], SLATE, (9.5, 4), 0.2)
    line(cv, (6, 9), (13, 9), SLATE[3])
    cv.paint(cv.ellipse((9.5, 18), 2.6, 2.6), SLATE, hi=0.6, lo=-0.1, bias=-0.3)  # a carved skull
    for x in (8, 11):
        cv.dot(x, 18, SLATE[3])
    cv.dot(9.5, 21, SLATE[3])
    for y in (26, 29, 32):
        line(cv, (7, y), (12, y), SLATE[2])
    line(cv, (13, 22), (10, 30), SLATE[3])
    moss(cv, 4, 6, 41, 3, 12)
    weather(cv, 5, SLATE[2], 18)
    cv.save(path("grave_2"))


def chest_tomb():
    """A long stone box on a step, its lid pushed a little way off."""
    cv = canvas(48, 25)
    shape(cv, [(1, 21), (47, 21), (48, 25), (0, 25)], STONE, None, -0.25)
    shape(cv, [(4, 9), (44, 9), (44, 22), (4, 22)], STONE)
    for x in (4, 16, 30, 41):  # the pilasters of its side
        shape(cv, [(x, 10), (x + 3, 10), (x + 3, 22), (x, 22)], STONE, (x + 1.5, 2))
    cv.paint(cv.poly([(8, 8), (15, 8), (14, 11), (9, 11)]), SLATE, bias=-0.9)  # the dark within
    shape(cv, [(12, 3), (47, 6), (46, 11), (11, 8)], STONE, None, 0.25)  # the lid, askew
    line(cv, (12, 7), (46, 10), STONE[3])
    line(cv, (27, 5), (25, 8), STONE[3])
    cv.paint(cv.capsule((25, 14), (25, 19), 0.8), STONE, bias=-0.6)
    cv.paint(cv.capsule((23, 15), (27, 15), 0.7), STONE, bias=-0.6)
    moss(cv, 6, 38, 6, 4, 12)
    moss(cv, 7, 8, 23, 4, 10)
    weather(cv, 8, STONE[2], 30)
    cv.save(path("grave_3"))


def iron_cross():
    """A wrought-iron marker with curled arms, standing in a heap of earth."""
    cv = canvas(25, 38)
    cv.paint(cv.ellipse((12, 39), 10, 5), ramp("#3a2830", "#281a28", "#1a101e", "#0c0812"))
    cv.paint(cv.capsule((13, 36), (11.5, 3), 1.2), IRON)
    cv.paint(cv.capsule((4, 13), (20, 12), 1.1), IRON)
    for cx, cy, turn in ((4, 10, 1), (20, 9, -1)):  # the curls at the ends of the arms
        pts = [(cx + math.cos(a) * 2.8, cy + math.sin(a) * 2.8) for a in (math.pi / 2 + turn * k * 0.55 for k in range(9))]
        for a, b in zip(pts, pts[1:]):
            cv.paint(cv.capsule(a, b, 0.75), IRON)
    for side in (-1, 1):  # braces
        pts = curve((12 + side * 7, 13), (12 + side, 15), (12, 22), 8)
        for a, b in zip(pts, pts[1:]):
            cv.paint(cv.capsule(a, b, 0.6), IRON)
    cv.paint(cv.poly([(11.5, 0), (14, 4), (11.5, 7), (9, 4)]), IRON)
    cv.paint(cv.ellipse((11.8, 12.4), 2.0, 2.0), RUST)
    weather(cv, 9, RUST[1], 34)
    cv.save(path("grave_4"))


def make_graves():
    ringed_cross()
    obelisk()
    chest_tomb()
    iron_cross()


# ------------------------------------------------------------------- the crypt's flanks
def make_gargoyle():
    """A gargoyle crouched on a plinth, facing right: horns, raised wings, claws over the edge, a tail hanging down."""
    cv = canvas(52, 72)
    shape(cv, [(10, 44), (40, 44), (40, 48), (10, 48)], STONE, (24, 18), 0.15)  # the cap of the plinth
    shape(cv, [(13, 47), (37, 47), (36, 66), (14, 66)], STONE, (25, 14))
    shape(cv, [(9, 65), (41, 65), (43, 72), (7, 72)], STONE, (24, 22), -0.15)
    shape(cv, [(19, 51), (31, 51), (31, 62), (19, 62)], STONE, None, -0.45)  # a sunk panel
    line(cv, (22, 54), (28, 59), STONE[2])
    line(cv, (28, 54), (22, 59), STONE[2])
    # the far wing, then the body, then the near wing
    shape(cv, [(24, 28), (15, 3), (20, 12), (24, 9), (26, 17), (32, 17), (30, 30)], SLATE, None, -0.35)
    cv.paint(limb([(14, 40), (8, 48), (10, 58), (6, 63)], [2.2, 1.5, 1.1, 0.6]), STONE)  # the tail
    shape(cv, [(6, 62), (3, 68), (9, 66)], STONE)
    cv.paint(cv.ellipse((19, 37), 7.5, 7.0), STONE)  # the haunch
    cv.paint(limb([(19, 36), (27, 30), (31, 24)], [8.0, 7.0, 4.5]), STONE)  # the back and neck
    cv.paint(limb([(20, 38), (28, 38), (24, 43)], [4.2, 2.8, 2.2]), STONE)  # the folded hind leg
    cv.paint(limb([(29, 29), (34, 36), (37, 43)], [3.6, 2.4, 2.0]), STONE)  # the foreleg
    for x0 in (22, 36):  # claws over the edge
        for k in (0, 2, 4):
            cv.paint(cv.capsule((x0 + k, 43), (x0 + k + 1, 47), 0.8), STONE)
    shape(cv, [(23, 29), (6, 11), (12, 24), (6, 25), (13, 32), (9, 36), (20, 37)], SLATE, None, 0.1)  # the near wing
    for tip in ((6, 11), (6, 25), (9, 36)):
        line(cv, (22, 31), tip, SLATE[0])
    cv.paint(cv.ellipse((35, 20), 6.2, 5.6), STONE)  # the head
    cv.paint(limb([(37, 21), (43, 23)], [3.4, 2.0]), STONE)  # the snout
    cv.paint(limb([(37, 25), (42, 27)], [1.8, 1.0]), STONE, bias=-0.3)  # the jaw, open
    for x in (39, 41):
        cv.dot(x, 25, STONE[0])
    for pts in ([(33, 16), (31, 9), (35, 6)], [(37, 16), (40, 11), (45, 10)]):  # horns
        cv.paint(limb(pts, [2.0, 1.2, 0.5]), SLATE, bias=0.3)
    shape(cv, [(30, 19), (25, 15), (30, 23)], STONE)  # the ear
    line(cv, (35, 18), (41, 19), STONE[3])  # the brow
    cv.dot(38, 20, EYE)
    cv.glow_disc((38, 20), 2.2, EYE, 110)
    cv.apply_glows()
    moss(cv, 10, 14, 67, 4, 14)
    moss(cv, 11, 36, 46, 3, 8)
    weather(cv, 12, STONE[2], 60)
    cv.save(path("gargoyle"))


def make_pillar():
    """A twisted stone pillar with a creeper wound up it, holding an iron bowl of green grave fire."""
    cv = canvas(40, 150)
    shape(cv, [(10, 136), (30, 136), (31, 142), (9, 142)], SLATE, (20, 12), 0.1)
    shape(cv, [(6, 141), (34, 141), (36, 150), (4, 150)], SLATE, (20, 16), -0.15)
    top, low = 40, 137
    for y in range(top, low):  # the twist: bands of light and dark winding round the shaft
        half = 6.0 + 1.5 * (y - top) / (low - top)
        for x in range(int(20 - half), int(20 + half) + 1):
            across = max(-1.0, min(1.0, (x - 20) / half))
            turn = math.sin(y * 0.30 + math.asin(across) * 2.2)
            level = (0 if across < -0.15 else 1) + (1 if turn < -0.35 else 0) + (1 if across > 0.6 else 0) + (1 if turn < -0.85 else 0)
            cv.px[y, x] = (*SLATE[min(level, 3)], 255)
            cv.edge[y, x] = SLATE[3]
    for y0 in (36, 134):
        shape(cv, [(10, y0), (30, y0), (30, y0 + 5), (10, y0 + 5)], SLATE, (20, 10), 0.2)
    rng = random.Random(13)  # the creeper
    pts = [(20 + 8.0 * math.sin(y / 11.0), y) for y in range(143, 74, -4)]
    for a, b in zip(pts, pts[1:]):
        if math.cos(a[1] / 11.0) > -0.35:  # (hidden where it goes round the back)
            cv.paint(cv.capsule(a, b, 1.0), MOSS, bias=-0.1)
    for x, y in pts[1::2]:
        cv.paint(cv.ellipse((x + rng.uniform(-2.5, 2.5), y + rng.uniform(-1, 2)), 2.2, 1.5, rng.uniform(-1, 1)), MOSS)
    for dx in (-6, 0, 6):  # the bowl, on three iron fingers
        cv.paint(cv.capsule((20 + dx * 0.4, 37), (20 + dx, 30), 0.9), IRON)
    shape(cv, [(8, 24), (32, 24), (28, 32), (12, 32)], IRON, (20, 13))
    shape(cv, [(7, 22), (33, 22), (33, 25), (7, 25)], IRON, (20, 14), 0.3)
    for cx, base, high, half in ((20, 23, 21, 8), (14, 23, 12, 4), (27, 23, 14, 4)):  # the flames
        for k, scale in enumerate((1.0, 0.68, 0.38)):
            flame = [(cx - half * scale, base), (cx - half * scale * 0.7, base - high * scale * 0.45), (cx - 1 - half * scale * 0.2, base - high * scale * 0.6),
                     (cx + 1, base - high * scale), (cx + half * scale * 0.3, base - high * scale * 0.55), (cx + half * scale * 0.85, base - high * scale * 0.5),
                     (cx + half * scale, base)]
            m, _ = cv.poly(flame)
            cv.px[m] = (*FIRE[2 - k], 255)
            cv.edge[m] = FIRE[3]
    for x, y in ((16, 3), (27, 6), (23, 1)):
        cv.dot(x, y, FIRE[1])
    cv.glow_disc((20, 17), 13.0, FIRE[2], 70)
    cv.apply_glows()
    weather(cv, 14, SLATE[2], 40)
    cv.save(path("crypt_pillar"))


JOBS = {"graves": make_graves, "gargoyle": make_gargoyle, "pillar": make_pillar}

if __name__ == "__main__":
    for name in (sys.argv[1:] or list(JOBS)):
        JOBS[name]()
        print("drew", name)
