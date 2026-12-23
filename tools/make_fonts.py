"""Generates the game's original pixel bitmap fonts (BMFont text .fnt + RGBA PNG atlases):
  - fonts/aetheric.fnt + fonts/aetheric.png (26px royal blackletter display font)
  - fonts/grimoire_sans.fnt + fonts/grimoire_sans.png (9px crisp HUD & body font)

Uses pure Python stdlib (no external dependencies).
Run with: python tools/make_fonts.py
"""
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS_DIR = os.path.join(ROOT, "fonts")


def save_png(path, w, h, buf):
    raw = b"".join(b"\x00" + bytes(buf[y * w * 4 : (y + 1) * w * 4]) for y in range(h))

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


def write_bmfont(name, glyphs, line_h, base_y, space_adv, spacing=1):
    """Writes a tight RGBA atlas PNG and BMFont text .fnt file for Godot 4."""
    pad = 1
    chars = sorted(glyphs.keys(), key=ord)
    max_row_w = 512
    # Pack glyphs left-to-right into rows
    x, y, row_h = pad, pad, 0
    placed = []
    atlas_w = 0
    for ch in chars:
        g = glyphs[ch]
        gh = len(g)
        gw = len(g[0]) if gh > 0 else 0
        if ch == " ":
            placed.append((ch, 0, 0, 0, 0, space_adv, g))
            continue
        if x + gw + pad > max_row_w:
            x = pad
            y += row_h + pad
            row_h = 0
        placed.append((ch, x, y, gw, gh, gw + spacing, g))
        x += gw + pad
        atlas_w = max(atlas_w, x)
        row_h = max(row_h, gh)
    atlas_h = y + row_h + pad
    # Round up atlas dimensions cleanly
    atlas_w = max(atlas_w, 16)
    atlas_h = max(atlas_h, 16)

    buf = bytearray(atlas_w * atlas_h * 4)
    for ch, gx, gy, gw, gh, adv, g in placed:
        if gw == 0 or gh == 0:
            continue
        for ry, row in enumerate(g):
            for rx, cell in enumerate(row):
                if cell == "#":
                    i = ((gy + ry) * atlas_w + (gx + rx)) * 4
                    buf[i] = 255
                    buf[i + 1] = 255
                    buf[i + 2] = 255
                    buf[i + 3] = 255

    png_path = os.path.join(FONTS_DIR, f"{name}.png")
    fnt_path = os.path.join(FONTS_DIR, f"{name}.fnt")
    save_png(png_path, atlas_w, atlas_h, buf)

    lines = [
        f'info face="{name}" size={line_h} bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=1,1 outline=0',
        f"common lineHeight={line_h} base={base_y} scaleW={atlas_w} scaleH={atlas_h} pages=1 packed=0 alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4",
        f'page id=0 file="{name}.png"',
        f"chars count={len(placed)}",
    ]
    for ch, gx, gy, gw, gh, adv, _ in placed:
        lines.append(
            f"char id={ord(ch):<4} x={gx:<4} y={gy:<4} width={gw:<3} height={gh:<3} xoffset=0   yoffset=0   xadvance={adv:<3} page=0  chnl=15"
        )
    with open(fnt_path, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    print(f"Wrote {fnt_path} & {png_path} ({atlas_w}x{atlas_h}, {len(placed)} glyphs)")


# =====================================================================
# 1. GRIMOIRE SANS (9px tall crisp HUD & body font, baseline at row 7)
# =====================================================================
def build_grimoire_sans():
    """14px crisp medieval gothic-serif HUD & body bitmap font (baseline y=11)."""
    H = 14
    raw = {
        "A": [
            "   ##   ",
            "  ####  ",
            " ##  ## ",
            " #    # ",
            " #    # ",
            " ###### ",
            " #    # ",
            " #    # ",
            " #    # ",
            "###  ###",
        ],
        "B": [
            "###### ",
            " #   ##",
            " #    #",
            " #   ##",
            " ##### ",
            " #   ##",
            " #    #",
            " #    #",
            " #   ##",
            "###### ",
        ],
        "C": [
            "  #####",
            " ##   #",
            " #    #",
            " #     ",
            " #     ",
            " #     ",
            " #     ",
            " #    #",
            " ##  ##",
            "  #### ",
        ],
        "D": [
            "#####  ",
            " #  ## ",
            " #   ##",
            " #    #",
            " #    #",
            " #    #",
            " #    #",
            " #   ##",
            " #  ## ",
            "#####  ",
        ],
        "E": [
            "#######",
            " #    #",
            " #     ",
            " #  #  ",
            " ####  ",
            " #  #  ",
            " #     ",
            " #     ",
            " #    #",
            "#######",
        ],
        "F": [
            "#######",
            " #    #",
            " #     ",
            " #  #  ",
            " ####  ",
            " #  #  ",
            " #     ",
            " #     ",
            " #     ",
            "###    ",
        ],
        "G": [
            "  #####",
            " ##   #",
            " #    #",
            " #     ",
            " #  ###",
            " #   # ",
            " #   # ",
            " #   # ",
            " ##  # ",
            "  #### ",
        ],
        "H": [
            "###  ###",
            " #    # ",
            " #    # ",
            " #    # ",
            " ###### ",
            " #    # ",
            " #    # ",
            " #    # ",
            " #    # ",
            "###  ###",
        ],
        "I": [
            "#####",
            "  #  ",
            "  #  ",
            "  #  ",
            "  #  ",
            "  #  ",
            "  #  ",
            "  #  ",
            "  #  ",
            "#####",
        ],
        "J": [
            "  #####",
            "    #  ",
            "    #  ",
            "    #  ",
            "    #  ",
            "    #  ",
            " #  #  ",
            " #  #  ",
            " #  #  ",
            "  ##   ",
        ],
        "K": [
            "###  ###",
            " #   #  ",
            " #  #   ",
            " # #    ",
            " ###    ",
            " #  #   ",
            " #   #  ",
            " #   #  ",
            " #    # ",
            "###  ###",
        ],
        "L": [
            "###    ",
            " #     ",
            " #     ",
            " #     ",
            " #     ",
            " #     ",
            " #     ",
            " #     ",
            " #    #",
            "#######",
        ],
        "M": [
            "###   ###",
            " ##   ## ",
            " ### ### ",
            " # # # # ",
            " #  #  # ",
            " #  #  # ",
            " #     # ",
            " #     # ",
            " #     # ",
            "###   ###",
        ],
        "N": [
            "###  ###",
            " ##   # ",
            " ###  # ",
            " # ## # ",
            " #  ### ",
            " #   ## ",
            " #    # ",
            " #    # ",
            " #    # ",
            "###  ###",
        ],
        "O": [
            "  ####  ",
            " ##  ## ",
            " #    # ",
            " #    # ",
            " #    # ",
            " #    # ",
            " #    # ",
            " #    # ",
            " ##  ## ",
            "  ####  ",
        ],
        "P": [
            "###### ",
            " #   ##",
            " #    #",
            " #    #",
            " #   ##",
            " ##### ",
            " #     ",
            " #     ",
            " #     ",
            "###    ",
        ],
        "Q": [
            "  ####  ",
            " ##  ## ",
            " #    # ",
            " #    # ",
            " #    # ",
            " #    # ",
            " # ## # ",
            " #  # # ",
            " ##  ## ",
            "  #### #",
        ],
        "R": [
            "######  ",
            " #   ## ",
            " #    # ",
            " #   ## ",
            " #####  ",
            " #  #   ",
            " #   #  ",
            " #   #  ",
            " #    # ",
            "###  ###",
        ],
        "S": [
            "  #####",
            " ##   #",
            " #    #",
            " ##    ",
            "  ###  ",
            "    ## ",
            "     # ",
            " #   # ",
            " #  ## ",
            " ####  ",
        ],
        "T": [
            "#######",
            "#  #  #",
            "   #   ",
            "   #   ",
            "   #   ",
            "   #   ",
            "   #   ",
            "   #   ",
            "   #   ",
            "  ###  ",
        ],
        "U": [
            "###  ###",
            " #    # ",
            " #    # ",
            " #    # ",
            " #    # ",
            " #    # ",
            " #    # ",
            " #    # ",
            " ##  ## ",
            "  ####  ",
        ],
        "V": [
            "###  ###",
            " #    # ",
            " #    # ",
            " #    # ",
            "  #  #  ",
            "  #  #  ",
            "  #  #  ",
            "   ##   ",
            "   ##   ",
            "   ##   ",
        ],
        "W": [
            "###   ###",
            " #     # ",
            " #     # ",
            " #  #  # ",
            " #  #  # ",
            " # # # # ",
            "  ## ##  ",
            "  ## ##  ",
            "  #   #  ",
            "  #   #  ",
        ],
        "X": [
            "###  ###",
            " #    # ",
            "  #  #  ",
            "  #  #  ",
            "   ##   ",
            "   ##   ",
            "  #  #  ",
            "  #  #  ",
            " #    # ",
            "###  ###",
        ],
        "Y": [
            "###  ###",
            " #    # ",
            "  #  #  ",
            "  #  #  ",
            "   ##   ",
            "   #    ",
            "   #    ",
            "   #    ",
            "   #    ",
            "  ###   ",
        ],
        "Z": [
            "#######",
            "#    # ",
            "    #  ",
            "   #   ",
            "   #   ",
            "  #    ",
            "  #    ",
            " #     ",
            " #    #",
            "#######",
        ],
        "a": [
            "       ",
            "       ",
            "       ",
            " ##### ",
            "     ##",
            "  #####",
            " ##   #",
            " #    #",
            " ##  ##",
            "  ### #",
        ],
        "b": [
            "##     ",
            " #     ",
            " #     ",
            " # ### ",
            " ##  ##",
            " #    #",
            " #    #",
            " #    #",
            " ##  ##",
            "## ### ",
        ],
        "c": [
            "      ",
            "      ",
            "      ",
            " #### ",
            "##   #",
            "#     ",
            "#     ",
            "#     ",
            "##   #",
            " #### ",
        ],
        "d": [
            "     ##",
            "      #",
            "      #",
            " ### ##",
            "##  ###",
            "#     #",
            "#     #",
            "#     #",
            "##   ##",
            " #### #",
        ],
        "e": [
            "      ",
            "      ",
            "      ",
            " #### ",
            "##  ##",
            "#    #",
            "######",
            "#     ",
            "##   #",
            " #### ",
        ],
        "f": [
            "  ### ",
            " #   #",
            " #    ",
            "####  ",
            " #    ",
            " #    ",
            " #    ",
            " #    ",
            " #    ",
            "###   ",
        ],
        "g": [
            "       ",
            "       ",
            "       ",
            " #### #",
            "##  ## ",
            "#    # ",
            "#    # ",
            "##  ## ",
            " ##### ",
            "     # ",
            " #   # ",
            "  ###  ",
        ],
        "h": [
            "##     ",
            " #     ",
            " #     ",
            " # ### ",
            " ##  ##",
            " #    #",
            " #    #",
            " #    #",
            " #    #",
            "###  ##",
        ],
        "i": [
            " # ",
            "###",
            "   ",
            "## ",
            " # ",
            " # ",
            " # ",
            " # ",
            " # ",
            "###",
        ],
        "j": [
            "  # ",
            " ###",
            "    ",
            "  ##",
            "   #",
            "   #",
            "   #",
            "   #",
            "   #",
            "   #",
            "#  #",
            " ## ",
        ],
        "k": [
            "##    ",
            " #    ",
            " #    ",
            " #  ##",
            " # #  ",
            " ##   ",
            " ###  ",
            " #  # ",
            " #   #",
            "### ##",
        ],
        "l": [
            "## ",
            " # ",
            " # ",
            " # ",
            " # ",
            " # ",
            " # ",
            " # ",
            " # ",
            "###",
        ],
        "m": [
            "         ",
            "         ",
            "         ",
            "## ## ## ",
            " # # # # ",
            " # # # # ",
            " # # # # ",
            " # # # # ",
            " # # # # ",
            "## # # ##",
        ],
        "n": [
            "       ",
            "       ",
            "       ",
            "## ### ",
            " ##  ##",
            " #    #",
            " #    #",
            " #    #",
            " #    #",
            "###  ##",
        ],
        "o": [
            "      ",
            "      ",
            "      ",
            " #### ",
            "##  ##",
            "#    #",
            "#    #",
            "#    #",
            "##  ##",
            " #### ",
        ],
        "p": [
            "       ",
            "       ",
            "       ",
            "## ### ",
            " ##  ##",
            " #    #",
            " #    #",
            " ##  ##",
            " # ### ",
            " #     ",
            " #     ",
            "###    ",
        ],
        "q": [
            "       ",
            "       ",
            "       ",
            " ### ##",
            "##  ## ",
            "#    # ",
            "#    # ",
            "##  ## ",
            " ### # ",
            "     # ",
            "     # ",
            "    ###",
        ],
        "r": [
            "     ",
            "     ",
            "     ",
            "## ##",
            " ## #",
            " #   ",
            " #   ",
            " #   ",
            " #   ",
            "###  ",
        ],
        "s": [
            "      ",
            "      ",
            "      ",
            " #### ",
            "##   #",
            " ##   ",
            "  ### ",
            "    ##",
            "#   ##",
            " #### ",
        ],
        "t": [
            "  #  ",
            "  #  ",
            "  #  ",
            "#####",
            "  #  ",
            "  #  ",
            "  #  ",
            "  #  ",
            "  # #",
            "   ##",
        ],
        "u": [
            "       ",
            "       ",
            "       ",
            "##   ##",
            " #    #",
            " #    #",
            " #    #",
            " #    #",
            " ##  ##",
            "  ### #",
        ],
        "v": [
            "       ",
            "       ",
            "       ",
            "##   ##",
            " #   # ",
            " #   # ",
            "  # #  ",
            "  # #  ",
            "   #   ",
            "   #   ",
        ],
        "w": [
            "         ",
            "         ",
            "         ",
            "##     ##",
            " #  #  # ",
            " #  #  # ",
            "  # # #  ",
            "  # # #  ",
            "   # #   ",
            "   # #   ",
        ],
        "x": [
            "      ",
            "      ",
            "      ",
            "##  ##",
            " #  # ",
            "  ##  ",
            "  ##  ",
            " #  # ",
            "##  ##",
            "##  ##",
        ],
        "y": [
            "       ",
            "       ",
            "       ",
            "##   ##",
            " #   # ",
            " #   # ",
            "  # #  ",
            "   #   ",
            "   #   ",
            "  #    ",
            " #     ",
            "##     ",
        ],
        "z": [
            "      ",
            "      ",
            "      ",
            "######",
            "#   # ",
            "   #  ",
            "  #   ",
            " #    ",
            " #   #",
            "######",
        ],
        "0": [
            "  ####  ",
            " ##  ## ",
            " #   ## ",
            " #  # # ",
            " #  # # ",
            " # #  # ",
            " # #  # ",
            " ##   # ",
            " ##  ## ",
            "  ####  ",
        ],
        "1": [
            "   ##  ",
            "  ###  ",
            " # ##  ",
            "   ##  ",
            "   ##  ",
            "   ##  ",
            "   ##  ",
            "   ##  ",
            "   ##  ",
            " ######",
        ],
        "2": [
            "  #### ",
            " ##  ##",
            " #   ##",
            "     ##",
            "    ## ",
            "   ##  ",
            "  ##   ",
            " ##    ",
            " ##   #",
            "#######",
        ],
        "3": [
            " ##### ",
            "##   ##",
            "     ##",
            "    ## ",
            "  ###  ",
            "    ## ",
            "     ##",
            "     ##",
            "##   ##",
            " ##### ",
        ],
        "4": [
            "    ## ",
            "   ### ",
            "  # ## ",
            " #  ## ",
            "#   ## ",
            "#######",
            "    ## ",
            "    ## ",
            "    ## ",
            "   ####",
        ],
        "5": [
            "#######",
            "##     ",
            "##     ",
            "#####  ",
            "    ## ",
            "     ##",
            "     ##",
            "     ##",
            "##  ## ",
            " ####  ",
        ],
        "6": [
            "  #### ",
            " ##   #",
            "##     ",
            "##     ",
            "###### ",
            "##   ##",
            "##   ##",
            "##   ##",
            " ##  ##",
            "  #### ",
        ],
        "7": [
            "#######",
            "#    ##",
            "    ## ",
            "    #  ",
            "   ##  ",
            "   #   ",
            "  ##   ",
            "  ##   ",
            "  ##   ",
            "  ##   ",
        ],
        "8": [
            "  #### ",
            " ##  ##",
            " ##  ##",
            "  #### ",
            "  #### ",
            " ##  ##",
            " ##  ##",
            " ##  ##",
            " ##  ##",
            "  #### ",
        ],
        "9": [
            "  #### ",
            " ##  ##",
            " ##  ##",
            " ##  ##",
            "  #####",
            "     ##",
            "     ##",
            " #   ##",
            " ## ## ",
            "  ###  ",
        ],
        " ": ["    "],
        "!": ["##", "##", "##", "##", "##", "##", "##", "  ", "##", "##"],
        '"': ["## ##", "## ##", " #  #", "     ", "     ", "     ", "     ", "     ", "     ", "     "],
        "#": ["  # #  ", "  # #  ", "#######", "  # #  ", "  # #  ", "#######", "  # #  ", "  # #  ", "       ", "       "],
        "$": ["   #   ", " ##### ", "## # ##", "## #   ", " ##### ", "   # ##", "## # ##", " ##### ", "   #   ", "       "],
        "%": ["##   ##", "##  ## ", "    #  ", "   #   ", "  #    ", " #   ##", "#    ##", "       ", "       ", "       "],
        "&": ["  ###  ", " ## ## ", " ## ## ", "  ###  ", " ### # ", "##  ## ", "##  ## ", "##  ## ", " ### ##", "       "],
        "'": ["##", "##", "# ", "  ", "  ", "  ", "  ", "  ", "  ", "  "],
        "(": ["  ##", " ## ", "##  ", "##  ", "##  ", "##  ", "##  ", "##  ", " ## ", "  ##"],
        ")": ["##  ", " ## ", "  ##", "  ##", "  ##", "  ##", "  ##", "  ##", " ## ", "##  "],
        "*": ["       ", "  # #  ", " ##### ", "#######", " ##### ", "  # #  ", "       ", "       ", "       ", "       "],
        "+": ["       ", "       ", "   #   ", "   #   ", "#######", "   #   ", "   #   ", "       ", "       ", "       "],
        ",": ["   ", "   ", "   ", "   ", "   ", "   ", "   ", " ##", " ##", " # ", "#  "],
        "-": ["      ", "      ", "      ", "      ", "######", "      ", "      ", "      ", "      ", "      "],
        # the true minus sign, as wide and as high as the bar of "+" (spell level tooltips)
        "\u2212": ["       ", "       ", "       ", "       ", "#######", "       ", "       ", "       ", "       ", "       "],
        ".": ["  ", "  ", "  ", "  ", "  ", "  ", "  ", "  ", "##", "##"],
        "/": ["     ##", "    ## ", "    #  ", "   ##  ", "   #   ", "  ##   ", "  #    ", " ##    ", " #     ", "##     "],
        ":": ["  ", "  ", "  ", "##", "##", "  ", "  ", "##", "##", "  "],
        ";": ["   ", "   ", "   ", " ##", " ##", "   ", "   ", " ##", " ##", " # ", "#  "],
        "<": ["    ##", "   ## ", "  ##  ", " ##   ", "##    ", " ##   ", "  ##  ", "   ## ", "    ##", "      "],
        "=": ["      ", "      ", "      ", "######", "      ", "      ", "######", "      ", "      ", "      "],
        ">": ["##    ", " ##   ", "  ##  ", "   ## ", "    ##", "   ## ", "  ##  ", " ##   ", "##    ", "      "],
        "?": [" #### ", "##  ##", "    ##", "   ## ", "  ##  ", "  ##  ", "      ", "      ", "  ##  ", "  ##  "],
        "@": ["  ##### ", " ##   ##", "##  ####", "## ## ##", "## ## ##", "## #####", "##      ", " ##    #", "  ##### ", "        "],
        "[": ["###", "## ", "## ", "## ", "## ", "## ", "## ", "## ", "## ", "###"],
        "\\": ["##     ", " #     ", " ##    ", "  #    ", "  ##   ", "   #   ", "   ##  ", "    #  ", "    ## ", "     ##"],
        "]": ["###", " ##", " ##", " ##", " ##", " ##", " ##", " ##", " ##", "###"],
        "^": ["  #  ", " ### ", "## ##", "     ", "     ", "     ", "     ", "     ", "     ", "     "],
        "_": ["      ", "      ", "      ", "      ", "      ", "      ", "      ", "      ", "      ", "      ", "      ", "######"],
        "`": ["## ", " ##", "   ", "   ", "   ", "   ", "   ", "   ", "   ", "   "],
        "{": ["  ##", " ## ", " ## ", " ## ", "##  ", " ## ", " ## ", " ## ", " ## ", "  ##"],
        "|": ["##", "##", "##", "##", "##", "##", "##", "##", "##", "##"],
        "}": ["##  ", " ## ", " ## ", " ## ", "  ##", " ## ", " ## ", " ## ", " ## ", "##  "],
        "~": ["       ", "       ", " ## ## ", "## # ##", "       ", "       ", "       ", "       ", "       ", "       "],
    }
    out = {}
    for ch, rows in raw.items():
        w = len(rows[0])
        padded = [r.replace(" ", ".") for r in rows]
        while len(padded) < H:
            padded.append("." * w)
        out[ch] = padded
    return out, H, 11, 4


# =====================================================================
# 2. AETHERIC (26px tall royal blackletter display font, baseline y=20)
# =====================================================================
def build_aetheric():
    H_EM = 26

    def cv(w):
        return [bytearray(b"." * w) for _ in range(H_EM)]

    def p(c, x, y, val="#"):
        if 0 <= y < len(c) and 0 <= x < len(c[0]):
            c[y][x] = ord(val)

    def rect_c(c, x0, y0, x1, y1, val="#"):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                p(c, x, y, val)

    def stem(c, x, y0, y1, t=3):
        rect_c(c, x, y0, x + t - 1, y1)

    def stroke(c, x0, y0, x1, y1, t=1):
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(steps + 1):
            x = round(x0 + (x1 - x0) * i / steps)
            y = round(y0 + (y1 - y0) * i / steps)
            for dx in range(t):
                p(c, x + dx, y)

    def lozenge_top(c, x, y):
        p(c, x - 1, y + 1)
        rect_c(c, x, y, x + 2, y)
        rect_c(c, x + 1, y - 1, x + 2, y - 1)
        p(c, x + 3, y)

    def lozenge_foot(c, x, y):
        rect_c(c, x, y, x + 2, y)
        rect_c(c, x + 1, y + 1, x + 2, y + 1)
        p(c, x + 3, y)
        p(c, x + 4, y - 1)

    def crown_top(c, cx, y):
        p(c, cx, y - 2)
        p(c, cx, y - 1)
        rect_c(c, cx - 2, y, cx + 2, y)

    def spark(c, cx, cy):
        p(c, cx, cy - 2)
        p(c, cx, cy - 1)
        rect_c(c, cx - 2, cy, cx + 2, cy)
        p(c, cx, cy + 1)
        p(c, cx, cy + 2)

    G = {}

    def fin(ch, c):
        G[ch] = [bytes(r).decode() for r in c]

    # Lowercase
    c = cv(13)
    lozenge_top(c, 3, 9); stroke(c, 3, 9, 7, 7, 2); stroke(c, 7, 7, 10, 10, 2)
    stem(c, 8, 10, 19, 3); lozenge_foot(c, 8, 19)
    stroke(c, 8, 13, 2, 15, 2); stem(c, 1, 15, 19, 2); stroke(c, 2, 19, 6, 21, 2); stroke(c, 6, 21, 9, 18, 1)
    fin("a", c)

    c = cv(13)
    stem(c, 2, 3, 19, 3); stroke(c, 0, 5, 3, 2, 2); stroke(c, 5, 2, 7, 4, 1); lozenge_foot(c, 2, 19)
    stroke(c, 5, 10, 8, 8, 2); stroke(c, 8, 8, 11, 11, 2); stem(c, 9, 11, 18, 3)
    stroke(c, 9, 18, 6, 21, 2); stroke(c, 6, 21, 3, 19, 1)
    fin("b", c)

    c = cv(11)
    stem(c, 2, 10, 18, 3); stroke(c, 2, 10, 6, 7, 2); stroke(c, 6, 7, 10, 10, 1)
    stroke(c, 3, 19, 7, 21, 2); stroke(c, 7, 21, 10, 18, 1)
    fin("c", c)

    c = cv(13)
    stroke(c, 4, 2, 10, 6, 3); stroke(c, 3, 3, 6, 1, 1); stem(c, 8, 7, 19, 3); lozenge_foot(c, 8, 19)
    stem(c, 1, 11, 18, 3); stroke(c, 2, 10, 6, 7, 2); stroke(c, 6, 7, 9, 9, 1)
    stroke(c, 2, 19, 6, 21, 2); stroke(c, 6, 21, 9, 18, 1)
    fin("d", c)

    c = cv(12)
    stem(c, 1, 10, 18, 3); stroke(c, 2, 10, 6, 7, 2); stroke(c, 6, 7, 10, 10, 2)
    stem(c, 8, 10, 14, 2); stroke(c, 3, 14, 9, 14, 1)
    stroke(c, 2, 19, 6, 21, 2); stroke(c, 6, 21, 10, 18, 1)
    fin("e", c)

    c = cv(10)
    stem(c, 3, 4, 20, 3); stroke(c, 4, 4, 8, 1, 2); p(c, 9, 2); p(c, 8, 3)
    rect_c(c, 0, 9, 7, 10); stroke(c, 1, 21, 6, 19, 1)
    fin("f", c)

    c = cv(13)
    stem(c, 1, 10, 17, 3); stroke(c, 2, 10, 6, 7, 2); stroke(c, 6, 7, 10, 10, 2)
    stem(c, 8, 10, 21, 3); stroke(c, 2, 18, 8, 18, 1)
    stroke(c, 9, 21, 5, 25, 2); stroke(c, 5, 25, 1, 22, 1)
    fin("g", c)

    c = cv(13)
    stem(c, 1, 3, 19, 3); stroke(c, 0, 5, 3, 2, 2); lozenge_foot(c, 1, 19)
    stroke(c, 4, 10, 8, 8, 2); stroke(c, 8, 8, 11, 11, 2); stem(c, 9, 11, 20, 3); stroke(c, 10, 20, 7, 22, 1)
    fin("h", c)

    c = cv(7)
    spark(c, 3, 4); lozenge_top(c, 2, 9); stem(c, 2, 9, 19, 3); lozenge_foot(c, 2, 19)
    fin("i", c)

    c = cv(8)
    spark(c, 4, 4); lozenge_top(c, 3, 9); stem(c, 3, 9, 22, 3); stroke(c, 4, 22, 1, 25, 2)
    fin("j", c)

    c = cv(13)
    stem(c, 1, 3, 19, 3); stroke(c, 0, 5, 3, 2, 2); lozenge_foot(c, 1, 19)
    stroke(c, 4, 13, 10, 8, 2); stroke(c, 5, 12, 10, 19, 3); lozenge_foot(c, 9, 19)
    fin("k", c)

    c = cv(7)
    stem(c, 2, 2, 19, 3); stroke(c, 0, 4, 3, 1, 2); lozenge_foot(c, 2, 19)
    fin("l", c)

    c = cv(19)
    lozenge_top(c, 1, 9); stem(c, 1, 9, 19, 3); lozenge_foot(c, 1, 19)
    stroke(c, 4, 10, 7, 8, 2); stroke(c, 7, 8, 9, 10, 1); stem(c, 8, 10, 19, 3); lozenge_foot(c, 8, 19)
    stroke(c, 11, 10, 14, 8, 2); stroke(c, 14, 8, 16, 10, 1); stem(c, 15, 10, 19, 3); lozenge_foot(c, 15, 19)
    fin("m", c)

    c = cv(13)
    lozenge_top(c, 1, 9); stem(c, 1, 9, 19, 3); lozenge_foot(c, 1, 19)
    stroke(c, 4, 10, 7, 8, 2); stroke(c, 7, 8, 10, 10, 2); stem(c, 9, 10, 19, 3); lozenge_foot(c, 9, 19)
    fin("n", c)

    c = cv(13)
    stem(c, 1, 10, 18, 3); stem(c, 9, 10, 18, 3)
    stroke(c, 2, 10, 6, 7, 2); stroke(c, 6, 7, 10, 10, 2); stroke(c, 2, 18, 6, 21, 2); stroke(c, 6, 21, 10, 18, 1)
    fin("o", c)

    c = cv(13)
    lozenge_top(c, 1, 9); stem(c, 1, 9, 25, 3); rect_c(c, 0, 24, 5, 25)
    stroke(c, 4, 10, 8, 8, 2); stroke(c, 8, 8, 11, 11, 2); stem(c, 9, 11, 18, 3)
    stroke(c, 4, 19, 8, 21, 1); stroke(c, 8, 21, 10, 18, 1)
    fin("p", c)

    c = cv(13)
    stem(c, 1, 10, 18, 3); stroke(c, 2, 10, 6, 7, 2); stroke(c, 6, 7, 9, 10, 1)
    stem(c, 8, 9, 25, 3); stroke(c, 2, 19, 8, 20, 2); lozenge_foot(c, 8, 25)
    fin("q", c)

    c = cv(10)
    lozenge_top(c, 1, 9); stem(c, 1, 9, 19, 3); lozenge_foot(c, 1, 19)
    stroke(c, 4, 11, 7, 8, 2); stroke(c, 7, 8, 9, 9, 1); p(c, 9, 10)
    fin("r", c)

    c = cv(12)
    stroke(c, 2, 10, 6, 7, 2); stroke(c, 6, 7, 10, 9, 2); stem(c, 1, 10, 13, 2)
    stroke(c, 2, 13, 9, 16, 2); stem(c, 8, 16, 19, 3); stroke(c, 1, 19, 5, 21, 2); stroke(c, 5, 21, 9, 19, 1)
    fin("s", c)

    c = cv(10)
    stem(c, 3, 4, 19, 3); rect_c(c, 0, 9, 8, 10); stroke(c, 4, 19, 7, 21, 1); stroke(c, 7, 21, 9, 18, 1)
    fin("t", c)

    c = cv(13)
    lozenge_top(c, 1, 9); stem(c, 1, 9, 18, 3); lozenge_top(c, 9, 9); stem(c, 9, 9, 19, 3)
    stroke(c, 2, 19, 6, 21, 2); stroke(c, 6, 21, 9, 18, 1); lozenge_foot(c, 9, 19)
    fin("u", c)

    c = cv(13)
    lozenge_top(c, 1, 9); stem(c, 1, 9, 15, 3); lozenge_top(c, 9, 9); stem(c, 9, 9, 15, 3)
    stroke(c, 2, 15, 6, 21, 2); stroke(c, 10, 15, 6, 21, 2)
    fin("v", c)

    c = cv(18)
    lozenge_top(c, 1, 9); stem(c, 1, 9, 16, 3); stem(c, 8, 10, 17, 2); stem(c, 14, 9, 16, 3)
    stroke(c, 2, 17, 5, 21, 2); stroke(c, 5, 21, 8, 17, 1)
    stroke(c, 9, 17, 12, 21, 2); stroke(c, 12, 21, 15, 16, 1)
    fin("w", c)

    c = cv(12)
    stroke(c, 1, 9, 9, 19, 3); stroke(c, 10, 9, 1, 19, 2); lozenge_top(c, 1, 9); lozenge_foot(c, 8, 19)
    fin("x", c)

    c = cv(13)
    lozenge_top(c, 1, 9); stem(c, 1, 9, 16, 3); lozenge_top(c, 9, 9); stem(c, 9, 9, 21, 3)
    stroke(c, 2, 17, 8, 19, 2); stroke(c, 9, 21, 5, 25, 2); stroke(c, 5, 25, 1, 22, 1)
    fin("y", c)

    c = cv(12)
    rect_c(c, 1, 9, 10, 10); stroke(c, 9, 10, 1, 19, 3); rect_c(c, 1, 19, 10, 20); p(c, 0, 11); p(c, 11, 18)
    fin("z", c)

    # Capitals
    c = cv(18)
    crown_top(c, 9, 2); stroke(c, 8, 2, 2, 19, 3); stroke(c, 9, 2, 14, 19, 3)
    stroke(c, 5, 13, 13, 13, 2); p(c, 7, 15); p(c, 10, 15)
    lozenge_foot(c, 1, 19); lozenge_foot(c, 13, 19); stroke(c, 1, 12, 5, 5, 1)
    fin("A", c)

    c = cv(17)
    stem(c, 2, 2, 19, 3); stem(c, 7, 3, 19, 1); stroke(c, 0, 3, 11, 1, 2)
    stroke(c, 11, 2, 14, 6, 3); stroke(c, 14, 6, 10, 10, 2); rect_c(c, 4, 10, 11, 11)
    stroke(c, 11, 11, 15, 15, 3); stroke(c, 15, 15, 10, 20, 2); rect_c(c, 0, 19, 11, 20)
    fin("B", c)

    c = cv(16)
    stem(c, 2, 6, 16, 3); stem(c, 7, 5, 17, 1); stroke(c, 3, 6, 9, 2, 2); stroke(c, 9, 2, 14, 4, 2)
    stroke(c, 3, 16, 9, 20, 2); stroke(c, 9, 20, 14, 18, 2); spark(c, 13, 6)
    fin("C", c)

    c = cv(17)
    stem(c, 2, 2, 19, 3); stem(c, 7, 3, 19, 1); stroke(c, 0, 3, 11, 2, 2)
    stroke(c, 11, 2, 14, 6, 3); stem(c, 13, 6, 15, 3); stroke(c, 14, 15, 10, 20, 2); rect_c(c, 0, 19, 11, 20)
    fin("D", c)

    c = cv(16)
    stem(c, 2, 6, 16, 3); stem(c, 7, 5, 17, 1); stroke(c, 3, 6, 9, 2, 2); rect_c(c, 8, 2, 14, 3)
    rect_c(c, 4, 10, 11, 11); p(c, 11, 9); p(c, 11, 12); stroke(c, 3, 16, 9, 20, 2); rect_c(c, 8, 19, 14, 20)
    fin("E", c)

    c = cv(15)
    stem(c, 3, 2, 19, 3); stem(c, 8, 3, 10, 1); stroke(c, 0, 4, 6, 1, 2); rect_c(c, 5, 1, 13, 3)
    p(c, 13, 5); rect_c(c, 1, 10, 10, 11); lozenge_foot(c, 3, 19)
    fin("F", c)

    c = cv(17)
    stem(c, 2, 6, 16, 3); stroke(c, 3, 6, 9, 2, 2); stroke(c, 9, 2, 15, 4, 2)
    stroke(c, 3, 16, 9, 20, 2); stroke(c, 9, 20, 14, 18, 2); stem(c, 12, 11, 19, 3); rect_c(c, 9, 11, 15, 12)
    fin("G", c)

    c = cv(18)
    stem(c, 2, 2, 19, 3); stem(c, 12, 2, 19, 3); stroke(c, 0, 4, 3, 1, 2); stroke(c, 11, 3, 15, 1, 2)
    rect_c(c, 3, 10, 14, 11); crown_top(c, 8, 10); lozenge_foot(c, 2, 19); lozenge_foot(c, 12, 19)
    fin("H", c)

    c = cv(12)
    crown_top(c, 6, 2); rect_c(c, 2, 2, 10, 3); stem(c, 4, 3, 19, 3); stem(c, 8, 5, 17, 1)
    rect_c(c, 2, 19, 10, 20); p(c, 1, 4); p(c, 11, 18)
    fin("I", c)

    c = cv(14)
    rect_c(c, 5, 2, 13, 3); stem(c, 8, 3, 19, 3); stroke(c, 9, 19, 5, 23, 2); stroke(c, 5, 23, 1, 20, 2); p(c, 1, 18)
    fin("J", c)

    c = cv(17)
    stem(c, 2, 2, 19, 3); stroke(c, 0, 4, 3, 1, 2); lozenge_foot(c, 2, 19)
    stroke(c, 5, 11, 13, 2, 3); stroke(c, 6, 10, 13, 19, 3); lozenge_foot(c, 12, 19)
    fin("K", c)

    c = cv(15)
    stem(c, 2, 2, 19, 3); stroke(c, 0, 4, 3, 1, 2); rect_c(c, 1, 19, 13, 20); stem(c, 11, 15, 19, 2)
    fin("L", c)

    c = cv(22)
    stem(c, 2, 2, 19, 3); stem(c, 17, 2, 19, 3); stroke(c, 3, 3, 10, 13, 3); stroke(c, 18, 3, 10, 13, 2)
    crown_top(c, 11, 15); lozenge_foot(c, 2, 19); lozenge_foot(c, 17, 19); lozenge_top(c, 2, 2); lozenge_top(c, 17, 2)
    fin("M", c)

    c = cv(17)
    stem(c, 2, 2, 19, 3); stem(c, 12, 2, 19, 3); stroke(c, 3, 2, 12, 19, 3)
    lozenge_top(c, 2, 2); lozenge_top(c, 12, 2); lozenge_foot(c, 2, 19); lozenge_foot(c, 12, 19)
    fin("N", c)

    c = cv(17)
    stem(c, 2, 6, 16, 3); stem(c, 12, 6, 16, 3); stem(c, 6, 5, 17, 1); stem(c, 10, 5, 17, 1)
    stroke(c, 3, 6, 8, 2, 2); stroke(c, 8, 2, 13, 6, 2)
    stroke(c, 3, 16, 8, 20, 2); stroke(c, 8, 20, 13, 16, 2); crown_top(c, 8, 2)
    fin("O", c)

    c = cv(16)
    stem(c, 2, 2, 19, 3); stroke(c, 0, 4, 11, 1, 2); stroke(c, 11, 2, 14, 7, 3)
    stroke(c, 14, 7, 10, 12, 2); rect_c(c, 4, 11, 11, 12); lozenge_foot(c, 2, 19)
    fin("P", c)

    c = cv(17)
    stem(c, 2, 6, 16, 3); stem(c, 12, 6, 16, 3); stroke(c, 3, 6, 8, 2, 2); stroke(c, 8, 2, 13, 6, 2)
    stroke(c, 3, 16, 8, 20, 2); stroke(c, 8, 20, 13, 16, 2); stroke(c, 9, 15, 15, 23, 3)
    fin("Q", c)

    c = cv(17)
    stem(c, 2, 2, 19, 3); stroke(c, 0, 4, 11, 1, 2); stroke(c, 11, 2, 14, 7, 3)
    stroke(c, 14, 7, 10, 11, 2); rect_c(c, 4, 10, 11, 11); stroke(c, 7, 11, 14, 19, 3); lozenge_foot(c, 13, 19)
    fin("R", c)

    c = cv(16)
    crown_top(c, 9, 2); stroke(c, 4, 4, 10, 1, 2); stroke(c, 10, 1, 14, 4, 2)
    stem(c, 2, 4, 9, 3); stroke(c, 3, 9, 12, 13, 3); stem(c, 11, 13, 18, 3)
    stroke(c, 2, 18, 7, 21, 2); stroke(c, 7, 21, 12, 18, 2); p(c, 1, 16)
    fin("S", c)

    c = cv(19)
    crown_top(c, 9, 2); rect_c(c, 2, 2, 16, 4); stroke(c, 1, 4, 2, 7, 1); stroke(c, 17, 4, 16, 7, 1)
    stem(c, 8, 4, 19, 3); stem(c, 12, 6, 17, 1); lozenge_foot(c, 8, 19)
    fin("T", c)

    c = cv(17)
    lozenge_top(c, 2, 2); stem(c, 2, 2, 17, 3); lozenge_top(c, 12, 2); stem(c, 12, 2, 19, 3)
    stroke(c, 3, 17, 8, 20, 2); stroke(c, 8, 20, 12, 17, 2); lozenge_foot(c, 12, 19)
    fin("U", c)

    c = cv(17)
    lozenge_top(c, 2, 2); lozenge_top(c, 12, 2); stroke(c, 2, 2, 8, 20, 3); stroke(c, 13, 2, 8, 20, 2)
    fin("V", c)

    c = cv(23)
    lozenge_top(c, 2, 2); stem(c, 2, 2, 17, 3); stem(c, 10, 6, 18, 3); lozenge_top(c, 18, 2); stem(c, 18, 2, 17, 3)
    stroke(c, 3, 17, 7, 20, 2); stroke(c, 7, 20, 10, 17, 1)
    stroke(c, 11, 17, 15, 20, 2); stroke(c, 15, 20, 19, 17, 1)
    fin("W", c)

    c = cv(17)
    stroke(c, 2, 2, 13, 19, 3); stroke(c, 14, 2, 2, 19, 2); lozenge_top(c, 2, 2); lozenge_foot(c, 12, 19)
    fin("X", c)

    c = cv(16)
    stroke(c, 2, 2, 8, 12, 3); stroke(c, 13, 2, 8, 12, 2); stem(c, 7, 12, 20, 3); lozenge_foot(c, 7, 20)
    fin("Y", c)

    c = cv(16)
    rect_c(c, 2, 2, 13, 4); stroke(c, 12, 4, 2, 19, 3); rect_c(c, 2, 18, 13, 20); stroke(c, 5, 11, 11, 11, 1)
    fin("Z", c)

    # Digits (royal blackletter style)
    c = cv(14)
    stem(c, 1, 5, 16, 3); stem(c, 10, 5, 16, 3); stroke(c, 2, 5, 6, 2, 2); stroke(c, 6, 2, 11, 5, 2)
    stroke(c, 2, 16, 6, 20, 2); stroke(c, 6, 20, 11, 16, 2); stroke(c, 3, 15, 10, 6, 1)
    fin("0", c)

    c = cv(11)
    stem(c, 4, 2, 19, 3); stroke(c, 1, 6, 5, 2, 2); rect_c(c, 1, 19, 9, 20)
    fin("1", c)

    c = cv(14)
    stroke(c, 2, 5, 7, 2, 2); stroke(c, 7, 2, 11, 6, 2); stem(c, 9, 6, 10, 3)
    stroke(c, 10, 10, 2, 19, 3); rect_c(c, 1, 19, 12, 20)
    fin("2", c)

    c = cv(14)
    rect_c(c, 2, 2, 10, 4); stem(c, 9, 4, 9, 3); rect_c(c, 5, 10, 10, 11); stem(c, 9, 12, 18, 3); rect_c(c, 2, 19, 10, 20)
    fin("3", c)

    c = cv(15)
    stroke(c, 9, 2, 1, 13, 3); rect_c(c, 1, 13, 13, 14); stem(c, 8, 2, 19, 3); lozenge_foot(c, 8, 19)
    fin("4", c)

    c = cv(14)
    rect_c(c, 2, 2, 11, 4); stem(c, 2, 3, 10, 3); rect_c(c, 2, 10, 10, 11); stem(c, 9, 11, 18, 3); rect_c(c, 2, 19, 10, 20)
    fin("5", c)

    c = cv(14)
    stroke(c, 4, 5, 10, 2, 2); stem(c, 2, 5, 18, 3); rect_c(c, 3, 10, 10, 11); stem(c, 9, 11, 18, 3); rect_c(c, 3, 19, 10, 20)
    fin("6", c)

    c = cv(14)
    rect_c(c, 1, 2, 12, 4); stroke(c, 11, 4, 4, 20, 3); rect_c(c, 4, 11, 10, 12)
    fin("7", c)

    c = cv(14)
    rect_c(c, 3, 2, 10, 3); stem(c, 2, 4, 9, 3); stem(c, 9, 4, 9, 3); rect_c(c, 3, 10, 10, 11)
    stem(c, 2, 12, 18, 3); stem(c, 9, 12, 18, 3); rect_c(c, 3, 19, 10, 20)
    fin("8", c)

    c = cv(14)
    rect_c(c, 3, 2, 10, 3); stem(c, 2, 4, 10, 3); stem(c, 9, 4, 17, 3); rect_c(c, 3, 10, 10, 11); stroke(c, 10, 17, 4, 21, 2)
    fin("9", c)

    # Space & punctuation
    G[" "] = ["." * 7 for _ in range(H_EM)]
    c = cv(7); spark(c, 3, 19); fin(".", c)
    c = cv(7); spark(c, 3, 18); stroke(c, 3, 20, 1, 23, 2); fin(",", c)
    c = cv(7); stem(c, 2, 2, 14, 3); spark(c, 3, 19); fin("!", c)
    c = cv(12); stroke(c, 2, 5, 7, 2, 2); stroke(c, 7, 2, 10, 6, 2); stroke(c, 10, 6, 5, 13, 2); spark(c, 5, 19); fin("?", c)
    c = cv(7); spark(c, 3, 9); spark(c, 3, 18); fin(":", c)
    c = cv(7); spark(c, 3, 9); spark(c, 3, 18); stroke(c, 3, 20, 1, 23, 1); fin(";", c)
    c = cv(10); rect_c(c, 1, 11, 8, 12); fin("-", c)
    c = cv(10); rect_c(c, 1, 19, 8, 20); fin("_", c)
    c = cv(10); rect_c(c, 1, 9, 8, 10); rect_c(c, 1, 13, 8, 14); fin("=", c)
    c = cv(11); rect_c(c, 1, 11, 9, 12); stem(c, 4, 7, 16, 3); fin("+", c)
    c = cv(10); stroke(c, 8, 2, 1, 21, 2); fin("/", c)
    c = cv(10); stroke(c, 1, 2, 8, 21, 2); fin("\\", c)
    c = cv(8); stroke(c, 5, 2, 1, 8, 2); stem(c, 1, 8, 16, 2); stroke(c, 1, 16, 5, 22, 2); fin("(", c)
    c = cv(8); stroke(c, 1, 2, 5, 8, 2); stem(c, 4, 8, 16, 2); stroke(c, 5, 16, 1, 22, 2); fin(")", c)
    c = cv(8); rect_c(c, 1, 2, 6, 3); stem(c, 1, 2, 21, 2); rect_c(c, 1, 20, 6, 21); fin("[", c)
    c = cv(8); rect_c(c, 1, 2, 6, 3); stem(c, 5, 2, 21, 2); rect_c(c, 1, 20, 6, 21); fin("]", c)
    c = cv(5); stem(c, 1, 2, 6, 2); p(c, 0, 7); fin("'", c)
    c = cv(9); stem(c, 1, 2, 6, 2); stem(c, 5, 2, 6, 2); fin('"', c)
    c = cv(5); stem(c, 1, 2, 22, 2); fin("|", c)
    c = cv(9); spark(c, 4, 7); fin("*", c)
    c = cv(13); spark(c, 3, 6); stroke(c, 10, 4, 2, 19, 2); spark(c, 9, 17); fin("%", c)
    c = cv(14); stroke(c, 3, 18, 9, 4, 2); stroke(c, 9, 4, 4, 10, 2); stroke(c, 4, 10, 12, 19, 2); stroke(c, 12, 12, 3, 18, 2); fin("&", c)
    c = cv(13); stem(c, 3, 3, 19, 2); stem(c, 8, 3, 19, 2); rect_c(c, 1, 8, 11, 9); rect_c(c, 1, 14, 11, 15); fin("#", c)
    c = cv(12); stem(c, 5, 1, 21, 2); stroke(c, 2, 6, 9, 4, 2); stroke(c, 2, 10, 9, 14, 2); stroke(c, 2, 18, 9, 16, 2); fin("$", c)
    c = cv(10); stroke(c, 8, 5, 1, 12, 2); stroke(c, 1, 12, 8, 19, 2); fin("<", c)
    c = cv(10); stroke(c, 1, 5, 8, 12, 2); stroke(c, 8, 12, 1, 19, 2); fin(">", c)
    c = cv(9); stroke(c, 4, 2, 2, 8, 2); p(c, 1, 11); stroke(c, 2, 14, 4, 21, 2); fin("{", c)
    c = cv(9); stroke(c, 4, 2, 6, 8, 2); p(c, 7, 11); stroke(c, 6, 14, 4, 21, 2); fin("}", c)
    c = cv(10); stroke(c, 1, 7, 5, 2, 2); stroke(c, 5, 2, 8, 7, 2); fin("^", c)
    c = cv(11); stroke(c, 1, 12, 4, 9, 2); stroke(c, 4, 9, 7, 13, 2); stroke(c, 7, 13, 10, 10, 2); fin("~", c)
    c = cv(6); p(c, 1, 2); p(c, 2, 3); p(c, 3, 4); fin("`", c)
    c = cv(15); stem(c, 1, 6, 16, 2); stem(c, 12, 6, 14, 2); stroke(c, 2, 5, 7, 2, 2); stroke(c, 7, 2, 12, 5, 2)
    stroke(c, 2, 17, 7, 20, 2); stroke(c, 7, 20, 12, 18, 1); rect_c(c, 5, 8, 9, 14); fin("@", c)
    return G, H_EM, 20, 7


if __name__ == "__main__":
    os.makedirs(FONTS_DIR, exist_ok=True)
    hud_g, hud_h, hud_base, hud_sp = build_grimoire_sans()
    write_bmfont("grimoire_sans", hud_g, hud_h, hud_base, hud_sp, spacing=1)
    aet_g, aet_h, aet_base, aet_sp = build_aetheric()
    write_bmfont("aetheric", aet_g, aet_h, aet_base, aet_sp, spacing=1)
