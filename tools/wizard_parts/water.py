"""The water of the Water Jet and the Geyser (scripts/fx/water_pixels.gd), in the colors of the ponds (Pond.WATER_*): short tiles of a stream, cut across it, in widths
from 4 to 48 pixels in steps of 4, four frames each, the mound the Geyser wells up from, and the Octopus's tentacle and pool.
Run it from anywhere:

    python tools/wizard_parts/water.py

It writes art/fx/water_stream.png, water_mound.png, water_tentacle.png and water_pool.png. Never edit the PNGs by hand: change this file and run it.

water_stream.png: tiles 8 along by 48 across, frame k at x = k*8. Rows 0-11 are the widths, lit on one side (the jet: light above, dark below); rows 12-23 are lit on both
sides (the Geyser's column).
"""
import math
import os
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
TOP = (38, 87, 128)
BOTTOM = (13, 26, 61)
RIM = (153, 199, 224)
LIGHT = (58, 110, 150)
LEN, MAXW, FRAMES = 8, 48, 4


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def stream_tile(width, frame, both):
    tile = Image.new("RGBA", (LEN, MAXW), (0, 0, 0, 0))
    top = (MAXW - width) // 2
    for y in range(width):
        t = y / max(width - 1, 1)
        edge = min(y, width - 1 - y) if both else y
        if edge == 0:
            color, alpha = RIM, 255
        elif both:
            color, alpha = mix(LIGHT, TOP, min(edge / (width / 2), 1.0) * 0.9), 255
            if edge == 1:
                color = mix(RIM, LIGHT, 0.5)
        else:
            color = mix(LIGHT, BOTTOM, t)
            alpha = 255
            if y == width - 1:
                color, alpha = mix(RIM, BOTTOM, 0.6), 255
        for x in range(LEN):
            c = color
            tile.putpixel((x, top + y), c + (alpha,))
    return tile


def make_stream():
    widths = list(range(4, MAXW + 1, 4))
    sheet = Image.new("RGBA", (LEN * FRAMES, MAXW * len(widths) * 2), (0, 0, 0, 0))
    for group, both in enumerate((False, True)):
        for row, width in enumerate(widths):
            for frame in range(FRAMES):
                sheet.paste(stream_tile(width, frame, both), (frame * LEN, (group * len(widths) + row) * MAXW))
    sheet.save(os.path.join(ROOT, "art", "fx", "water_stream.png"))


def make_mound():
    """Water welling up on the ground: three sizes of a low mound, 24, 48 and 72 wide, side by side."""
    sizes = [(24, 5), (48, 9), (72, 12)]
    sheet = Image.new("RGBA", (sum(s[0] for s in sizes), 14), (0, 0, 0, 0))
    x0 = 0
    for w, h in sizes:
        for x in range(w):
            u = (x - (w - 1) / 2) / (w / 2)
            height = h * (1 - u * u) ** 0.7
            for k in range(int(round(height))):
                y = 13 - k
                c = RIM if k == int(round(height)) - 1 else mix(LIGHT, BOTTOM, k / max(h, 1) * -1 + 0.4)
                sheet.putpixel((x0 + x, y), c + (255,))
        x0 += w
    sheet.save(os.path.join(ROOT, "art", "fx", "water_mound.png"))


def make_tentacle():
    """One whole tentacle lying along x, root at the left, for the Octopus to bend along a curve (a Line2D): thick at the root, a smooth taper to a rounded tip, a pale
    rim on the back, a dark underside with a row of suckers, and glints along it."""
    long, high = 96, 18
    sheet = Image.new("RGBA", (long, high), (0, 0, 0, 0))
    mid = (high - 1) / 2
    for x in range(long):
        u = x / (long - 1)
        half = 1.5 + 7.2 * (1 - u) ** 0.85
        if x > long - 3:
            half = 1.0
        top, low = int(round(mid - half)), int(round(mid + half))
        for y in range(top, low + 1):
            t = (y - top) / max(low - top, 1)
            if y == top:
                c = RIM
            elif y == top + 1 and half > 2:
                c = mix(RIM, LIGHT, 0.55)
            elif y == low:
                c = mix(RIM, BOTTOM, 0.55)
            else:
                c = mix(LIGHT, BOTTOM, max(t - 0.15, 0.0))
            sheet.putpixel((x, y), c + (255,))
    x = 6.0
    while x < long - 8:
        half = 1.5 + 7.2 * (1 - x / (long - 1)) ** 0.85
        r = max(half * 0.34, 0.8)
        cy = mid + half - r - 0.6
        for dx in range(-3, 4):
            for dy in range(-3, 4):
                px, py = int(round(x + dx)), int(round(cy + dy))
                far = (dx * dx + dy * dy) ** 0.5
                if far <= r + 0.3 and 0 <= px < long and 0 <= py < high and sheet.getpixel((px, py))[3]:
                    sheet.putpixel((px, py), (BOTTOM if far < r * 0.45 else RIM) + (255,))
        x += r * 2 + 3.0
    for start, run in ((8, 9), (26, 6), (44, 8), (63, 4)):
        for x in range(start, start + run):
            half = 1.5 + 7.2 * (1 - x / (long - 1)) ** 0.85
            sheet.putpixel((x, int(round(mid - half * 0.45))), RIM + (255,))
    sheet.save(os.path.join(ROOT, "art", "fx", "water_tentacle.png"))


def make_pool():
    """The water the Octopus stands in: a low pool on the ground, 152 wide, its ends ragged, ripples running along its top. Four frames side by side."""
    w, h = 152, 12
    sheet = Image.new("RGBA", (w * FRAMES, h), (0, 0, 0, 0))
    for f in range(FRAMES):
        phase = f / FRAMES * math.tau
        for x in range(w):
            u = (x - (w - 1) / 2) / (w / 2)
            tall = 7.0 * max(1 - u * u, 0.0) ** 0.35 + 1.3 * math.sin(x * 0.19 - phase) + 0.7 * math.sin(x * 0.47 + phase)
            tall = int(round(min(tall, h) * min((1 - abs(u)) * 7, 1.0)))
            for k in range(tall):
                y = h - 1 - k
                if k == tall - 1:
                    c = RIM
                elif k == tall - 2:
                    c = mix(RIM, LIGHT, 0.6)
                else:
                    c = mix(BOTTOM, TOP, k / max(tall - 2, 1))
                sheet.putpixel((f * w + x, y), c + (255,))
            if tall > 4 and (x + f * 9) % 31 < 4:
                sheet.putpixel((f * w + x, h - tall + 3), RIM + (255,))
    sheet.save(os.path.join(ROOT, "art", "fx", "water_pool.png"))


make_stream()
make_mound()
make_tentacle()
make_pool()
