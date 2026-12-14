"""Draws the familiars: the small elemental spirits that follow a wizard. Our own work, drawn pixel by pixel,
one art pixel to a world pixel, facing right like the wizard. One for each school. Only fire's salamander and the corpse candle give off light.
The light round it is not in the picture: the mockup (and later the game) lays a soft glow under it.

    uv run --isolated --with pillow python tools/make_familiar_art.py

Writes art/familiars/<school>_<spirit>.png, each a strip of FRAMES frames.
"""
import math
import os

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "familiars")
FRAMES = 8
W, H = 48, 40
# cool to hot
DEEP, RED, ORANGE, AMBER, YELLOW, WHITE = [(110, 22, 20, 255), (178, 44, 18, 255), (236, 92, 22, 255),
    (255, 150, 36, 255), (255, 204, 84, 255), (255, 244, 200, 255)]
CHAR = (58, 30, 32, 255)  # the eye


def wave(t, k=1.0, shift=0.0):
    """A loop over the FRAMES frames: -1..1, k whole turns to a loop."""
    return math.sin(math.tau * (t / FRAMES * k + shift))


def tongue(d, root, tip, width, bend, color):
    """One lick of flame: wide at its root, curving to a point at its tip."""
    (x0, y0), (x1, y1) = root, tip
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / length, dx / length
    left, right = [], []
    for i in range(9):
        u = i / 8.0
        curl = bend * math.sin(u * math.pi)
        x, y = x0 + dx * u + nx * curl, y0 + dy * u + ny * curl
        half = width * 0.5 * (1.0 - u) ** 0.85
        left.append((x + nx * half, y + ny * half))
        right.append((x - nx * half, y - ny * half))
    d.polygon(left + right[::-1], fill=color)


def salamander(t):
    """Scurries and slithers: a small salamander whose whole body glows like a live coal, with a few flames on its back."""
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    base = H - 9
    spine = []
    for i in range(33):  # 0 is the tail's tip, 32 the neck
        u = i / 32.0
        x = 3 + 35 * u
        sway = 2.6 * (1.0 - u * 0.7) * math.sin(math.tau * (u * 1.3 - t / FRAMES))
        rise = -8.0 * max(0.0, (0.3 - u) / 0.3)  # the tail's tip curls up
        spine.append((x, base + sway + rise, 0.5 + 2.3 * math.sin(math.pi * min(1.0, u * 0.62 + 0.04))))

    def leg(i, phase, color, out):
        """A lizard's sprawled leg: out from the body to an elbow, then down to a splayed foot."""
        x, y, r = spine[i]
        swing = wave(t, 1, phase)
        lift = max(0.0, wave(t, 1, phase + 0.25))
        foot = (x + out * 3 + 4 * swing, H - 2 - 3 * lift)
        elbow = (x + out * 5 + 2 * swing, y + 1)
        d.line([(x, y + 1), elbow], fill=color, width=2)
        d.line([elbow, foot], fill=color, width=2)
        d.line([foot, (foot[0] + 3, foot[1])], fill=color)

    leg(13, 0.5, RED, -1)
    leg(27, 0.0, RED, 1)
    for k, i in enumerate((11, 18, 25)):  # the ridge of flames, behind the back
        x, y, r = spine[i]
        for color, grow, width in ((RED, 1.0, 5), (ORANGE, 0.7, 4), (YELLOW, 0.4, 2)):
            tip = (x - 6 * grow + wave(t, 1, k * 0.21), y - r - (5 + 3 * wave(t, 2, k * 0.21)) * grow)
            tongue(d, (x, y - r + 1), tip, width, 1.5 * wave(t, 1, k * 0.21 + 0.3), color)
    for x, y, r in spine:
        d.ellipse((x - r, y - r, x + r, y + r), fill=ORANGE)
    for i, (x, y, r) in enumerate(spine):  # hottest along the middle
        if i > 6:
            d.line([(x, y), (x + 1, y)], fill=YELLOW if 14 < i < 30 else AMBER)
    hx, hy, _ = spine[-1]
    d.polygon([(hx - 2, hy - 4), (hx + 3, hy - 5), (hx + 8, hy - 2), (hx + 8, hy), (hx + 3, hy + 2),
        (hx - 2, hy + 2)], fill=ORANGE)
    d.line([(hx - 1, hy - 1), (hx + 6, hy - 1)], fill=AMBER)
    d.line([(hx + 2, hy + 1), (hx + 7, hy)], fill=DEEP)
    d.rectangle((hx + 2, hy - 4, hx + 4, hy - 2), fill=CHAR)
    d.point((hx + 3, hy - 3), fill=WHITE)
    leg(15, 0.0, AMBER, -1)
    leg(30, 0.5, AMBER, 1)
    return img


