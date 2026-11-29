"""Makes the small pixel pictures of the biomes' living scenery, drawn by hand here as maps of pixels (own work, CC0):
art/props/bat_0..1.png (a bat, wings up and down), bird_0..1.png (a bird, wings up and down), crystal_1..3.png (cave crystals) and
crystal_level.png (the one that sets the sparring partner's level), each at the size the game shows it.
Run from the project folder:  python -I tools/prepare_biome_critters.py"""
from PIL import Image

BAT = ["#15101c"]
BAT_UP = ["#................#", "##..............##", "###....#..#....###", "####...####...####", ".####..#..#..####.", ".################.",
          "..##############..", "..##.########.##..", "..#...######...#..", "........##........"]
BAT_DOWN = ["........##........", ".....#.####.#.....", "...####....####...", "..##############..", ".################.",
            "####..######..####", "###....####....###", "##......##......##", "##..............##", "#................#"]
BIRD = ["#e0703a"]
BIRD_UP = ["#................#", "##..............##", ".###..........###.", "..####......####..", "...#####..#####...", "....##########....",
           ".....########.....", "......######......", ".......####.......", "........##........"]
BIRD_DOWN = ["........##........", ".......####.......", "......######......", ".....########.....", "...############...", "..##############..",
             ".####..####..####.", "###.....##.....###", "##..............##", "#................#"]
COLOURS = {"#": (18, 58, 90, 255), "w": (255, 255, 255, 255), "h": (216, 251, 255, 255), "b": (90, 215, 232, 255), "m": (66, 170, 202, 255),
           "d": (42, 127, 168, 255), "e": (30, 94, 134, 255), ".": (0, 0, 0, 0)}


def facets(w, tip, h):
    """A pointed crystal w wide and h tall, as rows: a lit face, a middle one and a shaded one, meeting along edges that run from its tip."""
    rows = []
    for y in range(h):
        half = min(w / 2.0, 0.6 + y * (w / 2.0) / tip)
        if y > h - 4:
            half -= (y - (h - 4)) * 1.6
        row = ""
        for x in range(w):
            off = x + 0.5 - w / 2.0
            if abs(off) > half:
                row += "."
            elif abs(off) > half - 1.0 or y == h - 1:
                row += "#"
            else:
                at = off / max(half, 1.0)
                tone = "h" if at < -0.45 else "b" if at < 0.0 else "m" if at < 0.35 else "d" if at < 0.7 else "e"
                if -0.1 < at < 0.05 and y < h - 6:
                    tone = "w"  # the ridge catches the light
                if (x * 7 + y * 3) % 41 == 0:
                    tone = "w"
                row += tone
        rows.append(row)
    return rows


def draw(rows, color_of, path):
    im = Image.new("RGBA", (len(rows[0]), len(rows)), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            im.putpixel((x, y), color_of(ch))
    im.save(path)
    return im


def solid(color):
    c = tuple(int(color[i:i + 2], 16) for i in (1, 3, 5)) + (255,)
    return lambda ch: c if ch == "#" else (0, 0, 0, 0)


for i, rows in enumerate([BAT_UP, BAT_DOWN]):
    draw(rows, solid(BAT[0]), "art/props/bat_%d.png" % i)
for i, rows in enumerate([BIRD_UP, BIRD_DOWN]):
    draw(rows, solid(BIRD[0]), "art/props/bird_%d.png" % i)
tall, short = facets(21, 15, 39), facets(21, 12, 30)
draw(tall, lambda ch: COLOURS[ch], "art/props/crystal_1.png")
draw(short, lambda ch: COLOURS[ch], "art/props/crystal_2.png")
for name, size, parts in (("crystal_3", (39, 39), ((short, (0, 9)), (tall, (18, 0)))),
                          ("crystal_level", (26, 26), ((facets(13, 8, 20), (0, 6)), (facets(13, 10, 26), (13, 0))))):
    cluster = Image.new("RGBA", size, (0, 0, 0, 0))
    for k, (rows, at) in enumerate(parts):
        im = Image.new("RGBA", (len(rows[0]), len(rows)), (0, 0, 0, 0))
        for y, row in enumerate(rows):
            for x, ch in enumerate(row):
                im.putpixel((x, y), COLOURS[ch])
        cluster.alpha_composite(im, at)
    cluster.save("art/props/%s.png" % name)
