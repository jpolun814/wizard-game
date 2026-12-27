"""Draws the small sprites of the shots: a thorn (Barbs), a pebble (Pebble), a hailstone (Hailstorm) and an insect (Insect Plague). Each is drawn at the
size the game shows it, one art pixel to one world pixel. Never edit the PNGs by hand: change this file and run it.

No outside source.
Run:  python tools/make_shot_art.py   (then `godot --headless --path . --import`)
"""
import math
import os

from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "fx")

# One letter a color; '.' is clear.
KEY = {
    "o": (16, 28, 18, 255),     # outline of the plant
    "d": (38, 66, 34, 255),     # deep green shaft
    "g": (74, 128, 56, 255),    # green
    "l": (132, 190, 96, 255),   # lit green
    "t": (226, 214, 170, 255),  # pale tip
    "q": (40, 30, 24, 255),     # outline of the stone
    "w": (150, 124, 88, 255),   # stone
    "s": (104, 84, 62, 255),    # stone shadow
    "h": (196, 172, 134, 255),  # stone light
    "y": (226, 208, 172, 255),  # stone gleam
    "e": (44, 80, 130, 255),    # outline of the ice
    "z": (255, 255, 255, 255),  # ice gleam
    "i": (214, 240, 255, 255),  # ice
    "j": (150, 200, 235, 255),  # ice shade
    "k": (90, 140, 200, 255),   # ice dark
    "b": (34, 30, 22, 255),     # an insect's black
    "a": (206, 146, 40, 255),   # its amber bands
    "n": (146, 110, 74, 255),   # the light along its back and legs
    "r": (222, 66, 44, 255),    # its eye
    "x": (236, 228, 204, 255),  # its sting
    "u": (238, 238, 226, 240),  # the edge of a wing
    "v": (178, 182, 176, 170),  # the thin of a wing
}

SPRITES = {
    # points to the right, so its head is on the right edge: a barbed shaft with leaves at the tail
    "thorn": [
        "..ol....o...............",
        ".oldo..oto..............",
        "oodggooodoooooooooo.....",
        "dllllllllllllllllllttt..",
        "dggggggggggggggggtttttty",
        ".ooddooooooddooooooo....",
        "...odo.....oto..........",
        "....o.......o...........",
    ],
    "hailstone": [
        "....eeee....",
        "..eeiiiiee..",
        ".eizziiiijje",
        ".eizzijjjjje",
        "eiizijjijjke",
        "eiiijjiijkke",
        "eiijjjjjjkke",
        "eijjkjjkkkke",
        ".ejjjkkkkke.",
        ".eejkkkkkee.",
        "...eekkee...",
        ".....ee.....",
    ],
    # one stinging insect of a swarm, head to the right: two frames of 10 x 8 side by side, wings up
    # and wings out
    "insect": [
        "..uu................",
        "..uvu...............",
        "...uvu.nn.uuu....nn.",
        ".nn.uvnbrnuvvvu.nbrn",
        "nabanbbbbb.nuvvvbbbb",
        "babab.n.n.nabaunn.n.",
        "xb.b.n..n.xaba.n..n.",
        "x...n.....x...n.....",
    ],
}

# letters of a sprite that the key lacks are a mistake
SPRITES["thorn"] = [row.replace("y", "t") for row in SPRITES["thorn"]]

for name, rows in SPRITES.items():
    width = max(len(r) for r in rows)
    image = Image.new("RGBA", (width, len(rows)), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                image.putpixel((x, y), KEY[ch])
    image.save(os.path.join(OUT, name + ".png"))
    print("wrote", name, image.size)


def pebble_x2():
    """The Pebble's 2x art: the same stone (a round grey rock lit from the top left) drawn at 24 x 16, so it is fresh detail, not
    an enlarged 12 x 8 picture. Shown at half size it is 12 x 8."""
    w, h = 24, 16
    cx, cy, rx, ry = 11.5, 7.5, 11.0, 7.0
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for y in range(h):
        for x in range(w):
            nx, ny = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
            r = math.hypot(nx, ny)
            if r > 1.0:
                continue
            if r > 0.86:
                image.putpixel((x, y), KEY["q"])  # the outline of the stone
                continue
            # lit from the top left, with a little grain so the face is not smooth
            grain = 0.07 * math.sin(x * 2.9 + y * 1.7) * math.sin(y * 3.1 - x * 0.9)
            light = -0.55 * nx - 0.7 * ny + grain
            if light > 0.55:
                color = KEY["y"]
            elif light > 0.25:
                color = KEY["h"]
            elif light > -0.05:
                color = KEY["w"]
            elif light > -0.35:
                color = KEY["s"]
            else:
                color = KEY["q"]
            image.putpixel((x, y), color)
    image.save(os.path.join(OUT, "pebble_x2.png"))
    print("wrote pebble_x2", image.size)


if __name__ == "__main__":
    pebble_x2()
