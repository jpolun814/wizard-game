"""Draws art/particles_px/spark_04.png: the jagged bolt fleck that Spark and the storm sparks throw.

Our own drawing, not a pack picture. Drawn on a 32 x 32 grid as three short forked strokes of a
broken bolt, squeezed vertically so the fleck fills the same footprint as the Kenney spark it
replaces (about 48 x 56 of 128 px). The alpha falls off in 4 steps and the colour is light grey,
which the game tints. Stored at 128 x 128 by nearest-neighbour scaling x4.
Run: uv run --isolated --with pillow python -I tools/make_spark_bolt.py
"""
import os

from PIL import Image, ImageDraw

N = 32
LEVELS = 4
SQUEEZE = 0.55  # the bolt is taller than the old spark; squeeze it to the same height
COLOUR = (204, 204, 204)
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "art", "particles_px", "spark_04.png")

# Each stroke: its points on the 32 grid, and its width in cells.
STROKES = [
    ([(12, 3), (16, 10), (13, 14), (19, 22), (15, 28)], 1.0),
    ([(16, 10), (20, 12)], 0.8),
    ([(13, 14), (9, 17)], 0.8),
]


def step(alpha: float) -> int:
    """Snap a 0..1 alpha to one of LEVELS steps, 0..255."""
    level = int(round(min(max(alpha, 0.0), 1.0) * (LEVELS - 1)))
    return level * 255 // (LEVELS - 1)


def main() -> None:
    # Draw eight times finer, then average back down so the edges get soft steps.
    fine = Image.new("L", (N * 8, N * 8), 0)
    draw = ImageDraw.Draw(fine)
    for points, width in STROKES:
        squeezed = [(x * 8 + 4, (16 + (y - 16) * SQUEEZE) * 8 + 4) for x, y in points]
        draw.line(squeezed, fill=255, width=int(width * 8))
    coarse = fine.resize((N, N), Image.BOX)
    small = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    for y in range(N):
        for x in range(N):
            a = coarse.getpixel((x, y)) / 255.0
            if a > 0.05:
                small.putpixel((x, y), (*COLOUR, step(a)))
    small.resize((128, 128), Image.NEAREST).save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