def rim(img, body, edge):
    """Lights the upper and leading edge of everything drawn in `body`, so it reads against the night."""
    src = img.copy()
    for y in range(img.height):
        for x in range(img.width):
            if src.getpixel((x, y)) != body:
                continue
            above = y == 0 or src.getpixel((x, y - 1))[3] == 0
            ahead = x == img.width - 1 or src.getpixel((x + 1, y))[3] == 0
            if above or ahead:
                img.putpixel((x, y), edge)


def canvas():
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def undine(t):
    """Glides: a small mermaid riding her own wave, the crest curling behind her."""
    deep, mid, light, foam = (34, 74, 138, 255), (58, 130, 200, 255), (127, 216, 255, 255), (226, 248, 255, 255)
    img, d = canvas()
    bob = round(1.5 * wave(t))
    cx, cy = 29, 17 + bob
    flick = wave(t)
    tongue(d, (cx - 2, cy - 7), (cx - 17, cy - 4 + 2 * wave(t, 1, 0.3)), 8, 4.0 + flick, deep)  # hair
    # the tail: down from the waist, back along the wave, its fluke lifted
    hip, bend, end = (cx - 1, cy + 5), (cx - 8, cy + 11), (cx - 15, cy + 8 + flick)
    d.line([hip, bend], fill=mid, width=5)
    d.line([bend, end], fill=mid, width=3)
    for dx, dy in ((-6, -6), (-7, 2)):
        tongue(d, end, (end[0] + dx, end[1] + dy + flick), 6, 1.0, light)
    d.line([(cx - 2, cy + 7), (cx - 8, cy + 11), (cx - 13, cy + 10 + flick)], fill=light)
    d.polygon([(cx - 3, cy - 1), (cx + 2, cy - 1), (cx + 2, cy + 6), (cx - 3, cy + 7)], fill=light)  # body
    d.line([(cx + 1, cy + 1), (cx + 5, cy + 4), (cx + 9, cy + 2 + wave(t))], fill=light)  # arm
    d.ellipse((cx - 4, cy - 10, cx + 5, cy - 1), fill=light)  # head
    d.polygon([(cx - 4, cy - 4), (cx - 3, cy - 10), (cx + 2, cy - 11), (cx + 5, cy - 8), (cx, cy - 7)], fill=deep)
    d.rectangle((cx + 2, cy - 6, cx + 3, cy - 4), fill=deep)  # a big eye with a glint
    d.point((cx + 3, cy - 6), fill=foam)
    # the wave under her: a swell that rises to a lip in front and trails off behind
    top = []
    for x in range(8, 43, 2):
        u = (x - 8) / 34.0
        swell = 9.0 * math.sin(math.pi * min(1.0, u * 0.82)) ** 1.5
        ripple = 1.2 * math.sin(math.tau * (u * 2.0 + t / FRAMES))
        top.append((x, H - 3 - max(0.0, swell + ripple)))
    d.polygon(top + [(44, H - 6), (41, H - 1), (5, H - 1)], fill=deep)
    d.polygon([(x, y + 3) for x, y in top[2:-1]] + [(38, H - 1), (14, H - 1)], fill=mid)
    d.line(top[3:], fill=light)
    tongue(d, (top[-3][0], top[-3][1] + 1), (44, H - 7 + wave(t)), 4, -3.0, light)  # the curling lip
    d.line([(top[-5][0], top[-5][1]), (top[-3][0], top[-3][1])], fill=foam)
    for k in range(4):  # foam running back
        u = (t / FRAMES + k / 4.0) % 1.0
        x = 40 - 34 * u
        d.line([(x, H - 1), (x + 2, H - 1)], fill=foam)
        img.putpixel((int(42 - 10 * u), int(H - 14 - 3 * math.sin(math.pi * u) + 3 * k % 5)), foam)
    return img


