"""Generates art/backgrounds/castle/hall.png (427x240, 10-color gothic great hall interior).

Original pixel art drawn directly at 1:1 game resolution with a repeating 4-bay pattern:
ashlar stone walls, pointed gothic arches, ribbed pillars, leaded-glass lancet windows,
tattered dark crimson banners, and small warm amber wall sconces.
Run from the project root: uv run --isolated --with pillow --with numpy python tools/make_castle_hall.py
"""

import math
import os
import random
import numpy as np
from PIL import Image

W, H = 427, 240
OUT_PATH = os.path.join("art", "backgrounds", "castle", "hall.png")

BAYER4 = (
    np.array(
        [
            [0, 8, 2, 10],
            [12, 4, 14, 6],
            [3, 11, 1, 9],
            [15, 7, 13, 5],
        ],
        dtype=np.float32,
    )
    / 16.0
    - 0.5
)


def draw_castle_interior() -> Image.Image:
    rng = random.Random(42)

    c_deep = (14, 13, 24)
    c_dark = (24, 22, 38)
    c_mid = (38, 35, 58)
    c_light = (54, 50, 78)
    c_hi = (74, 70, 102)
    c_win = (18, 22, 42)
    c_banner = (58, 24, 34)
    c_banner_dk = (34, 13, 22)
    c_gold = (148, 98, 42)
    c_flame = (218, 168, 84)

    im = Image.new("RGB", (W, H), c_dark)
    px = im.load()

    def put(x: int, y: int, c: tuple[int, int, int]) -> None:
        if 0 <= y < H:
            px[x % W, y] = c

    # Base ashlar stone wall
    brick_h = 8
    brick_w = 18
    for row in range(H // brick_h + 1):
        y0 = row * brick_h
        offset = 10 if (row % 2) else 0
        for col in range(-1, W // brick_w + 2):
            x0 = col * brick_w + offset
            shade = rng.choice([c_dark, c_mid, c_mid, c_mid, c_light if rng.random() < 0.14 else c_mid])
            for yy in range(y0 + 1, min(y0 + brick_h, H)):
                for xx in range(x0 + 1, x0 + brick_w):
                    if yy == y0 + 1 and shade != c_dark:
                        c = c_light if shade == c_mid else c_hi
                    elif yy == y0 + brick_h - 1 or xx == x0 + brick_w - 1:
                        c = c_dark
                    else:
                        c = shade
                    put(xx, yy, c)
            for xx in range(x0, x0 + brick_w + 1):
                put(xx, y0, c_deep)
            for yy in range(y0, min(y0 + brick_h, H)):
                put(x0, yy, c_deep)

    # Horizontal cornice / wainscot / plinth bands
    def molding_band(y_top: int, h: int) -> None:
        for dy in range(h):
            y = y_top + dy
            if dy == 0 or dy == h - 1:
                c = c_deep
            elif dy == 1:
                c = c_hi
            elif dy == h - 2:
                c = c_dark
            else:
                c = c_light
            for x in range(W):
                put(x, y, c)

    molding_band(24, 6)
    molding_band(172, 5)
    molding_band(226, 6)

    for x in range(0, W, 6):
        for dy in range(3):
            put(x, 30 + dy, c_deep)
            put(x + 1, 30 + dy, c_light)
            put(x + 2, 30 + dy, c_mid)
            put(x + 3, 30 + dy, c_dark)

    n_bays = 4
    bay_w = W / n_bays
    pillar_xs = [round(i * bay_w) for i in range(n_bays)]

    for i in range(n_bays):
        cx = round((i + 0.5) * bay_w)
        arch_half = 38
        spring_y = 92
        apex_y = 42
        base_y = 172

        for y in range(apex_y, base_y):
            if y < spring_y:
                t = (spring_y - y) / float(spring_y - apex_y)
                hw = int(round(arch_half * (1.0 - t ** 1.45)))
            else:
                hw = arch_half

            for dx in range(-hw, hw + 1):
                x = cx + dx
                edge = hw - abs(dx)
                if edge <= 1:
                    put(x, y, c_deep)
                elif edge <= 4:
                    put(x, y, c_light if dx < 0 else c_dark)
                elif edge <= 6:
                    put(x, y, c_mid)
                elif ((y // 8) + ((x + (y // 8) * 9) // 16)) % 2 == 0 and (
                    y % 8 == 0 or (x + (y // 8) * 9) % 16 == 0
                ):
                    put(x, y, c_deep)
                else:
                    put(x, y, c_dark)

        if i % 2 == 0:
            win_half = 12
            win_spring = 94
            win_apex = 58
            win_bot = 152
            for y in range(win_apex, win_bot):
                if y < win_spring:
                    t = (win_spring - y) / float(win_spring - win_apex)
                    hw = int(round(win_half * (1.0 - t ** 1.5)))
                else:
                    hw = win_half
                for dx in range(-hw, hw + 1):
                    x = cx + dx
                    edge = hw - abs(dx)
                    if edge <= 0:
                        put(x, y, c_hi if dx < 0 else c_mid)
                    elif edge == 1:
                        put(x, y, c_deep)
                    elif (x + y) % 8 == 0 or (x - y) % 8 == 0 or dx == 0:
                        put(x, y, c_deep)
                    else:
                        put(x, y, c_win if y < 120 else c_dark)
            for dx in range(-win_half - 3, win_half + 4):
                put(cx + dx, win_bot, c_hi)
                put(cx + dx, win_bot + 1, c_mid)
                put(cx + dx, win_bot + 2, c_deep)
        else:
            ban_half = 12
            ban_top = 80
            ban_bot = 158
            for dx in range(-ban_half - 4, ban_half + 5):
                put(cx + dx, ban_top - 1, c_hi)
                put(cx + dx, ban_top, c_deep)
            for y in range(ban_top + 1, ban_bot):
                for dx in range(-ban_half, ban_half + 1):
                    if y > ban_bot - 18 and abs(dx) < (y - (ban_bot - 18)) * 0.75:
                        continue
                    if abs(dx) == ban_half and rng.random() < 0.15:
                        continue
                    x = cx + dx
                    if abs(dx) == ban_half or y == ban_bot - 1:
                        put(x, y, c_deep)
                    elif abs(dx) == ban_half - 2:
                        put(x, y, c_gold)
                    elif dx > 2 or (y % 18 > 14):
                        put(x, y, c_banner_dk)
                    else:
                        put(x, y, c_banner)
            for dy in range(-8, 9):
                span = 8 - abs(dy)
                for dx in range(-span, span + 1):
                    if abs(dx) == span or abs(dx) == span - 1:
                        put(cx + dx, 112 + dy, c_gold)

    # Ribbed stone pillars and wall sconces
    for px_c in pillar_xs:
        p_half = 11
        for y in range(0, H):
            if 22 <= y < 34:
                hw = p_half + (3 if y < 29 else 1)
            elif 172 <= y < 180 or 224 <= y < H:
                hw = p_half + 3
            else:
                hw = p_half
            for dx in range(-hw, hw + 1):
                x = px_c + dx
                if abs(dx) == hw:
                    c = c_deep
                elif dx == -hw + 2 or dx == -hw + 3 or dx == -3:
                    c = c_hi
                elif dx < 2:
                    c = c_light
                elif dx < hw - 2:
                    c = c_mid
                else:
                    c = c_dark
                if y % 14 == 0:
                    c = c_deep
                put(x, y, c)

        sy = 122
        for dy in range(0, 9):
            put(px_c, sy + dy, c_deep)
        for dx in range(-4, 5):
            put(px_c + dx, sy, c_gold if abs(dx) < 3 else c_deep)
            put(px_c + dx, sy + 1, c_deep)
        for dy, dxs in [(-5, [0]), (-4, [0]), (-3, [-1, 0, 1]), (-2, [-1, 0, 1]), (-1, [-2, -1, 0, 1, 2])]:
            for dx in dxs:
                put(px_c + dx, sy + dy, c_flame if (dx == 0 and dy >= -3) else c_gold)
        for dy in range(-18, 18):
            for dx in range(-18, 18):
                dist = math.hypot(dx, dy)
                if 3 < dist < 16:
                    x = (px_c + dx) % W
                    y = sy - 2 + dy
                    if 0 <= y < H:
                        b = BAYER4[y % 4, x % 4] + 0.5
                        prob = (16.0 - dist) / 16.0 * 0.45
                        if b < prob and px[x, y] in (c_dark, c_mid):
                            px[x, y] = c_light if px[x, y] == c_mid else c_mid

    # Ceiling shadow along top
    for y in range(24):
        for x in range(W):
            b = BAYER4[y % 4, x % 4] + 0.5
            if y < 6 or (y < 18 and b < (18 - y) / 18.0):
                px[x, y] = c_deep if y < 8 else c_dark

    return im


def main() -> None:
    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    im = draw_castle_interior()
    im.save(OUT_PATH)
    print(f"wrote {OUT_PATH} ({im.size})")


if __name__ == "__main__":
    main()
