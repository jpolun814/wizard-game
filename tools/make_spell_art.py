"""Draws the fire bolt, the fire breath's flame and the ice lance (ice_shard), with the burst of each, as strips of square frames (the shape PixelFx.square_frames
reads). Never edit those PNGs by hand: change this file and run it.

    python tools/make_spell_art.py

A flame is a smooth shape (a signed distance, https://iquilezles.org/articles/distfunctions2d/) broken up by scrolling value noise
(https://thebookofshaders.com/11/) and cut into a few flat colors. The noise repeats, so the loops close.
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "fx")
SIDE = 48
yy, xx = np.mgrid[0:SIDE, 0:SIDE].astype(float)

# hottest first
FIRE = [(255, 246, 208), (255, 216, 108), (252, 166, 52), (236, 112, 30), (204, 62, 28), (138, 32, 32)]
ICE_WHITE, ICE_LIGHT, ICE_MID, ICE_DEEP, ICE_EDGE = (240, 252, 255), (150, 228, 246), (64, 166, 224), (36, 92, 176), (24, 46, 108)


def noise(x, y, cell, period_x, seed):
    """Value noise, -1 to 1, that repeats every `period_x` pixels along x (a whole number of cells)."""
    cols = int(period_x / cell)
    table = np.random.RandomState(seed).rand(64, cols) * 2.0 - 1.0
    gx, gy = x / cell, y / cell
    x0, y0 = np.floor(gx).astype(int), np.floor(gy).astype(int)
    fx, fy = gx - x0, gy - y0
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    at = lambda i, j: table[j % 64, i % cols]
    top = at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx
    low = at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx
    return top * (1 - fy) + low * fy


# Fire is drawn at the very size the game shows it, one art pixel to one world pixel, never enlarged: `n` is how many times the 48 px of the
# design the frame is, and the noise stays a few pixels fine whatever n is.
def grid(n):
    side = SIDE * n
    py, px = np.mgrid[0:side, 0:side].astype(float)
    return side, px, py


def grain(x, y, period_x, seed):
    """Two octaves of the noise, -1 to 1: licks about eight pixels across with a finer flicker on them."""
    return noise(x, y, 8, period_x, seed) * 0.68 + noise(x, y, 4, period_x, seed + 1) * 0.32


def burn(heat, cuts=(0.84, 0.66, 0.48, 0.32, 0.18, 0.05)):
    """A frame from a field of heat: each step of heat is one flat color, and what is colder than the last is clear."""
    px = np.zeros((*heat.shape, 4), np.uint8)
    for cut, color in reversed(list(zip(cuts, FIRE))):
        px[heat >= cut] = (*color, 255)
    return px


def strip(name, frames):
    side = frames[0].shape[0] if isinstance(frames[0], np.ndarray) else frames[0].height
    sheet = Image.new("RGBA", (side * len(frames), side))
    for i, frame in enumerate(frames):
        sheet.paste(Image.fromarray(frame) if isinstance(frame, np.ndarray) else frame, (i * side, 0))
    sheet.save(os.path.join(OUT, name + ".png"))
    print(name, len(frames), "frames of", side)


def fire_bolt(n=2, tag=""):
    """Flies to the right: a round hot head whose nose is at x 90 of 96, and a ragged tail behind it. Four frames that go round.
    `n` is the detail (2 today, 4 for the 2x art, drawn fresh at that detail)."""
    side, px, py = grid(n)
    x, y = px / n, py / n  # in design units
    frames = []
    for k in range(4):
        shift = k * 6 * n
        t = np.clip((x - 13) / 26.0, 0, 1)  # 0 at the end of the tail, 1 at the middle of the head
        half = np.where(x <= 39, 1.0 + 5.4 * t ** 0.8, np.sqrt(np.clip(6.4 ** 2 - (x - 39) ** 2, 0, None)))
        wave = grain(px + shift, py, 24 * n, 3)
        lift = np.sin((px + shift) * math.tau / (12.0 * n)) * (1 - t) * 1.8
        d = 1.0 - np.abs(y + 0.5 / n - 24 - lift) / np.maximum(half, 0.01)
        heat = d * (0.55 + 0.45 * t) + wave * (0.55 - 0.4 * t) + np.where(t > 0.75, 0.2, 0.0)
        heat[(x < 13) | (x > 45) | (half <= 0)] = -1
        frames.append(burn(heat))
    strip("fire_bolt" + tag, frames)


def fire_bolt_hit(n=2, tag=""):
    """The bolt bursting where it lands (flying to the right): a flash that throws tongues back the way it came, then breaks into embers.
    `n` is the detail (2 today, 4 for the 2x art)."""
    side, px, py = grid(n)
    x, y = px / n, py / n
    r = np.hypot(x - 28, y - 24)
    a = np.arctan2(y - 24, x - 28)
    frames = []
    for k, (radius, hole, fade) in enumerate([(9, 0, 0.0), (13, 3, 0.05), (16, 8, 0.2), (18, 12, 0.45), (20, 16, 0.75)]):
        back = np.clip(-np.cos(a), 0, 1)  # longer toward where it came from
        spikes = grain((a + math.pi) * 192 / math.tau, r * 0 + k * 9, 192, 5)
        reach = radius * (0.75 + 0.45 * back + 0.5 * spikes)
        heat = 1.05 - (r / np.maximum(reach, 1)) ** 2 - fade + grain(px + k * 9, py, side, 7) * (0.3 + 0.12 * k)
        heat[r < hole * (0.8 + 0.35 * grain(px, py, side, 9))] = -1
        heat[r >= reach] = -1
        frames.append(burn(heat))
    strip("fire_bolt_hit" + tag, frames)


def jet_frame(n, phase, grown, dying):
    """One frame of the breath's flame: from the mouth at x 1 to a head 40n px on. `grown` is how far it has taken light, `dying` how far it
    has gone out."""
    side, px, py = grid(n)
    x, y = px / n, py / n
    shift = phase * 6 * n  # (four of these make the whole period of the noise, so the pouring frames go round)
    period = 24 * n
    length = 12 + 30 * grown
    edge = grain(py + shift, px * 0, period, 29) * 4 * np.clip((x - 20) / 20, 0, 1)
    reach_at = np.maximum((x - 1 / n + edge) / length, 0)  # (past 1 is past the head)
    t = np.minimum(reach_at, 1)
    swell = np.where(t < 0.72, 0.5 + 11.5 * (t / 0.72) ** 1.5, 12.0 * np.clip(1 - ((reach_at - 0.72) / 0.3) ** 2, 0, None))
    half = swell * (0.35 + 0.65 * grown)
    # tongues: long licks drawn out along the flow, pulling the edge upward more than downward, as flame rises
    push = grain((px - shift) * 1.0, py * 1.8 + phase * 5, period, 11)
    lick = grain(px - shift, py * 0.8 + px * 0.25 + phase * 3, period, 13)
    fine = noise(px - shift, py * 1.5, 4, period, 15)
    off = y + 0.5 / n - 24
    d = 1.0 - np.abs(off) / np.maximum(half * np.where(off < 0, 1.0 + 0.6 * np.clip(lick + 0.2, 0, 1) * t, 1.0), 0.01)
    front = np.clip((t - 0.55) / 0.45, 0, 1)  # the head is cooler and torn into tongues
    heat = d * (1.05 - 0.28 * front) + push * (0.34 * t + 0.5 * front) + lick * (0.16 + 0.26 * front) + fine * 0.1 + 0.08 - 0.1 * front
    heat[(px < 1) | (x > 6 + length) | (half <= 0.2)] = -1
    if dying > 0:
        heat = heat - dying * 1.2 + grain(px - shift, py, period, 17) * dying * 0.9
        heat[x < 1 + length * dying * 0.8] = -1  # the mouth stops first
    return burn(heat, (0.98, 0.8, 0.6, 0.42, 0.22, 0.06))


def fire_jet():
    """The breath's flame at each of the sizes scripts/spells/fire_breath.gd chooses between."""
    for n in (3, 4, 5, 6):
        frames = [jet_frame(n, 0, 0.15, 0.0), jet_frame(n, 1, 0.55, 0.0)]          # taking light
        frames += [jet_frame(n, k, 1.0, 0.0) for k in range(4)]                    # pouring: these four go round
        frames += [jet_frame(n, k, 1.0, (k - 3) / 8.0) for k in range(4, 11)]      # going out
        strip("fire_jet_%d" % n, frames)