def sylph(t):
    """Floats: a slight winged figure of air, trailing off into wind."""
    dim, mid, pale, white = (84, 104, 140, 255), (142, 166, 196, 255), (216, 228, 238, 255), (250, 253, 255, 255)
    img, d = canvas()
    bob = round(2.0 * wave(t))
    cx, cy = 28, 19 + bob
    beat = 0.5 + 0.5 * wave(t, 2)

    def wing(angle, length, fill, edge):
        """An insect's wing: a long rounded blade from the shoulder, with a lit leading edge and a vein."""
        ux, uy = math.cos(angle), math.sin(angle)
        nx, ny = -uy, ux
        root = (cx - 1, cy)
        points = [(root[0] + ux * length * a + nx * length * w, root[1] + uy * length * a + ny * length * w)
            for a, w in ((0.0, 0.0), (0.35, 0.13), (0.72, 0.22), (0.96, 0.14), (1.0, 0.02), (0.82, -0.08),
                (0.45, -0.09))]
        d.polygon(points, fill=fill)
        d.line(points[:5], fill=edge)
        d.line([root, (root[0] + ux * length * 0.75, root[1] + uy * length * 0.75)], fill=edge)

    wing(math.radians(-112 - 16 * beat), 17, dim, mid)  # the upper pair, raised and beating
    wing(math.radians(-158 - 14 * beat), 18, mid, pale)
    tongue(d, (cx - 1, cy + 6), (cx - 10 + wave(t), cy + 17 + wave(t, 1, 0.3)), 5, 3.0 + wave(t), mid)
    tongue(d, (cx, cy + 6), (cx - 6 + wave(t, 1, 0.4), cy + 18), 4, 2.0 - wave(t), pale)  # legs, thinning to wind
    d.polygon([(cx - 2, cy - 2), (cx + 2, cy - 1), (cx + 1, cy + 3), (cx + 2, cy + 7), (cx - 3, cy + 7),
        (cx - 1, cy + 3)], fill=pale)
    d.line([(cx + 1, cy), (cx + 4, cy + 4), (cx + 8, cy + 2 + wave(t))], fill=white)
    d.ellipse((cx - 1, cy - 8, cx + 4, cy - 3), fill=white)
    tongue(d, (cx + 1, cy - 7), (cx - 6, cy - 4 + wave(t, 1, 0.2)), 3, -1.5, pale)  # hair
    d.point((cx + 3, cy - 5), fill=dim)
    return img


def gnome(t):
    """Waddles: a round little old one of the earth, with a big nose, a white beard and a tall soft hood."""
    dark, coat, lit = (78, 50, 34, 255), (136, 92, 52, 255), (184, 134, 74, 255)
    skin, beard, beard_dim = (214, 156, 112, 255), (226, 220, 200, 255), (168, 160, 144, 255)
    img, d = canvas()
    roll = wave(t)
    base = H - 2
    bob = -round(abs(roll))
    cx = 24 + round(roll)
    for side in (-1, 1):
        lift = max(0.0, roll * side) * 3
        d.rectangle((23 + side * 4, base - 2 - lift, 26 + side * 4, base - lift), fill=dark)
    d.ellipse((cx - 8, base - 14 + bob, cx + 8, base - 2 + bob), fill=coat)
    d.polygon([(cx - 8, base - 14 + bob), (cx - 9 - roll, base - 27 + bob), (cx - 1, base - 23 + bob),
        (cx + 8, base - 16 + bob), (cx + 8, base - 13 + bob), (cx - 8, base - 9 + bob)], fill=dark)  # hood
    d.rectangle((cx - 1, base - 16 + bob, cx + 7, base - 11 + bob), fill=skin)
    d.rectangle((cx + 2, base - 15 + bob, cx + 3, base - 14 + bob), fill=(40, 24, 20, 255))
    d.ellipse((cx + 5, base - 14 + bob, cx + 10, base - 10 + bob), fill=(232, 176, 128, 255))  # nose
    d.polygon([(cx - 2, base - 12 + bob), (cx + 7, base - 10 + bob), (cx + 6 + roll, base - 4 + bob),
        (cx + 2 + roll, base - 1 + bob), (cx - 1, base - 6 + bob)], fill=beard)
    d.line([(cx + 2, base - 9 + bob), (cx + 2 + roll, base - 3 + bob)], fill=beard_dim)
    rim(img, coat, lit)
    rim(img, dark, coat)
    return img


