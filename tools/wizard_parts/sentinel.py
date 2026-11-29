"""Draws the sentinel, our own: a hanging shard of carved black stone with one ember-red eye set in it behind heavy stone lids, and loose chips of the
same stone circling under it. The eye glances to either side as it watches; to shoot, the lids part wide and the cracks in the stone light up.
creature.py makes the game's files of it. Frames are 96 x 96, one art pixel to one world pixel.
usage: python sentinel.py"""
import math
import random

import numpy as np

import creature
import rig
from rig import Canvas, GY, CX, ramp

SIZE = (96, 96)
ANIMATIONS = {"watch": (8, True), "shoot": (12, False)}  # frames a second, loops

STONE = ramp("#9490aa", "#68647e", "#4a465e", "#302d42", "#14111c")  # lightest to darkest
LID = ramp("#bab4c8", "#8e88a2", "#605c76", "#3a364c")
HOLLOW = (22, 8, 18)
EMBER = [(255, 238, 180), (255, 166, 66), (226, 82, 38), (164, 34, 34), (92, 14, 30)]  # hottest first
GLOW = (255, 80, 44)

# cracks run across the stone, as offsets from the eye
CRACKS = [[(-6, -29), (-4, -24), (-7, -20), (-5, -15)], [(-4, -24), (0, -21)], [(10, 18), (13, 21), (11, 25), (14, 27)],
          [(-23, 5), (-18, 8), (-17, 13), (-12, 15)], [(23, -10), (18, -12), (17, -17)]]


def blank():
    return np.zeros(rig.xx.shape, bool)


def fill(cv, pts, color, edge=STONE[4]):
    m, _ = cv.poly(pts)
    cv.px[m] = (*color, 255)
    cv.edge[m] = edge


def stroke(cv, pts, color, r=0.6, only=None):
    for a, b in zip(pts, pts[1:]):
        m, _ = cv.capsule(a, b, r)
        m = m & (cv.px[..., 3] > 0)
        if only is not None:
            m &= only
        cv.px[m, :3] = color


def lens(cx, cy, half_w, half_h):
    u = (rig.xx - cx) / half_w
    return (np.abs(u) <= 1.0) & (np.abs(rig.yy - cy) <= half_h * np.clip(1 - u * u, 0, None) + 0.3)


def pits(cv, seed, count, region):
    """Flecks of light and shade over the stone, so it has a grain."""
    rng = random.Random(seed)
    ys, xs = np.nonzero(region)
    for _ in range(count):
        i = rng.randrange(len(xs))
        x, y = xs[i], ys[i]
        cv.px[y, x, :3] = STONE[3]
        if y + 1 < cv.px.shape[0] and region[y + 1, x]:
            cv.px[y + 1, x, :3] = STONE[0]


