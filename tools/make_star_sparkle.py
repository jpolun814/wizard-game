"""Draws art/particles_px/star_04.png: the small sparkle that bursts from ice, thunder and pickups.

Our own drawing, not a pack picture. Drawn on a 32 x 32 grid as a four-point diamond with a bright
centre, on the same footprint as the Kenney star it replaces (about 40 of 128 px across), so the
sparkle keeps its size on screen. Alpha falls off in 4 steps and the colour is light grey, the same
three grey levels the game tints. Stored at 128 x 128 by nearest-neighbour scaling x4.
Run: uv run --isolated --with pillow python -I tools/make_star_sparkle.py
"""
import os

from PIL import Image

N = 32
CENTRE = 15.5
LEVELS = 4
COLOUR = (204, 204, 204)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "particles_px", "star_04.png")


def step(alpha: float) -> int:
    """Snap a 0..1 alpha to one of LEVELS steps, 0..255."""
    level = int(round(min(max(alpha, 0.0), 1.0) * (LEVELS - 1)))
    return level * 255 // (LEVELS - 1)


def diamond_alpha(dx: float, dy: float) -> float:
    """Full at the centre, falling to nothing five cells out along the four arms."""
    d = dx + dy
    if d <= 1:
        return 1.0
    if d <= 5:
        return 0.65 - 0.1 * (d - 2)
    return 0.0


def main() -> None:
    small = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    for y in range(N):
        for x in range(N):
            a = diamond_alpha(abs(x - CENTRE), abs(y - CENTRE))
            if a > 0.02:
                small.putpixel((x, y), (*COLOUR, step(a)))
    out = small.resize((128, 128), Image.NEAREST)
    out.save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