def mandrake(t):
    """Hops: a forked root with a crown of leaves."""
    dark, root, lit = (122, 90, 54, 255), (176, 138, 82, 255), (218, 186, 122, 255)
    leaf, leaf_lit, hole = (58, 134, 62, 255), (111, 207, 106, 255), (40, 24, 20, 255)
    img, d = canvas()
    u = t / FRAMES
    air = max(0.0, math.sin(math.tau * u))  # up for half the loop, gathered on the ground for the other
    squat = max(0.0, -math.sin(math.tau * u))
    cx, base = 24, H - 2 - round(8 * air)
    top = base - 19 + round(3 * squat)
    for k, (tx, ty) in enumerate(((-10, -7), (-5, -11), (2, -12), (8, -8))):  # leaves, trailing as it rises
        tip = (cx + tx - 2 * air, top + ty + 5 * air - 2 * squat)
        tongue(d, (cx, top + 2), tip, 5, 2.0 if tx < 0 else -2.0, leaf)
        d.line([(cx, top + 1), ((cx + tip[0]) / 2, (top + tip[1]) / 2)], fill=leaf_lit)
    wide = 6 + round(1.5 * squat)
    d.ellipse((cx - wide, top, cx + wide, base - 6), fill=root)
    tuck = 3 * air
    tongue(d, (cx - 3, base - 9), (cx - 8 - squat * 2, base - tuck), 6, 2.0, root)  # the two legs of the fork
    tongue(d, (cx + 3, base - 9), (cx + 7 + squat * 2, base - tuck * 0.5), 6, -2.0, root)
    d.line([(cx - wide + 1, top + 6), (cx - wide - 4, top + 9 - 6 * air)], fill=dark, width=2)  # rootlet arms
    d.line([(cx + wide - 1, top + 7), (cx + wide + 4, top + 10 - 7 * air)], fill=dark, width=2)
    d.line([(cx - 4, top + 11), (cx - 1, top + 11)], fill=dark)  # creases in the root
    d.line([(cx - 2, base - 7), (cx + 1, base - 8)], fill=dark)
    d.rectangle((cx, top + 4, cx + 1, top + 5), fill=hole)
    d.rectangle((cx + 4, top + 4, cx + 5, top + 5), fill=hole)
    d.ellipse((cx + 1, top + 7, cx + 4, top + 9 + round(2 * air)), fill=hole)  # its mouth opens as it leaps
    rim(img, root, lit)
    return img


def black_dog(t):
    """Runs: the black hound of the old tales, shaggy, with lamp eyes."""
    far, hide, edge, eye = (38, 28, 54, 255), (56, 42, 78, 255), (122, 90, 160, 255), (218, 180, 255, 255)
    img, d = canvas()
    bob = round(1.2 * wave(t, 2))
    ground = H - 2
    y = 24 + bob

    def leg(hip_x, phase, color):
        swing = wave(t, 1, phase)
        lift = max(0.0, wave(t, 1, phase + 0.25))
        foot = (hip_x + 6 * swing, ground - 4 * lift)
        knee = ((hip_x + foot[0]) / 2 + (-2 if hip_x < 24 else 2), (y + foot[1]) / 2 + 1)
        d.line([(hip_x, y), knee], fill=color, width=3)
        d.line([knee, foot], fill=color, width=2)
        d.line([foot, (foot[0] + 2, foot[1])], fill=color)

    leg(15, 0.5, far)
    leg(29, 0.0, far)
    tongue(d, (14, y - 2), (6, y - 13 + 2 * wave(t, 2)), 7, 3.0 + 1.5 * wave(t, 2), hide)  # wagging
    d.polygon([(11, y - 4), (18, y - 6), (24, y - 7), (31, y - 8), (34, y - 4), (32, y + 3), (25, y + 2),
        (16, y + 3), (11, y + 1)], fill=hide)
    for k, x in enumerate((17, 21, 25)):  # tufts along its back
        d.polygon([(x, y - 6), (x - 2 - wave(t, 2, k * 0.2), y - 9), (x + 3, y - 7)], fill=hide)
    d.ellipse((28, y - 16, 41, y - 3), fill=hide)  # a big round head
    d.ellipse((37, y - 10, 45, y - 4), fill=hide)  # a short muzzle
    d.polygon([(29, y - 11), (28, y - 20), (34, y - 15)], fill=hide)
    d.polygon([(35, y - 15), (39, y - 20), (40, y - 12)], fill=hide)
    leg(18, 0.65, hide)
    leg(32, 0.15, hide)
    rim(img, hide, edge)
    d.line([(30, y - 17), (31, y - 14)], fill=edge)  # inside its ear
    d.rectangle((36, y - 12, 38, y - 9), fill=eye)
    d.point((38, y - 12), fill=(255, 255, 255, 255))
    d.rectangle((44, y - 9, 45, y - 8), fill=(20, 12, 30, 255))  # nose
    d.line([(40, y - 5), (43, y - 5)], fill=far)
    if t % FRAMES < 5:
        d.line([(41, y - 4), (42, y - 3)], fill=(196, 90, 130, 255))  # tongue out
    return img