def render(p):
    cv = Canvas()
    t, look = p.get("t", 0.0), p.get("look", 0.0)
    lids, charge = p.get("lids", 0.55), p.get("charge", 0.0)  # lids: how far open, 0 to 1
    cx, cy = CX, GY - 54 + p.get("bob", 0.0) * 3

    def at(x, y):
        return (cx + x, cy + y)

    # the shard: faces meeting along a ridge, lit from above and the left, with chipped edges
    top, left, right, foot = at(0, -35), at(-33, -3), at(33, -3), at(0, 28)
    ridge = at(0, 0)
    for pts, color in (([top, at(-12, -24), at(-11, -21), left, ridge], STONE[0]), ([top, ridge, right, at(20, -17), at(21, -21)], STONE[1]),
                       ([left, at(-20, 9), at(-17, 8), foot, ridge], STONE[2]), ([ridge, foot, at(14, 15), right], STONE[3])):
        fill(cv, pts, color)
    stone = cv.px[..., 3] > 0
    for a, b in ((top, ridge), (ridge, left), (ridge, right), (ridge, foot)):  # the ridges catch the light
        stroke(cv, [a, b], STONE[1], 0.6)
    stroke(cv, [top, left], LID[0], 0.8)
    pits(cv, 3, 90, stone)
    for x, y in ((0, -27), (0, 20), (-26, -2), (26, -2)):  # a mark carved by each point
        for pts in ([at(x - 2, y), at(x, y - 3), at(x + 2, y), at(x, y + 3), at(x - 2, y)],):
            stroke(cv, pts, STONE[4], 0.55)
    for crack in CRACKS:
        pts = [at(x, y) for x, y in crack]
        if charge > 0.6:
            stroke(cv, pts, EMBER[2], 1.2)
            stroke(cv, pts, EMBER[0], 0.6)
        else:
            stroke(cv, pts, EMBER[3] if charge > 0.0 else STONE[4], 0.6)
    # the eye in its hollow, behind heavy lids
    half_w, half_h = 24.0, 3.0 + 10.5 * lids
    brow = lens(cx, cy, half_w + 4, half_h + 6.5)
    cv.px[brow & (rig.yy <= cy), :3] = LID[1]
    cv.px[brow & (rig.yy > cy), :3] = LID[2]
    cv.px[brow, 3] = 255
    cv.edge[brow] = STONE[4]
    cv.px[lens(cx, cy - 2, half_w + 3, half_h + 5) & brow & (rig.yy < cy), :3] = LID[0]
    cv.px[lens(cx, cy, half_w + 1.5, half_h + 3) & (rig.yy < cy), :3] = LID[2]  # the fold of the upper lid
    cv.px[lens(cx, cy + 1, half_w + 2, half_h + 3) & (rig.yy > cy), :3] = LID[1]
    cv.px[lens(cx, cy, half_w + 0.8, half_h + 1.2), :3] = LID[3]
    almond = lens(cx, cy, half_w, half_h)
    cv.px[almond, :3] = HOLLOW
    ix = cx + look * 10.5
    dx, dy = rig.xx - ix, rig.yy - cy
    d = np.hypot(dx, dy)
    for r, color in ((11.5, EMBER[4]), (10.0, EMBER[3]), (7.5, EMBER[2]), (4.5, EMBER[1])):
        cv.px[almond & (d <= r), :3] = color
    spokes = np.floor(np.arctan2(dy, dx) * 11 / math.pi) % 2 == 0  # the grain of the iris
    cv.px[almond & spokes & (d > 5.5) & (d <= 9.0), :3] = EMBER[3]
    if charge > 0.6:  # the whole eye burns, and light stands out of it in four rays
        for r, color in ((9.0, EMBER[2]), (6.5, EMBER[1]), (4.0, EMBER[0])):
            cv.px[almond & (d <= r), :3] = color
        for long, across, ax, ay in ((23, 1.6, dx, dy), (13, 1.4, dy, dx)):
            ray = (np.abs(ax) <= long) & (np.abs(ay) <= across * np.clip(1 - np.abs(ax) / long, 0, None) + 0.3)
            cv.px[ray, :3] = EMBER[0]
            cv.px[ray, 3] = 255
    else:
        cv.px[almond & ((dx / 1.8) ** 2 + (dy / 8.5) ** 2 <= 1.0), :3] = HOLLOW  # the slit
        cv.px[almond & (np.hypot(dx + 4, dy + 4) <= 1.7), :3] = EMBER[0]  # a gleam
        cv.px[almond & (np.hypot(dx - 4, dy - 3) <= 0.8), :3] = EMBER[0]
    # chips of it circling underneath
    for k in range(3):
        a = t + k * math.tau / 3
        near = math.sin(a) >= 0
        x, y = math.cos(a) * 23.0, 38 + math.sin(a) * 4.0
        s = 1.0 if near else 0.7  # nearer ones are larger
        up, down, west, east = at(x - s, y - 7 * s), at(x + s, y + 6 * s), at(x - 5.5 * s, y), at(x + 5 * s, y - s)
        middle = at(x, y)
        for pts, color in (([up, west, middle], STONE[0 if near else 1]), ([up, middle, east], STONE[1 if near else 2]),
                           ([west, down, middle], STONE[2]), ([middle, down, east], STONE[3])):
            fill(cv, pts, color)
    cv.finish_outline()
    cv.glow_disc((ix, cy), 24.0 if charge > 0.6 else 12.0, GLOW, 110 if charge > 0.6 else 50)
    cv.apply_glows()
    return creature.frame_of(cv, SIZE)


def poses():
    watch = []
    for k, look in enumerate((0.0, 0.0, 0.55, 1.0, 0.55, 0.0, -0.55, -1.0, -0.55, 0.0)):
        t = 2 * math.pi * k / 10
        watch.append(dict(t=t, look=look, bob=round(3 * math.sin(t)) / 3))
    shoot = [dict(lids=0.8, charge=0.3), dict(t=1.0, lids=1.0, charge=1.0, bob=-1), dict(t=2.0, lids=1.0, charge=0.8, bob=1), dict(t=3.0, lids=0.35, charge=0.2)]
    return {"watch": watch, "shoot": shoot}


if __name__ == "__main__":
    creature.build("sentinel", "mobs/sentinel", SIZE, ANIMATIONS, poses(), render)
