"""Builds the art that still comes from ansimuz's GothicVania packs (CC0, see art/CREDITS.md): the ground tiles, the ice made from the stone, and the backdrops
of the graveyard, the jungle and the castle. Everything else is drawn by the game's own scripts, so nothing here writes over it.

    python tools/prepare_gothic_art.py <downloads dir>

The downloads dir holds the unzipped packs, each in its own folder: x_gothicvania-cemetery-files, x_swamp, x_church.
The tiles are packed into the 16-piece atlas layout terrain.gd reads. Everything else is copied at its own size.
"""

import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

CEMETERY = "x_gothicvania-cemetery-files/gothicvania-cemetery-files/Assets/Environment/"
SWAMP = "x_swamp/Gothicvania Swamp files/Evironment/"
CHURCH = "x_church/gothicvania church files/ENVIRONMENT/"

# Each tileset is described by the 16 px tiles that play each role: the corners, edges and middle of a block of
# ground, its bottom, and the plain deep earth under it. A cell is (x, y) in the tileset, or ("fill", (x, y)) for a
# tile flooded with that cell's most common color. Each 32 px piece of the game's atlas is built from four of them,
# so the ground has the same pixel size as the characters standing on it.
PIECES = ["top_left", "top", "top_right", "single",
          "left", "center", "right", "ledge_left",
          "bottom_left", "bottom", "bottom_right", "ledge_middle",
          "column_top", "column_middle", "column_bottom", "ledge_right",
          "deep_left", "deep", "deep_right", "deep_single"]
# piece -> its four quarters, top-left, top-right, bottom-left, bottom-right, as role names.
LAYOUT = {
    "top_left": ("TL", "T", "L", "C"), "top": ("T", "T", "C", "C"), "top_right": ("T", "TR", "C", "R"),
    "single": ("TL", "TR", "BL", "BR"),
    "left": ("L", "C", "L", "D"), "center": ("C", "C", "D", "D"), "right": ("C", "R", "D", "R"),
    "ledge_left": ("TL", "T", "BL", "B"),
    "bottom_left": ("L", "D", "BL", "B"), "bottom": ("D", "D", "B", "B"), "bottom_right": ("D", "R", "B", "BR"),
    "ledge_middle": ("T", "T", "B", "B"),
    "column_top": ("TL", "TR", "L", "R"), "column_middle": ("L", "R", "L", "R"), "column_bottom": ("L", "R", "BL", "BR"),
    "ledge_right": ("T", "TR", "B", "BR"),
    "deep_left": ("L", "D", "L", "D"), "deep": ("D", "D", "D", "D"), "deep_right": ("D", "R", "D", "R"),
    "deep_single": ("L", "R", "L", "R"),
}
TILESETS = {
    "cemetery": {"src": CEMETERY + "tileset.png", "roles": {
        "TL": (1, 4), "T": (5, 4), "TR": (2, 4), "L": (1, 5), "C": (5, 5), "R": (2, 5),
        "BL": (1, 6), "B": ("fill", (1, 6)), "BR": (2, 6), "D": ("fill", (1, 6))}},
    "swamp": {"src": SWAMP + "tileset.png", "roles": {
        "TL": (0, 0), "T": (3, 0), "TR": (20, 0), "L": (0, 1), "C": (3, 1), "R": (20, 1),
        "BL": (0, 3), "B": (3, 3), "BR": (20, 3), "D": (3, 3)}},
    "church": {"src": CHURCH + "tileset.png", "roles": {
        "TL": (0, 10), "T": (1, 10), "TR": (2, 10), "L": (0, 11), "C": (1, 11), "R": (2, 11),
        "BL": (0, 12), "B": (1, 12), "BR": (2, 12), "D": ("fill", (1, 12))}},
    # Cut stone from the church for every pillar, mound and Stone Wall: each piece is one block of four stones.
    "stone": {"src": CHURCH + "tileset.png", "roles": {
        "TL": (4, 7), "T": (4, 7), "TR": (5, 7), "L": (4, 8), "C": (4, 8), "R": (5, 8),
        "BL": (4, 8), "B": (4, 8), "BR": (5, 8), "D": (5, 8)}},
}
ATLAS_TILE = 64
ATLAS_PAD = 4

# Backdrop layers per place, farthest first: name -> file (and a crop box for sheets holding several pictures).
BACKDROPS = {
    "cemetery": [("sky", CEMETERY + "background.png", None), ("far", CEMETERY + "mountains.png", None),
                 ("near", CEMETERY + "graveyard.png", None)],
    "swamp": [("sky", SWAMP + "background.png", None), ("far", SWAMP + "mid-layer-01.png", None),
              ("mid", SWAMP + "mid-layer-02.png", None), ("near", SWAMP + "trees.png", None)],
    "church": [("far", CHURCH + "backgrounds.png", (0, 0, 160, 192)), ("mid", CHURCH + "backgrounds.png", (176, 0, 304, 192)),
               ("near", CHURCH + "backgrounds.png", (320, 0, 448, 192)), ("gargoyle", CHURCH + "backgrounds.png", (464, 0, 544, 192))],
}

