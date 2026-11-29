"""Builds the ocean world's backdrop (handoff chapter 20) from a downloaded pack, darkened to the game's night:

  python -I tools/prepare_ocean_art.py <underwater-fantasy layers dir>

- art/backgrounds/ocean/{far,sand,rocks,weeds}.png: ansimuz's "Underwater Fantasy" layers (CC-BY 3.0,
  opengameart.org/content/underwater-fantasy): far.png, sand.png, foreground-1.png and foreground-2.png.

The layers are bright and blue as they come: they are grayed a little, darkened and turned toward the sea's teal, so they
sit in the dark with the rest of the game. Nothing is drawn here: every pixel is the pack's own, in other colors.
(The wrecked ships are our own, drawn by tools/wizard_parts/props.py.)
"""
import os
import sys
from PIL import Image


def darken(im: Image.Image, k: float, tint: tuple) -> Image.Image:
    out = im.copy()
    src, dst = im.load(), out.load()
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            r, g, b, a = src[x, y]
            gray = r * 0.3 + g * 0.59 + b * 0.11
            dst[x, y] = tuple(int((c * 0.5 + gray * 0.5) * k * t) for c, t in zip((r, g, b), tint)) + (a,)
    return out


def main() -> None:
    layers = sys.argv[1]
    os.makedirs("art/backgrounds/ocean", exist_ok=True)
    for source, name in [("far", "far"), ("sand", "sand"), ("foreground-1", "rocks"), ("foreground-2", "weeds")]:
        im = Image.open(os.path.join(layers, source + ".png")).convert("RGBA")
        darken(im, 0.5, (0.75, 0.95, 1.0)).save(f"art/backgrounds/ocean/{name}.png")
        print("wrote", name)


main()
