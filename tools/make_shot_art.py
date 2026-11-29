"""Draws the small sprites of the shots: a thorn (Barbs), a pebble (Pebble), a hailstone (Hailstorm) and an insect (Insect Plague). Each is drawn at the
size the game shows it, one art pixel to one world pixel. Never edit the PNGs by hand: change this file and run it.

No outside source.
Run:  python tools/make_shot_art.py   (then `godot --headless --path . --import`)
"""
from PIL import Image
import os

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
    "b": (34, 30, 22, 255),     # an insect's body
    "v": (205, 205, 195, 190),  # its wings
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
    "pebble": [
        "....qqqq....",
        "..qqhyyhqq..",
        ".qhyyhhhwwq.",
        "qhyhhhwwwwsq",
        "qhhhwwqwwssq",
        "qhwwwwwqwssq",
        ".qwwwssssqq.",
        "..qqqqqqqq..",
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
    # two frames side by side, wings up and wings out, one insect of a swarm
    "insect": [
        "v...v.....",
        ".vbv.vbbbv",
        "..b.....b.",
        "..b.....b.",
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