def fire_jet_hit():
    """Flame lashing a surface: it spreads along it (up and down the frame; the surface faces right)."""
    n = 2
    side, px, py = grid(n)
    x, y = px / n, py / n
    frames = []
    for k, (tall, thick, fade) in enumerate([(12, 4.5, 0.0), (17, 4.5, 0.15), (20, 3.5, 0.4), (22, 3.0, 0.65)]):
        off = (y + 0.5 / n - 24) / tall
        wide = thick * np.sqrt(np.clip(1 - off ** 2, 0, None))
        centre = 25 + grain(py + k * 8, px * 0, side, 19) * (1 + k)
        heat = 1.15 - np.abs(x - centre) / np.maximum(wide, 0.01) - fade + grain(px + k * 5, py, side, 23) * (0.25 + 0.18 * k)
        heat[wide <= 0.3] = -1
        frames.append(burn(heat))
    strip("fire_jet_hit", frames)


def spike(d, base, tip, wide, color):
    """A sharp sliver of ice from a base of some width to a point."""
    dx, dy = tip[0] - base[0], tip[1] - base[1]
    n = math.hypot(dx, dy) or 1.0
    side = (-dy / n * wide, dx / n * wide)
    d.polygon([(base[0] + side[0], base[1] + side[1]), tip, (base[0] - side[0], base[1] - side[1])], fill=color)


