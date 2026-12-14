"""Draws the Flaming Sphere: a round ball of blazing fire with swirls of heat in it, so that its roll can be seen. Our own work, drawn pixel by pixel.
The flames that lick up from it are the game's own pixel flames (see FlamingSphere), so the ball is not a hard shape.

    python tools/make_sun_art.py

Writes art/fx/sun.png (32x32, the Flaming Sphere) and art/fx/sun_big.png (160x160, Supernova), each one art pixel to a world pixel.
"""
import math
import os
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), "..", "art", "fx", "sun.png")
SIZE = 32
MID = (SIZE - 1) / 2.0
RAMP = [(120, 24, 10), (190, 50, 12), (240, 100, 20), (255, 150, 36), (255, 200, 80), (255, 238, 170)]  # cool to hot


def heat(x, y, scale=1):
    # (design units: 32 px of the 1x sun; a 2x sun is the same design drawn at twice the detail)
    dx, dy = (x + 0.5) / scale - 16.0, (y + 0.5) / scale - 16.0
    r = math.hypot(dx, dy)
    angle = math.atan2(dy, dx)
    edge = 13.6 + 1.1 * math.sin(3.0 * angle + 0.6) + 0.7 * math.sin(7.0 * angle)  # a rim that is not quite round, as fire is not
    if r > edge + 1.6:
        return None, r, edge
    # hottest at the heart, with arms of cooler fire curling round it
    base = 1.0 - r / edge
    arms = 0.5 + 0.5 * math.sin(2.0 * angle + r * 0.55)  # two curling arms: they turn with the ball
    return base * 0.85 + (arms - 0.5) * 0.45, r, edge


def main(scale=1, name="sun.png"):
    """scale 1 is the Flaming Sphere as today (32 px); scale 2 is its 2x art (64 px), drawn again at twice the detail."""
    size = SIZE * scale
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    for y in range(size):
        for x in range(size):
            h, r, edge = heat(x, y, scale)
            if h is None:
                continue
            if r > edge:
                if (x + y) % 2 == 0 and r < edge + 1.0 / scale:
                    img.putpixel((x, y), RAMP[0] + (255,))  # the rim breaks up into a dither
                continue
            level = max(0.0, min(0.999, h)) * len(RAMP)
            idx = int(level)
            if (x + y) % 2 == 0 and level - idx > 0.65 and idx + 1 < len(RAMP):
                idx += 1  # a dither where two bands meet
            img.putpixel((x, y), RAMP[idx] + (255,))
    path = os.path.join(os.path.dirname(OUT), name)
    img.save(path)
    print("wrote", path)


def great():
    """art/fx/sun_big.png, 160 x 160: the same star at the size Supernova hangs it, with finer arms of fire, granules in its face and tongues about its rim."""
    size, k = 160, 5.0
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    for y in range(size):
        for x in range(size):
            dx, dy = (x - (size - 1) / 2.0) / k, (y - (size - 1) / 2.0) / k  # in the little sun's pixels
            r = math.hypot(dx, dy)
            angle = math.atan2(dy, dx)
            edge = 13.6 + 1.1 * math.sin(3.0 * angle + 0.6) + 0.7 * math.sin(7.0 * angle) + 0.45 * math.sin(17.0 * angle + 1.3) + 0.25 * math.sin(31.0 * angle)
            if r > edge + 1.4:
                continue
            if r > edge:
                if (x + y) % 2 == 0 and r < edge + 0.5 + 0.9 * max(0.0, math.sin(23.0 * angle)):
                    img.putpixel((x, y), RAMP[0] + (255,))
                continue
            swirl = angle + r * 0.28
            arms = 0.5 + 0.5 * math.sin(2.0 * swirl + r * 0.05 + 0.7 * math.sin(dy * 0.8 + dx * 0.3))
            grain = math.sin(dx * 2.3 + math.sin(dy * 1.7) * 2.0) * math.sin(dy * 2.1 + math.sin(dx * 1.3) * 2.0)
            veins = math.sin(5.0 * swirl + math.sin(r * 0.9) * 1.5)
            h = (1.0 - r / edge) * 0.85 + (arms - 0.5) * 0.4 + grain * 0.09 + veins * 0.06
            level = max(0.0, min(0.999, h)) * len(RAMP)
            idx = int(level)
            if (x + y) % 2 == 0 and level - idx > 0.75 and idx + 1 < len(RAMP):
                idx += 1
            img.putpixel((x, y), RAMP[idx] + (255,))
    img.save(os.path.join(os.path.dirname(OUT), "sun_big.png"))
    print("wrote sun_big")


if __name__ == "__main__":
    main()
    main(2, "sun_x2.png")
    great()
