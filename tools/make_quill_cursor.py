"""Generates art/ui/quill_cursor.png (64x64): a regal, ornate dark-gothic arcane quill cursor
with a royal violet-to-lilac feathered plume, antique gold ferrule collar, dark obsidian nib, and
glowing crimson-magenta ink at the tip. Sized to match the wand cursor (~72px diagonal)."""

from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_PATH = ROOT / "art" / "ui" / "quill_cursor.png"

# 28x28 pattern scaled 2x -> 56x56 inside a 64x64 canvas (hotspot at bottom-left nib).
# . = transparent
# O = deep plum-black outline
# D = royal midnight violet feather base
# V = rich amethyst plume
# L = luminous lilac highlight
# W = silver-white enchanted feather edge
# G = antique gold ferrule / collar
# B = bright gold glint
# K = dark obsidian shaft / nib
# R = crimson-magenta dipped ink
# P = glowing bright rose-crimson tip
ROWS = [
    ".........................OO.",
    "........................OWO.",
    ".......................OLWO.",
    "......................OLLWO.",
    ".....................OVLLWO.",
    "....................OVVLLWO.",
    "...................ODVVLLWO.",
    "..................ODVVVLLWO.",
    ".................ODVVLLWOO..",
    "................ODVVVLLWO...",
    "...............ODVVVLLWOO...",
    "..............OGOVVLLWOO....",
    ".............OBOGVVLLOO.....",
    "............OBOGVVLLWO......",
    "...........OGOGVLLWOO.......",
    "..........OKOGVLLOO.........",
    ".........OKOGVOO............",
    "........OGBOGOO.............",
    ".......OGBGO................",
    "......OKGBO.................",
    ".....OKKGO..................",
    "....OKKOO...................",
    "...OKROO....................",
    "..OKRRO.....................",
    ".ORPRO......................",
    "OPRPO.......................",
    "OOO.........................",
    "............................",
]

PALETTE = {
    "O": (28, 18, 28, 255),     # deep plum-black outline
    "D": (164, 158, 178, 255),  # cool pearl-silver feather shadow
    "V": (208, 204, 218, 255),  # soft silver-ivory plume
    "L": (236, 234, 242, 255),  # bright pearl-white feather
    "W": (255, 253, 250, 255),  # pure luminous white edge
    "G": (184, 134, 44, 255),   # antique gold collar
    "B": (248, 214, 108, 255),  # bright gold glint
    "K": (48, 34, 56, 255),     # obsidian shaft / nib
    "R": (176, 28, 64, 255),    # crimson-magenta ink
    "P": (255, 96, 128, 255),   # glowing ink tip
}


def main() -> None:
    scale = 2
    sh = len(ROWS)
    sw = len(ROWS[0])
    small = Image.new("RGBA", (sw, sh), (0, 0, 0, 0))
    px = small.load()
    for y, row in enumerate(ROWS):
        for x, ch in enumerate(row):
            if ch in PALETTE:
                px[x, y] = PALETTE[ch]
    big = small.resize((sw * scale, sh * scale), Image.NEAREST)
    canvas = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    canvas.paste(big, (4, 4), big)
    canvas.save(OUT_PATH)
    print(f"Saved {OUT_PATH} (64x64)")


if __name__ == "__main__":
    main()
