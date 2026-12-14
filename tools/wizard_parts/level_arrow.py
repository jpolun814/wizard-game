"""The level mark on a spellbook page: a small up arrow, shown from level 2 up (docs/handoff/32b_levels_build.md step 7;
the owner changed the wax seal to this arrow on 2026-12-13). An original picture drawn here in code: one flat light green,
a narrow head over a short, thin shaft. The level number is written in the head by the game (a Label, dark green, 16 px),
not in this picture. The arrow is 13 x 19 pixels, the mouse icon's height and grain: the book shows it at `Spellbook.CELL`
screen pixels a pixel, as it shows the mouse. Run it from anywhere:

    uv run --isolated --with pillow python -I tools/wizard_parts/level_arrow.py

It writes art/ui/level_arrow.png. Never edit the PNG by hand: change this file and run it.
"""
import os
from PIL import Image

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
W, H = 13, 19
HEAD_ROWS = 13       # the head is the top thirteen rows; the shaft under it is short
HEAD_HALF = 6        # its base is thirteen pixels wide
SHAFT_HALF = 1       # the shaft is three pixels wide
INK = "#9fe39c"      # light green: a level is a gain, so the mark reads as a positive thing
EMPTY = (0, 0, 0, 0)


def hexrgb(c: str) -> tuple:
    return (int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16), 255)


def main() -> None:
    img = Image.new("RGBA", (W, H), EMPTY)
    mid = W // 2
    for y in range(HEAD_ROWS):
        half = round(y * HEAD_HALF / (HEAD_ROWS - 1))
        for x in range(mid - half, mid + half + 1):
            img.putpixel((x, y), hexrgb(INK))
    for y in range(HEAD_ROWS, H):
        for x in range(mid - SHAFT_HALF, mid + SHAFT_HALF + 1):
            img.putpixel((x, y), hexrgb(INK))
    out = os.path.normpath(os.path.join(ROOT, "art", "ui", "level_arrow.png"))
    os.makedirs(os.path.dirname(out), exist_ok=True)
    img.save(out)
    print("wrote", out)


if __name__ == "__main__":
    main()
