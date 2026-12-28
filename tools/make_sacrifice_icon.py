"""Generates art/ui/sacrifice_icon.png (24x24): a crisp dark-gothic pixel-art burning page /
crimson flame icon for the Sacrifice button in the spellbook."""

from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT_PATH = ROOT / "art" / "ui" / "sacrifice_icon.png"

# 24x24 pixel art grid:
# . = transparent
# O = dark ink outline (#2a1014)
# R = deep crimson flame (#8a1626)
# F = bright flame (#d93438)
# G = gold ember core (#f5b841)
# Y = white-hot tip (#fff0c2)
# P = parchment corner (#d9bc9b)
# S = parchment shade (#b88f72)
ROWS = [
    "........................",
    "...........O............",
    "..........OFO...........",
    ".........OFRFO..........",
    ".........OFGFO..........",
    "........ORFGFOO.........",
    ".......ORFFGFFO.........",
    "......ORRFGYYFOO........",
    "......ORFGYYYFFO........",
    ".....OORFGYYGFFO........",
    ".....ORFGGYYGFFOO.......",
    "....OOOFFGGGGFFRO.......",
    "....OPOFFGGFGFFROO......",
    "....OPORFFFFFFRROO......",
    "....OPSORRFFFRRROO......",
    "....OPSPOORRRROOOO......",
    "....OPSPPPSSSSPOOO......",
    "....OPSSPPPSSPPPO.......",
    "....OPPPPSSSPPPPO.......",
    "....OPSSPPPPSSPPO.......",
    "....OPPPPPSSPPPPO.......",
    "....OSSSSSSSSSSSO.......",
    ".....OOOOOOOOOOO........",
    "........................",
]

PALETTE = {
    "O": (42, 16, 20, 255),
    "R": (138, 22, 38, 255),
    "F": (217, 52, 56, 255),
    "G": (245, 184, 65, 255),
    "Y": (255, 240, 194, 255),
    "P": (217, 188, 155, 255),
    "S": (184, 143, 114, 255),
}


def main() -> None:
    h = len(ROWS)
    w = len(ROWS[0])
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y, row in enumerate(ROWS):
        for x, ch in enumerate(row):
            if ch in PALETTE:
                px[x, y] = PALETTE[ch]
    img.save(OUT_PATH)
    print(f"Saved {OUT_PATH} ({w}x{h})")


if __name__ == "__main__":
    main()
