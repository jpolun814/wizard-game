"""The pictures of the Lodestone, Fireworks, Bat Swarm, Octopus and Voodoo Doll, drawn here as text
at the size they are shown (1 art pixel = 1 world pixel). Original pictures, not redraws of anyone's.
Run from anywhere:

    python tools/make_new_spell_art.py

It writes PNGs into art/fx/. Never edit them by hand: change this file and run it.
"""
import math
import os
import random

import numpy as np
from PIL import Image

from make_effect_art import FIRE, TAU, cut, grid, noise, strip as fx_strip

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "art", "fx")


def rgb(text):
    return tuple(int(text[i:i + 2], 16) for i in (1, 3, 5)) + (255,)


def picture(rows, colors):
    wide = len(rows[0])
    assert all(len(row) == wide for row in rows), rows
    image = Image.new("RGBA", (wide, len(rows)), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        for x, letter in enumerate(row):
            if letter != ".":
                image.putpixel((x, y), rgb(colors[letter]))
    return image


def strip(frames, colors):
    images = [picture(rows, colors) for rows in frames]
    wide, high = images[0].size
    sheet = Image.new("RGBA", (wide * len(images), high), (0, 0, 0, 0))
    for k, image in enumerate(images):
        sheet.paste(image, (k * wide, 0))
    return sheet


# A dark magnetic stone with a band of rust at one end and a glint of steel at the other.
LODESTONE = [
    "....oooooo....",
    "..oobbbbbcoo..",
    ".obbbbaabbcco.",
    ".obbaaabbbbco.",
    "orrbbabbbbbsco",
    "orrrbbbbbbsswo",
    "orrbbbccbbbsco",
    "odrbbcccbbbcco",
    ".odbbbbbbbcco.",
    ".oddbbbbccco..",
    "..oodddccoo...",
    "....ooooo.....",
]
LODESTONE_COLORS = {"o": "#0d0b12", "a": "#8a8f9c", "b": "#565a68", "c": "#353845",
                    "d": "#24252f", "r": "#a2392f", "s": "#aeb6c4", "w": "#f2f6ff"}

# ---------------------------------------------------------------- fireworks
# Drawn as the game's other fire is (make_effect_art.py): a field of heat cut into its flat fire colors,
# white at the heart and dark red round the edge.

HOT = [(255, 255, 255)] + FIRE
HOT_STEPS = (1.25, 1.0, 0.78, 0.56, 0.38, 0.22, 0.09)


def rocket():
    """A dark rocket with a gold band and point, flying to the right, wrapped in its own fire."""
    w, h = 48, 20
    x, y = grid(w, h)
    frames = []
    for k in range(4):
        t = np.clip((x - 1) / 34.0, 0, 1)
        torn = noise(x + k * 6, y, 5, 4, 17, repeat_x=4)
        heat = (1.0 - np.abs(y - 10) / (1.0 + 8.5 * t ** 0.8)) * (0.35 + 1.1 * t) + torn * (0.6 - 0.35 * t)
        heat[(x > 38) | (x < 1)] = -1
        px = cut(heat, HOT, HOT_STEPS)
        body = (x >= 28) & (x <= 42) & (np.abs(y - 10) <= 3.6)
        nose = (x > 42) & (np.abs(y - 10) <= (48 - x) * 0.62)
        px[body | nose] = (58, 20, 34, 255)
        px[body & (y < 9)] = (108, 36, 46, 255)
        px[(body | nose) & (np.abs(y - 10) > 2.6) & (y > 10)] = (30, 10, 22, 255)
        px[nose] = (*FIRE[2], 255)
        px[nose & (y < 10)] = (*FIRE[1], 255)
        px[body & (x >= 33) & (x <= 35)] = (*FIRE[1], 255)
        fins = (x >= 27) & (x <= 32) & (np.abs(y - 10) > 3.0) & (np.abs(y - 10) <= 3.0 + (32 - x) * 0.8)
        px[fins] = (150, 40, 44, 255)
        frames.append(px)
    fx_strip("rocket", frames)


def burst():
    """The burst: a white flash, a blazing five-pointed star (the shape that was drawn) and long rays of fire flung out of it, which droop and break up."""
    side, count = 220, 14
    mid = side / 2.0
    x, y = grid(side, side)
    rng = random.Random(41)
    rays = [(k / 22 * TAU + rng.uniform(-0.1, 0.1), rng.uniform(62, 98), rng.uniform(2.2, 3.8)) for k in range(22)]
    minor = [(rng.uniform(0, TAU), rng.uniform(30, 70), rng.uniform(1.4, 2.2)) for _ in range(16)]
    frames = []
    for k in range(count):
        p = k / (count - 1.0)
        out = 1 - (1 - min(max(p - 0.2, 0.0) * 1.5, 1.0)) ** 2.4  # the rays break out of the star, after it
        heat = np.full(x.shape, -1.0)
        r = np.hypot(x - mid, y - mid)
        if k < 4:
            heat = np.maximum(heat, (1.75 - k * 0.38) - r / (30.0 + k * 4))
        if 1 <= k <= 8:
            big = 46 + 50 * (1 - (1 - (k - 1) / 7.0) ** 2)
            a = np.arctan2(y - mid, x - mid) + math.pi / 2
            wedge = np.abs((a % (TAU / 5)) - TAU / 10) / (TAU / 10)  # 1 toward a point, 0 between two
            edge = big * (0.36 + 0.64 * wedge ** 2.2)
            fill = 1.15 - (k - 1) * 0.2
            star = fill - 0.55 * r / np.maximum(edge, 1)
            star[r > edge] = -1
            line = (1.55 - (k - 1) * 0.11) - np.abs(r - edge) / 6.0
            line[np.abs(r - edge) > 6.0] = -1
            if k >= 6:
                star[:] = -1
                line -= np.clip(noise(x, y, 6, 6, 8), 0, 1) * (k - 5) * 0.4
            heat = np.maximum(heat, np.maximum(star, line))
        for n, (angle, reach, thick) in enumerate(rays + minor):
            head = reach * out
            tail = reach * max(out * 1.25 - 0.55 - 0.1 * (n % 3), 0.0) if p > 0.25 else 0.0
            tail = min(tail + reach * max(p - 0.6, 0.0) * 0.6, head - 1)
            hx, hy = mid + math.cos(angle) * head, mid + math.sin(angle) * head + 30 * p ** 2.2
            tx, ty = mid + math.cos(angle) * tail, mid + math.sin(angle) * tail + 30 * max(p - 0.25, 0) ** 2
            vx, vy = hx - tx, hy - ty
            u = np.clip(((x - tx) * vx + (y - ty) * vy) / max(vx * vx + vy * vy, 1e-6), 0, 1)
            d = np.hypot(x - tx - vx * u, y - ty - vy * u)
            wide = thick * (0.3 + 0.9 * u) * (1.0 - 0.55 * p)
            ray = (1.3 - 1.0 * p) * (0.35 + 0.75 * u) * (1.25 - d / np.maximum(wide * 1.5, 0.5))
            ray[d > wide * 2] = -1
            heat = np.maximum(heat, ray)
            if 3 <= k <= 12 and n < len(rays):
                knot = (1.45 - 0.75 * p) - np.hypot(x - hx, y - hy) / (thick * 1.6)
                heat = np.maximum(heat, knot)
        heat = heat + noise(x, y, 5, 5, 3) * 0.28 * p
        heat[(x < 2) | (x > side - 2) | (y < 2) | (y > side - 2)] = -1
        frames.append(cut(heat, HOT, HOT_STEPS))
    fx_strip("firework_burst", frames)


def sparks():
    """A spark of the shower, a fleck of fire with its tail, flying to the right: four frames, white hot cooling to dark red."""
    w, h = 18, 9
    x, y = grid(w, h)
    frames = []
    for k in range(4):
        t = np.clip(x / 13.0, 0, 1)
        heat = (1.0 - np.abs(y - 4.5) / (0.4 + 2.6 * t ** 1.5)) * (0.35 + 0.8 * t)
        heat[x > 13] = -1
        heat = np.maximum(heat, 1.5 - np.hypot(x - 13, y - 4.5) / 3.6)
        heat[heat >= 0] -= k * 0.24
        frames.append(cut(heat, HOT, HOT_STEPS))
    fx_strip("firework_spark", frames)


# A bat, wings up, level, down, level.
BAT = [
    [
        "o..............o",
        "oo............oo",
        "opo..o....o..opo",
        "oppo.oo..oo.oppo",
        ".oppooppppooppo.",
        "..opppppppppoo..",
        "...oopperpreoo..",
        "......opppo.....",
        ".......ooo......",
        "................",
    ],
    [
        "................",
        "................",
        ".....o....o.....",
        "ooo..oo..oo..ooo",
        "opppooppppoopppo",
        ".opppppppppppo..",
        "..oo.opperpe.oo.",
        "......opppo.....",
        ".......ooo......",
        "................",
    ],
    [
        "................",
        "................",
        ".....o....o.....",
        ".....oo..oo.....",
        "...oooppppooo...",
        "..opppppppppppo.",
        ".oppooperpepooppo"[:16],
        "oppo..opppo..opp",
        "opo....ooo....op",
        "oo.............o",
    ],
]
BAT.append(BAT[1])
BAT_COLORS = {"o": "#0c0712", "p": "#3b2750", "e": "#ff4048", "r": "#3b2750"}


# A rag doll of sacking with button eyes, pins in it and a dark stitched mouth.
DOLL = [
    "....oooo....",
    "...obbbbo...",
    "..obxbbxbo..",
    "..obbbbbbo..",
    "..obbmmbbo..",
    "...obbbbo...",
    ".oooorrooo..",
    "obbbbrrbbbo.",
    "obbobbbbobbo",
    ".oo.obbbo.o.",
    "....obcbo..p",
    "....obcbo.p.",
    "...obbobbo..",
    "...obo.obo..",
    "...oo...oo..",
]
DOLL_COLORS = {"o": "#170d0a", "b": "#b58e62", "c": "#7a5a38", "x": "#1a0f14",
               "m": "#4a1f22", "r": "#a01c2c", "p": "#d8dde8"}


def main():
    pictures = {
        "lodestone": picture(LODESTONE, LODESTONE_COLORS),
        "bat": strip(BAT, BAT_COLORS),
        "voodoo_doll": picture(DOLL, DOLL_COLORS),
    }
    for name, image in pictures.items():
        image.save(os.path.join(OUT, name + ".png"))
        print(name, image.size)
    rocket()
    burst()
    sparks()


if __name__ == "__main__":
    main()
