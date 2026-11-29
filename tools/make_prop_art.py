"""Draws four small pictures: the Glowcap mushroom, the epilogue's hammer, the magic mirror and the wand cursor. Never edit those PNGs by
hand: change this file and run it. After changing the wand, bake its turns again.

    python tools/make_prop_art.py                      # all of them
    python tools/make_prop_art.py mirror wand          # some
    godot --headless -s tools/bake_wand_cursor.gd      # after the wand
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

ART = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art")


def blank(w, h):
    return Image.new("RGBA", (w, h))


def outlined(im, color):
    """A dark line on every clear pixel that touches the picture."""
    px = np.array(im)
    solid = px[..., 3] > 0
    near = np.zeros_like(solid)
    near[1:, :] |= solid[:-1, :]
    near[:-1, :] |= solid[1:, :]
    near[:, 1:] |= solid[:, :-1]
    near[:, :-1] |= solid[:, 1:]
    px[near & ~solid] = (*color, 255)
    return Image.fromarray(px)


def glowcap():
    """26 x 25: three slender bell-shaped caps of different heights from one tuft, lit from underneath, shedding motes."""
    im = blank(26, 25)
    d = ImageDraw.Draw(im)
    stem, stem_dark = (168, 214, 204), (86, 138, 144)
    cap, cap_light, cap_dark = (38, 132, 134), (96, 206, 184), (22, 74, 96)
    glow = (212, 255, 214)

    def bell(foot, bend, top, half, high):
        x, y = top
        d.line([(foot, 23), (bend, 18), (x, y + high - 1)], fill=stem, width=2)
        d.line([(foot + 1, 23), (bend + 1, 18)], fill=stem_dark)
        d.polygon([(x - 1, y), (x + 1, y), (x + half - 1, y + 3), (x + half, y + high), (x - half, y + high), (x - half + 1, y + 3)], fill=cap)
        d.polygon([(x + 1, y + 1), (x + half - 1, y + 3), (x + half, y + high), (x + 1, y + high)], fill=cap_dark)
        d.line([(x - 1, y + 1), (x - half + 2, y + 3), (x - half + 1, y + high - 1)], fill=cap_light)
        d.line([(x - half + 1, y + high), (x + half - 1, y + high)], fill=glow)  # the lit gills
        for tooth in range(x - half, x + half + 1, 2):  # a scalloped rim
            d.point((tooth, y + high + 1), fill=cap_light)

    bell(12, 11, (12, 1), 6, 9)
    bell(11, 7, (5, 10), 4, 6)
    bell(14, 18, (20, 12), 4, 6)
    d.polygon([(7, 24), (9, 21), (11, 23), (13, 20), (15, 23), (17, 21), (19, 24)], fill=(34, 90, 76))  # the tuft it grows from
    im = outlined(im, (10, 30, 40))
    for at in ((3, 4), (22, 7), (20, 2), (2, 21)):
        im.putpixel(at, (*glow, 255))  # motes
    im.save(os.path.join(ART, "props", "glowcap.png"))


def hammer():
    """32 x 32: an iron hammer, head at the top left, its handle running down to the right and ending at (31, 29) (see epilogue.gd)."""
    im = blank(32, 32)
    u = (22 / 29.7, 20 / 29.7)  # along the handle, from the middle of the head (9, 9) to the grip (31, 29)
    n = (-u[1], u[0])

    def at(t, s):
        return (9 + u[0] * t + n[0] * s, 9 + u[1] * t + n[1] * s)

    d = ImageDraw.Draw(im)
    d.polygon([at(2, -2), at(29, -1.6), at(29, 1.6), at(2, 2)], fill=(150, 100, 62))
    d.line([at(2, 1.6), at(29, 1.4)], fill=(96, 58, 44))
    d.line([at(4, -1), at(20, -1)], fill=(190, 140, 88))
    for t in (21, 23.5, 26):  # the leather grip
        d.line([at(t, -2), at(t + 1, 2)], fill=(74, 40, 36), width=2)
    d.polygon([at(-4.5, -8), at(3.5, -8), at(3.5, 7), at(-4.5, 7)], fill=(146, 152, 170))  # the head
    d.polygon([at(0.5, -8), at(3.5, -8), at(3.5, 7), at(0.5, 7)], fill=(96, 100, 122))
    d.line([at(-3.5, -7), at(-3.5, 6)], fill=(222, 228, 240))
    d.polygon([at(-5.5, -9), at(4.5, -9), at(4.5, -7), at(-5.5, -7)], fill=(176, 182, 200))  # the striking face
    d.polygon([at(-3, 7), at(2, 7), at(1, 9), at(-2, 9)], fill=(96, 100, 122))  # the peen
    d.point(at(0, 0), fill=(60, 62, 80))  # the wedge
    outlined(im, (28, 18, 28)).save(os.path.join(ART, "props", "hammer.png"))


def mirror():
    """24 frames of 60 x 108 side by side (one art pixel to one world pixel): a pointed arch of black iron edged in beaded silver, thorns on its
    sides, a crescent at its peak and a drop below, with deep green glass in which mist rises and now and then a spark winks.
    scripts/screens/likeness_mark.gd cuts what it reflects to the same arch (GLASS there)."""
    w, h, count = 60, 108, 24
    iron, iron_light = (34, 32, 46, 255), (72, 68, 90, 255)
    silver, silver_mid, silver_dark = (214, 224, 236, 255), (156, 166, 188, 255), (92, 100, 124, 255)

    def arch(inset):
        """The outline of a pointed arch `inset` pixels inside the outer one: straight sides, and two curves, each struck from the far side."""
        left, right, base, spring = 6 + inset, 53 - inset, 95 - inset, 44
        span = right - left
        curve = []
        for i in range(25):
            x = left + span / 2.0 * i / 24
            curve.append((x, spring - math.sqrt(max(span ** 2 - (right - x) ** 2, 0.0)) * 0.78))
        return [(left, base)] + curve + [(left + right - x, y) for x, y in reversed(curve[:-1])] + [(right, base)]

    yy, xx = np.mgrid[0:h, 0:w]
    hole = blank(w, h)
    ImageDraw.Draw(hole).polygon(arch(7), fill=(255, 255, 255, 255))
    inside = np.array(hole)[..., 3] > 0
    strip = blank(w * count, h)
    for k in range(count):
        im = blank(w, h)
        d = ImageDraw.Draw(im)
        for side, x in ((-1, 6), (1, 53)):  # thorns
            for y in (54, 76):
                d.polygon([(x, y - 7), (x + side * 6, y - 8), (x + side * 2, y - 3), (x, y + 3)], fill=iron)
                d.line([(x, y - 6), (x + side * 5, y - 8)], fill=iron_light)
        d.polygon(arch(0), fill=iron)
        d.line(arch(1), fill=iron_light)
        d.polygon(arch(3), fill=silver_dark)
        d.polygon(arch(4), fill=silver_mid)
        d.line(arch(4)[:27], fill=silver)
        d.polygon(arch(6), fill=iron)
        for i, (x, y) in enumerate(arch(2)[1:-1]):
            if i % 4 == 0:
                d.point((x, y), fill=silver)  # beads along the iron
        glass = np.array(im)
        glass[inside] = (18, 66, 72, 255)
        turn = math.tau * k / count
        for base, wide, colour, soft in ((24.0, 6.0, (38, 116, 110), (27, 90, 92)), (60.0, 4.0, (31, 96, 96), (23, 80, 84))):  # mist, rising
            level = (base - k * 3) % 72 + 18 + 4.5 * np.sin(xx * 0.23 + turn) + 1.5 * np.sin(xx * 0.61 - turn * 2)
            off = np.abs(yy - level)
            glass[inside & (off < wide + 2.5)] = (*soft, 255)
            glass[inside & (off < wide * 0.6)] = (*colour, 255)
        shine = inside & (np.abs(xx + yy * 0.5 - 44) < 1.0) & (yy > 40) & (yy < 62)  # a still shine near the top
        glass[shine] = (92, 164, 156, 255)
        im = Image.fromarray(glass)
        d = ImageDraw.Draw(im)
        d.line(arch(7), fill=(10, 30, 36, 255))
        for x, y, when in ((22, 46, 4), (37, 66, 12), (25, 79, 19)):  # a spark that winks
            near = abs(k - when)
            if near < 3:
                long = 5 - near * 2
                d.line([(x - long, y), (x + long, y)], fill=(120, 220, 200, 255))
                d.line([(x, y - long), (x, y + long)], fill=(120, 220, 200, 255))
                d.rectangle([x - (near == 0), y - (near == 0), x + (near == 0), y + (near == 0)], fill=(214, 255, 238, 255))
        peak = int(min(y for _, y in arch(0)))
        d.line([(29, peak - 6), (29, peak + 1)], fill=silver_dark, width=2)
        moon = blank(w, h)
        m = ImageDraw.Draw(moon)
        m.ellipse([19, peak - 22, 40, peak - 4], fill=silver_mid)
        m.ellipse([20, peak - 28, 39, peak - 9], fill=(0, 0, 0, 0))  # bitten out of the top: a crescent, horns up
        im.alpha_composite(moon)
        d.arc([20, peak - 21, 39, peak - 5], 40, 140, fill=silver)
        d.polygon([(25, 96), (34, 96), (31, 104), (29, 107), (28, 104)], fill=silver_dark)  # the drop
        d.line([(27, 98), (29, 104)], fill=silver)
        d.rectangle([26, 94, 33, 96], fill=silver_mid)
        strip.paste(im, (k * w, 0))
    strip.save(os.path.join(ART, "props", "magic_mirror.png"))


def wand():
    """18 x 76, as the cursor shows it: a twisted root of dark wood holding a pale crystal in its claws, wrapped in hide where the hand goes. The crystal is in
    the top thirteen rows, in colors scripts/ui/wand_cursor.gd recolors to the school being cast (white, a mid tone and a reddish shade); everything else up
    there is too dark to be recolored."""
    white, mid, shade = (255, 255, 255, 255), (196, 204, 232, 255), (150, 114, 106, 255)
    claw, claw_light = (66, 40, 34, 255), (88, 56, 42, 255)
    wood, wood_light, wood_dark = (96, 62, 44, 255), (138, 98, 66, 255), (56, 34, 32, 255)
    hide, hide_light, hide_dark = (110, 46, 52, 255), (156, 74, 70, 255), (66, 28, 36, 255)
    w, h = 18, 76
    im = blank(w, h)
    d = ImageDraw.Draw(im)
    # the shaft: a root that winds, two strands of it, thinning to its foot
    for y in range(15, h - 1):
        center = 8.5 + 1.2 * math.sin(y * 0.21) + 0.5 * math.sin(y * 0.55)
        half = 2.6 - 1.4 * (y - 15) / (h - 16)
        left, right = int(round(center - half)), int(round(center + half))
        for x in range(left, right + 1):
            twist = (x - center) * 1.5 + y * 0.9
            color = wood_light if x == left or math.sin(twist) > 0.75 else wood_dark if x == right or math.sin(twist) < -0.7 else wood
            im.putpixel((x, y), color)
    for y, side in ((27, -1), (36, 1), (66, -1)):  # knots
        center = int(round(8.5 + 1.2 * math.sin(y * 0.21) + 0.5 * math.sin(y * 0.55)))
        d.ellipse([center + side * 2 - 1, y - 1, center + side * 2 + 1, y + 2], fill=wood_dark)
        im.putpixel((center + side * 2, y), wood_light)
    for y in range(44, 59):  # the hide wound where the hand goes
        center = 8.5 + 1.2 * math.sin(y * 0.21) + 0.5 * math.sin(y * 0.55)
        for x in range(int(round(center - 3)), int(round(center + 3)) + 1):
            band = (y * 2 + int(x)) % 7
            im.putpixel((x, y), hide_light if band == 0 or x == int(round(center - 3)) else hide_dark if band == 4 or x == int(round(center + 3)) else hide)
    for y in (43, 59):
        center = int(round(8.5 + 1.2 * math.sin(y * 0.21) + 0.5 * math.sin(y * 0.55)))
        d.line([(center - 3, y), (center + 3, y)], fill=claw_light)
    # the crystal: a long point with facets
    d.polygon([(8, 1), (9, 1), (13, 7), (11, 13), (6, 13), (4, 7)], fill=mid)
    d.polygon([(8, 1), (4, 7), (6, 13), (8, 13), (7, 7)], fill=white)
    d.polygon([(10, 4), (13, 7), (11, 13), (10, 13), (11, 7)], fill=shade)
    d.line([(8, 2), (9, 7), (8, 12)], fill=white)
    d.point((6, 7), fill=mid)
    # the claws that hold it, and the knot of root under it
    for points in (((6, 17), (3, 13), (3, 9), (5, 7)), ((11, 17), (14, 13), (14, 9), (12, 7)), ((9, 17), (9, 13), (10, 11))):
        d.line(list(points), fill=claw, width=2)
        d.line(list(points[1:]), fill=claw_light, width=1)
    d.ellipse([5, 13, 12, 18], fill=claw)
    d.line([(6, 14), (10, 14)], fill=claw_light)
    outlined(im, (0, 0, 0)).save(os.path.join(ART, "ui", "wand_cursor.png"))


JOBS = {"glowcap": glowcap, "hammer": hammer, "mirror": mirror, "wand": wand}

if __name__ == "__main__":
    for name in (sys.argv[1:] or list(JOBS)):
        JOBS[name]()
        print("drew", name)