def corpse_candle(t):
    """Floats: the death light, a red flame with a small skull burning in it."""
    deep, red, bright, bone, hollow = ((82, 8, 24, 255), (150, 16, 40, 255), (196, 22, 47, 255), (232, 214, 196, 255),
        (60, 6, 18, 255))
    img, d = canvas()
    cx, cy = 25, 24 + round(2.0 * wave(t))
    for color, grow, width in ((deep, 1.0, 13), (red, 0.8, 10), (bright, 0.58, 7)):
        tip = (cx - 5 * grow + 2.5 * wave(t, 1, 0.1), cy - 21 * grow + 1.5 * wave(t, 2))
        tongue(d, (cx, cy + 1), tip, width + 2, 3.0 * wave(t, 1, 0.35), color)
        r = width / 2.0 + 1
        d.ellipse((cx - r, cy - r + 2, cx + r, cy + r + 2), fill=color)
    d.ellipse((cx - 3, cy - 2, cx + 4, cy + 4), fill=bone)
    d.rectangle((cx - 1, cy + 4, cx + 3, cy + 6), fill=bone)
    d.rectangle((cx - 1, cy, cx, cy + 1), fill=hollow)
    d.rectangle((cx + 2, cy, cx + 3, cy + 1), fill=hollow)
    d.point((cx + 1, cy + 3), fill=hollow)
    d.point((cx + 1, cy + 6), fill=hollow)
    for k in range(3):  # drops of light that fall from it
        u = (t / FRAMES + k / 3.0) % 1.0
        img.putpixel((cx - 6 + 5 * k, min(H - 1, int(cy + 7 + 8 * u))), bright if u < 0.5 else red)
    return img


# each school's color, as SpellData.SCHOOL_COLORS
SCHOOLS = {"fire": (255, 106, 42), "water": (127, 216, 255), "air": (216, 228, 238), "earth": (184, 134, 74),
    "flora": (111, 207, 106), "shadow": (122, 90, 160), "blood": (196, 22, 47)}


def bottle(color):
    """The sealed round flask a familiar waits in, a mist of its school's color inside."""
    glass, edge, shine = (58, 70, 92, 255), (132, 152, 180, 255), (222, 236, 250, 255)
    cork, wax = (150, 104, 62, 255), (150, 30, 40, 255)
    light = tuple(min(255, v + 90) for v in color) + (255,)
    full = tuple(color) + (255,)
    img = Image.new("RGBA", (24, 30), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rectangle((9, 6, 14, 13), fill=glass, outline=edge)
    d.ellipse((3, 11, 20, 28), fill=glass, outline=edge)
    d.ellipse((8, 18, 16, 25), fill=full)
    d.ellipse((10, 20, 13, 23), fill=light)
    d.point((15, 17), fill=full)
    d.rectangle((9, 2, 14, 6), fill=cork)
    d.rectangle((8, 6, 15, 7), fill=wax)
    d.point((10, 8), fill=wax)
    d.line((6, 16, 6, 20), fill=shine)
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, draw in (("fire_salamander", salamander), ("water_undine", undine), ("air_sylph", sylph),
            ("earth_gnome", gnome), ("flora_mandrake", mandrake), ("shadow_black_dog", black_dog),
            ("blood_corpse_candle", corpse_candle)):
        strip = Image.new("RGBA", (W * FRAMES, H), (0, 0, 0, 0))
        for t in range(FRAMES):
            strip.paste(draw(t), (W * t, 0))
        path = os.path.join(OUT, "%s.png" % name)
        strip.save(path)
        print("wrote", path)

    for school, color in SCHOOLS.items():
        path = os.path.join(OUT, "bottle_%s.png" % school)
        bottle(color).save(path)
        print("wrote", path)


if __name__ == "__main__":
    main()