def ice_shard(s=1, tag=""):
    """A long twisted lance of ice flying right, its point at x 37, with barbs raked back and a ribbon of cold curling off its tail. The twist
    turns as it flies. Ten frames that go round. Drawn in the design's 48 px at `s` times the detail (2 for the 2x art)."""
    side = SIDE * s
    yy_, xx_ = np.mgrid[0:side, 0:side].astype(float)
    xx, yy = xx_ / s, yy_ / s  # design units (today's 1x art is drawn on these exact corners)
    frames = []
    for k in range(10):
        px = np.zeros((side, side, 4), np.uint8)
        turn = k / 10.0
        # the cold behind it: a thin ribbon that waves and breaks up
        for x in range(1, 10):
            y = int(round(23.5 + math.sin((x / 9.0 + turn) * math.tau) * (1.0 + (9 - x) * 0.25)))
            if (x + k) % 5 != 0:
                color_a = int(70 + x * 18)
                px[y * s:(y + 1) * s, x * s:(x + 1) * s] = (*ICE_LIGHT, color_a)
                if x > 6:
                    px[(y + 1) * s:(y + 2) * s, x * s:(x + 1) * s] = (*ICE_MID, int(40 + x * 15))
        t = np.clip((xx - 7) / 30.0, 0, 1)
        half = np.where(t < 0.3, 0.6 + t / 0.3 * 2.4, 3.0 * (1 - (t - 0.3) / 0.7))
        off = yy + 0.5 / s - 24  # (the lance's middle row is the row 24 and a half down)
        body = (xx >= 7) & (xx <= 37) & (np.abs(off) <= np.maximum(half, 0.5))
        stripe = ((xx + off * 1.7) / 7.0 - turn * 2.0) % 1.0  # the twist: slanting faces that travel round it
        for low, high, color in ((0.0, 0.18, ICE_WHITE), (0.18, 0.5, ICE_LIGHT), (0.5, 0.78, ICE_MID), (0.78, 1.0, ICE_DEEP)):
            px[body & (stripe >= low) & (stripe < high)] = (*color, 255)
        im = Image.fromarray(px)
        d = ImageDraw.Draw(im)
        spike(d, (21 * s, 22 * s), (17 * s, 19 * s), 0.8 * s, ICE_LIGHT)  # the barbs
        spike(d, (17 * s, 26 * s), (13 * s, 29 * s), 0.8 * s, ICE_MID)
        d.line([(34 * s, 23 * s), (37 * s, 23 * s)], fill=ICE_WHITE, width=s)
        solid = np.array(im)
        full = solid[..., 3] == 255
        near = np.zeros_like(full)
        near[1:, :] |= full[:-1, :]
        near[:-1, :] |= full[1:, :]
        near[:, 1:] |= full[:, :-1]
        near[:, :-1] |= full[:, 1:]
        solid[near & ~full & (xx >= 7)] = (*ICE_EDGE, 255)
        frames.append(Image.fromarray(solid))
    strip("ice_shard" + tag, frames)