def recolor(image, ramp):
    """Maps a picture's dark to light onto two colors."""
    out = image.copy()
    px = out.load()
    low, high = ramp
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            k = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            px[x, y] = tuple(int(low[i] + (high[i] - low[i]) * k) for i in range(3)) + (a,)
    return out


def build_atlas(spec, downloads, dst):
    src = Image.open(os.path.join(downloads, spec["src"])).convert("RGBA")

    def role(name):
        how = spec["roles"][name]
        if how[0] == "fill":
            c = how[1]
            cell = src.crop((c[0] * 16, c[1] * 16, c[0] * 16 + 16, c[1] * 16 + 16))
            color = max((n for n in cell.getcolors(256) if n[1][3] > 200), key=lambda n: n[0])[1]
            return Image.new("RGBA", (16, 16), color)
        return src.crop((how[0] * 16, how[1] * 16, how[0] * 16 + 16, how[1] * 16 + 16))

    cell_size = ATLAS_TILE + ATLAS_PAD * 2
    atlas = Image.new("RGBA", (cell_size * 4, cell_size * 5))
    for i, piece in enumerate(PIECES):
        quarters = LAYOUT[piece]
        t = Image.new("RGBA", (32, 32))
        for q, name in enumerate(quarters):
            t.alpha_composite(role(name), ((q % 2) * 16, (q // 2) * 16))
        t = t.resize((ATLAS_TILE, ATLAS_TILE), Image.NEAREST)
        # Extrude the edges into the padding, so neighboring tiles never bleed in.
        padded = t.resize((ATLAS_TILE + ATLAS_PAD * 2, ATLAS_TILE + ATLAS_PAD * 2), Image.NEAREST)
        padded.paste(t, (ATLAS_PAD, ATLAS_PAD))
        atlas.paste(padded, ((i % 4) * cell_size, (i // 4) * cell_size))
    atlas.save(dst, optimize=True)


def build_ice(downloads, props, tiles):
    """The church's cut stone, recolored, for ice blocks; and one plain block of it to fill shapes with."""
    ramp = ((18, 58, 96), (228, 248, 255))
    recolor(Image.open(os.path.join(tiles, "stone.png")).convert("RGBA"), ramp).save(os.path.join(tiles, "ice.png"), optimize=True)
    church = Image.open(os.path.join(downloads, CHURCH + "tileset.png")).convert("RGBA")
    recolor(church.crop((64, 112, 96, 144)), ramp).save(os.path.join(props, "ice_fill.png"), optimize=True)


def main():
    downloads = sys.argv[1] if len(sys.argv) > 1 else "."
    tiles = os.path.join(ROOT, "art", "tiles")
    os.makedirs(tiles, exist_ok=True)
    for name, spec in TILESETS.items():
        build_atlas(spec, downloads, os.path.join(tiles, name + ".png"))
    props = os.path.join(ROOT, "art", "props")
    os.makedirs(props, exist_ok=True)
    build_ice(downloads, props, tiles)
    for place, layers in BACKDROPS.items():
        out = os.path.join(ROOT, "art", "backgrounds", place)
        os.makedirs(out, exist_ok=True)
        for name, src, box in layers:
            im = Image.open(os.path.join(downloads, src)).convert("RGBA")
            (im.crop(box) if box else im).save(os.path.join(out, name + ".png"), optimize=True)
    # The cathedral's wall is one long strip of its panels: window, pillar, altar, pillar, gargoyle, pillar.
    church = os.path.join(ROOT, "art", "backgrounds", "church")
    panels = [Image.open(os.path.join(church, n + ".png")) for n in ["far", "mid", "near", "mid", "gargoyle", "mid"]]
    hall = Image.new("RGBA", (sum(p.width for p in panels), 192))
    x = 0
    for panel in panels:
        hall.paste(panel, (x, 0))
        x += panel.width
    hall.save(os.path.join(church, "hall.png"), optimize=True)
    # The swamp's two middle layers are two stretches of the same woods; side by side they make one longer strip.
    swamp = os.path.join(ROOT, "art", "backgrounds", "swamp")
    a, b = Image.open(os.path.join(swamp, "far.png")), Image.open(os.path.join(swamp, "mid.png"))
    woods = Image.new("RGBA", (a.width + b.width, a.height))
    woods.paste(a, (0, 0))
    woods.paste(b, (a.width, 0))
    woods.save(os.path.join(swamp, "woods.png"), optimize=True)

if __name__ == "__main__":
    main()
