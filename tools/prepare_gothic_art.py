"""Copies the backdrops of the graveyard, the jungle and the castle from ansimuz's GothicVania packs (CC0, see art/CREDITS.md),
and joins some of their layers into strips. The ground is not from these packs: it is drawn by tools/prepare_earth.py.
Everything else is drawn by the game's own scripts, so nothing here writes over it.

    python tools/prepare_gothic_art.py <downloads dir>

The downloads dir holds the unzipped packs, each in its own folder: x_gothicvania-cemetery-files, x_swamp, x_church.
The backdrop pictures are copied at their own size.
"""

import os
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

CEMETERY = "x_gothicvania-cemetery-files/gothicvania-cemetery-files/Assets/Environment/"
SWAMP = "x_swamp/Gothicvania Swamp files/Evironment/"
CHURCH = "x_church/gothicvania church files/ENVIRONMENT/"

# Backdrop layers per place, farthest first: name -> file (and a crop box for sheets holding several pictures).
BACKDROPS = {
    "cemetery": [("sky", CEMETERY + "background.png", None), ("far", CEMETERY + "mountains.png", None),
                 ("near", CEMETERY + "graveyard.png", None)],
    "swamp": [("sky", SWAMP + "background.png", None), ("far", SWAMP + "mid-layer-01.png", None),
              ("mid", SWAMP + "mid-layer-02.png", None), ("near", SWAMP + "trees.png", None)],
    "church": [("far", CHURCH + "backgrounds.png", (0, 0, 160, 192)), ("mid", CHURCH + "backgrounds.png", (176, 0, 304, 192)),
               ("near", CHURCH + "backgrounds.png", (320, 0, 448, 192)), ("gargoyle", CHURCH + "backgrounds.png", (464, 0, 544, 192))],
}


def main():
    downloads = sys.argv[1] if len(sys.argv) > 1 else "."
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