def ice_shard_hit(s=1, tag=""):
    """The lance breaking: frost crystals grow out from where it struck, snap off at the root, and come apart into falling snow.
    Drawn in the design's 48 px at `s` times the detail (2 for the 2x art)."""
    rand = random.Random(7)
    arms = [(i * math.tau / 6 + 0.2 + rand.uniform(-0.15, 0.15), rand.uniform(12, 18)) for i in range(6)]
    motes = [(rand.uniform(-math.pi, math.pi), rand.uniform(4, 19), rand.uniform(0.6, 1.4)) for _ in range(26)]
    centre = (26, 24)
    side = SIDE * s

    def along(a, r):
        return (centre[0] + math.cos(a) * r, centre[1] + math.sin(a) * r)

    frames = []
    for k, (grown, cut) in enumerate([(0.45, 0.0), (0.85, 0.0), (1.0, 0.0), (1.0, 0.35), (1.0, 0.7), (None, None), (None, None)]):
        im = Image.new("RGBA", (side, side))
        d = ImageDraw.Draw(im)
        if grown is not None:
            for a, far in arms:
                r = far * grown
                drop = (0, cut * cut * 8)
                root, tip = along(a, r * cut * 0.9 + 1), along(a, r)
                root, tip = (root[0], root[1] + drop[1]), (tip[0], tip[1] + drop[1])
                root, tip = (root[0] * s, root[1] * s), (tip[0] * s, tip[1] * s)
                d.line([root, tip], fill=ICE_LIGHT, width=2 * s)
                d.line([root, tip], fill=ICE_WHITE, width=s)
                for part in (0.45, 0.7):  # side shoots
                    if part > cut:
                        at = along(a, r * part)
                        for lean in (-0.9, 0.9):
                            end = (at[0] + math.cos(a + lean) * r * 0.28, at[1] + drop[1] + math.sin(a + lean) * r * 0.28)
                            d.line([(at[0] * s, (at[1] + drop[1]) * s), (end[0] * s, end[1] * s)], fill=ICE_MID, width=s)
            if cut == 0.0:
                d.ellipse([22 * s, 20 * s, 30 * s, 28 * s], fill=ICE_WHITE, outline=ICE_LIGHT, width=s)
        if k >= 2:
            t = (k - 1) / 6.0
            for a, far, weight in motes:
                x, y = along(a, far * (0.4 + 0.6 * t))
                y += 11 * t * t * weight
                color = ICE_WHITE if weight > 1.0 else ICE_LIGHT
                alpha = int(255 - 190 * t)
                x, y = x * s, y * s
                if 0 <= x < side - 1 and 0 <= y < side - 1:
                    d.point((x, y), fill=(*color, alpha))
                    if weight > 1.15 and k < 6:
                        d.point([(x + s, y), (x, y + s), (x - s, y), (x, y - s)], fill=(*ICE_MID, alpha))
        frames.append(im)
    strip("ice_shard_hit" + tag, frames)


if __name__ == "__main__":
    fire_bolt()
    fire_bolt_hit()
    fire_jet()
    fire_jet_hit()
    ice_shard()
    ice_shard_hit()
    # the 2x art the spells show scaled down by half (see 32b step 5, the size rule): drawn again at twice the detail
    fire_bolt(4, "_x2")
    fire_bolt_hit(4, "_x2")
    ice_shard(2, "_x2")
    ice_shard_hit(2, "_x2")
