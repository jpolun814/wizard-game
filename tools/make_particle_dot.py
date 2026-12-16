"""Draws art/particles_px/circle_05.png: the round soft dot most spells and weather use (Black Hole's
pull, Bathe, Moonbeam's motes, cave drips, snowflakes, rain drops, the hit burst).

Our own drawing, not a pack picture. Drawn at 32 x 32 with a smooth fade in 12 alpha steps, then a
dark grey rim, so the dot still shows on bright snow. Stored at 128 x 128 by nearest-neighbour scaling
(x4), the canvas the game expects. The fade reaches the edge of a circle about 8 pixels across the
32-pixel grid, which is the size the game has always drawn this texture at. Colour is grey with alpha
only, because the game tints every particle through its own colour.
Run: uv run --isolated --with pillow python -I tools/make_particle_dot.py
"""
import math
import os

from PIL import Image

N = 32
CENTRE = 15.5
RADIUS = 8.0  # the visible edge of the dot, in pixels on the 32 grid
LEVELS = 12  # alpha steps, so the fade is smooth but still made of pixels
FILL = (240, 240, 240)
RIM = (60, 60, 60)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "particles_px", "circle_05.png")


def step(alpha: float) -> int:
    """Snap a 0..1 alpha to one of LEVELS steps, 0..255."""
    level = int(round(min(max(alpha, 0.0), 1.0) * (LEVELS - 1)))
    return level * 255 // (LEVELS - 1)


def main() -> None:
    image = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - CENTRE, y - CENTRE) / RADIUS
            if d < 0.8:
                alpha = max((1.0 - (d / 0.8) ** 2) ** 0.6, 0.2)
                image.putpixel((x, y), FILL + (step(alpha),))
            elif d < 1.0:
                image.putpixel((x, y), RIM + (step(1.0 - (d - 0.8) / 0.2 * 0.6),))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    image.resize((128, 128), Image.NEAREST).save(OUT, optimize=True)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
