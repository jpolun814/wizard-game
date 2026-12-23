"""Draws the familiars: the small elemental spirits that follow a wizard. Our own work, drawn pixel by pixel,
one art pixel to a world pixel, facing right like the wizard. One for each school.
The light round it is not in the picture: the game lays a soft glow under it.

    uv run --isolated --with pillow python tools/make_familiar_art.py

Writes art/familiars/<school>_<spirit>.png, each a strip of FRAMES frames.
"""
import math
import os

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "familiars")
FRAMES = 8
W, H = 48, 40


def wave(t, k=1.0, shift=0.0):
    """A loop over the FRAMES frames: -1..1, k whole turns to a loop."""
    return math.sin(math.tau * (t / FRAMES * k + shift))


def canvas():
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def put_safe(img, x, y, color):
    ix, iy = int(round(x)), int(round(y))
    if 0 <= ix < img.width and 0 <= iy < img.height:
        img.putpixel((ix, iy), color)


def spark_px(img, x, y, core, halo=None):
    put_safe(img, x, y, core)
    if halo is not None:
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            put_safe(img, x + dx, y + dy, halo)


def outline(img, color):
    """Adds a crisp 1px 4-neighbor dark gothic outline around opaque pixels."""
    src = img.copy()
    px = src.load()
    out = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            if px[x, y][3] > 0:
                continue
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] > 180:
                    out[x, y] = color
                    break


def rim(img, body, edge):
    """Lights the upper and leading edge of everything drawn in `body`."""
    src = img.copy()
    px = src.load()
    out = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            if px[x, y] != body:
                continue
            above = y == 0 or px[x, y - 1][3] == 0
            ahead = x == w - 1 or px[x + 1, y][3] == 0
            if above or ahead:
                out[x, y] = edge


def tongue(d, root, tip, width, bend, color):
    """One tapered curling ribbon or lick of flame."""
    (x0, y0), (x1, y1) = root, tip
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / length, dx / length
    left, right = [], []
    for i in range(10):
        u = i / 9.0
        curl = bend * math.sin(u * math.pi)
        x, y = x0 + dx * u + nx * curl, y0 + dy * u + ny * curl
        half = width * 0.5 * (1.0 - u) ** 0.85
        left.append((x + nx * half, y + ny * half))
        right.append((x - nx * half, y - ny * half))
    d.polygon(left + right[::-1], fill=color)


def drake(t):
    """Pyromancy — Drake: a miniature coiling ember-serpent/wyrm with dark ash scales,
    glowing molten chest ribs, fluttering ember wings, horned skull crest, and flame-plume tail."""
    ink = (36, 12, 14, 255)
    ash, deep, red, orange, amber, yellow, white = (
        (68, 28, 26, 255), (124, 26, 18, 255), (190, 48, 18, 255),
        (242, 98, 24, 255), (255, 162, 42, 255), (255, 214, 96, 255), (255, 248, 212, 255),
    )
    img, d = canvas()
    bob = wave(t) * 1.6
    flap = wave(t, 2)

    # Tattered back wing (dark ember membrane).
    wx, wy = 24, 19 + bob
    wing_up = flap * 4.5
    d.polygon([
        (wx - 2, wy), (wx - 11, wy - 10 - wing_up), (wx - 5, wy - 8 - wing_up * 0.6),
        (wx - 1, wy - 11 - wing_up), (wx + 2, wy - 4),
    ], fill=deep)
    d.line([(wx - 2, wy), (wx - 11, wy - 10 - wing_up)], fill=red)

    # Sinuous S-curved serpent body rearing upward from a coiled tail.
    spine = []
    for i in range(26):
        u = i / 25.0
        sx = 8 + 25 * u + math.sin(math.tau * (u * 1.15 - t / FRAMES)) * 2.2
        sy = (H - 5) - 18 * (u ** 1.15) - 5 * math.sin(u * math.pi * 1.6) + bob * u
        r = 1.1 + 3.2 * math.sin(math.pi * min(1.0, u * 0.8 + 0.12))
        spine.append((sx, sy, r))

    # Flame plume blazing off the tail tip.
    tx, ty, _ = spine[0]
    for col, grow, w in ((red, 1.0, 6.0), (orange, 0.72, 4.0), (yellow, 0.42, 2.0)):
        tongue(d, (tx, ty), (tx - 6 * grow, ty - (9 + 3 * wave(t, 2)) * grow), w, 2.2 * wave(t), col)

    # Body plates & glowing molten belly core.
    for i, (sx, sy, r) in enumerate(spine):
        d.ellipse((sx - r, sy - r, sx + r, sy + r), fill=ash if i % 3 == 0 else deep)
    for i, (sx, sy, r) in enumerate(spine):
        if i > 4:
            d.ellipse((sx - r * 0.55, sy - r * 0.25, sx + r * 0.85, sy + r * 0.85),
                fill=amber if i > 12 else orange)
        if 7 < i < 22 and i % 3 == 0:
            put_safe(img, sx + 1, sy, yellow)  # glowing rib-slits

    # Front tattered ember wing.
    d.polygon([
        (wx, wy + 1), (wx - 9, wy - 7 + wing_up * 0.5), (wx - 15, wy - 1 + wing_up * 0.7),
        (wx - 10, wy + 2 + wing_up * 0.3), (wx - 5, wy + 5), (wx, wy + 3),
    ], fill=red)
    d.line([(wx, wy + 1), (wx - 9, wy - 7 + wing_up * 0.5), (wx - 15, wy - 1 + wing_up * 0.7)],
        fill=amber)

    # Sculpted horned drake head looking fiercely forward.
    hx, hy, _ = spine[-1]
    d.polygon([(hx - 3, hy - 3), (hx - 9, hy - 10), (hx - 2, hy - 6)], fill=ash)  # swept horn
    d.line([(hx - 3, hy - 4), (hx - 8, hy - 9)], fill=red)
    d.polygon([(hx - 3, hy - 4), (hx + 4, hy - 6), (hx + 11, hy - 2), (hx + 11, hy + 1),
        (hx + 4, hy + 3), (hx - 3, hy + 2)], fill=deep)
    d.line([(hx - 1, hy - 4), (hx + 6, hy - 4)], fill=orange)
    d.line([(hx + 3, hy + 1), (hx + 10, hy)], fill=yellow)  # molten jaw glow
    d.rectangle((hx + 3, hy - 3, hx + 5, hy - 1), fill=yellow)
    put_safe(img, hx + 4, hy - 2, white)
    put_safe(img, hx + 9, hy - 2, white)  # glowing nostril spark

    # Tiny breath spark puffing ahead on half the frames.
    if t % FRAMES < 4:
        p = (t % FRAMES) / 4.0
        put_safe(img, hx + 13 + p * 4, hy - 1 - p * 2, white if p < 0.4 else orange)

    outline(img, ink)
    for k in range(3):
        u = (t / FRAMES + k * 0.33) % 1.0
        ex = 11 + k * 9 + math.sin(math.tau * u) * 2.5
        ey = H - 14 - u * 18
        put_safe(img, ex, ey, white if u < 0.2 else (yellow if u < 0.55 else orange))
    return img


def jelly(t):
    """Aquamagy — Jelly: a ghostly deep-sea spirit with a translucent pulsing bell-hood,
    glowing tide-eyes, rippling ribbon tentacles, and floating pearl bubbles."""
    ink = (14, 24, 58, 255)
    deep, mid, cyan, glow, pearl = (
        (26, 56, 128, 255), (46, 118, 198, 255), (96, 206, 248, 255),
        (178, 240, 255, 255), (242, 252, 255, 255),
    )
    img, d = canvas()
    bob = round(2.2 * wave(t))
    cx, cy = 24, 15 + bob
    pulse = 1.6 * wave(t, 1, 0.2)

    # Flowing veil-tentacles drifting gracefully beneath the bell.
    for k in range(5):
        ox = (k - 2) * 3.8
        length = 16 + (2 - abs(k - 2)) * 3.5
        bend = 3.2 * math.sin(math.tau * (t / FRAMES + k * 0.18))
        tc = mid if k % 2 == 0 else cyan
        tongue(d, (cx + ox, cy + 5), (cx + ox - 3.5 + bend, cy + 5 + length),
            3.2 if k == 2 else 2.2, bend * 0.9, tc)
        if k in (1, 3):
            put_safe(img, cx + ox - 2.0 + bend * 0.8, cy + 4 + length * 0.65, pearl)

    # Translucent domed bell-hood with bioluminescent scalloped rim.
    d.ellipse((cx - 11 - pulse * 0.5, cy - 11 + pulse * 0.2,
               cx + 11 + pulse * 0.5, cy + 7), fill=deep)
    d.ellipse((cx - 9 - pulse * 0.4, cy - 9 + pulse * 0.2,
               cx + 9 + pulse * 0.4, cy + 4), fill=mid)
    d.chord((cx - 8, cy - 8, cx + 8, cy + 3), 190, 350, fill=cyan)
    d.line([(cx - 5, cy - 7), (cx + 2, cy - 8), (cx + 6, cy - 4)], fill=glow)

    # Hooded inner silhouette with twin glowing abyssal eyes.
    d.polygon([(cx - 5, cy - 2), (cx + 6, cy - 2), (cx + 4, cy + 6), (cx - 4, cy + 6)], fill=ink)
    d.ellipse((cx + 1, cy + 0, cx + 3, cy + 2), fill=glow)
    d.ellipse((cx - 3, cy + 0, cx - 1, cy + 2), fill=cyan)
    put_safe(img, cx + 2, cy, pearl)

    # Scalloped glowing hem across the bottom of the bell.
    for x in range(int(cx - 10), int(cx + 11), 4):
        d.ellipse((x - 1, cy + 3, x + 3, cy + 7), fill=cyan)
        put_safe(img, x + 1, cy + 5, pearl)

    # Floating crescent pearl crown above the bell.
    d.arc((cx - 7, cy - 14, cx + 7, cy - 7), 195, 345, fill=glow, width=1)
    spark_px(img, cx, cy - 13, pearl)

    outline(img, ink)

    # Orbiting glistening water pearls.
    for k in range(4):
        ang = math.tau * (t / FRAMES + k * 0.25)
        px = cx + math.cos(ang) * 16.0
        py = cy + 3 + math.sin(ang) * 10.0
        put_safe(img, px, py, pearl if k % 2 == 0 else glow)
    return img


def sylph(t):
    """Aerokinesis — Sylph: the classic slight winged figure of air, refined with slate outline,
    luminous gossamer double-wings, swirling wind-tail, and drifting breeze wisps."""
    ink = (34, 46, 74, 255)
    dim, mid, pale, white = (
        (88, 112, 152, 255), (148, 176, 212, 255), (218, 232, 246, 255), (250, 253, 255, 255)
    )
    img, d = canvas()
    bob = round(2.2 * wave(t))
    cx, cy = 28, 18 + bob
    beat = 0.5 + 0.5 * wave(t, 2)

    def wing(angle, length, fill, edge, vein):
        ux, uy = math.cos(angle), math.sin(angle)
        nx, ny = -uy, ux
        root = (cx - 1, cy)
        points = [
            (root[0] + ux * length * a + nx * length * w, root[1] + uy * length * a + ny * length * w)
            for a, w in ((0.0, 0.0), (0.35, 0.14), (0.72, 0.24), (0.96, 0.15), (1.0, 0.02),
                         (0.82, -0.09), (0.45, -0.09))
        ]
        d.polygon(points, fill=fill)
        d.line(points[:5], fill=edge)
        d.line([root, (root[0] + ux * length * 0.78, root[1] + uy * length * 0.78)], fill=vein)
        d.line([root, (root[0] + ux * length * 0.52 + nx * 2.0, root[1] + uy * length * 0.52 + ny * 2.0)],
            fill=vein)

    wing(math.radians(156 + 14 * beat), 13, dim, mid, pale)
    wing(math.radians(-110 - 18 * beat), 18, dim, pale, white)
    wing(math.radians(-156 - 14 * beat), 19, mid, pale, white)

    tongue(d, (cx - 1, cy + 5), (cx - 12 + 2.0 * wave(t), cy + 17 + wave(t, 1, 0.3)), 5.5, 3.8 + wave(t), mid)
    tongue(d, (cx + 1, cy + 5), (cx - 6 + 1.5 * wave(t, 1, 0.4), cy + 19), 4.2, 2.2 - wave(t), pale)

    d.polygon([(cx - 2, cy - 2), (cx + 2, cy - 1), (cx + 1, cy + 3), (cx + 2.5, cy + 7),
        (cx - 3, cy + 7), (cx - 1, cy + 3)], fill=pale)
    d.line([(cx + 1, cy), (cx + 5, cy + 3), (cx + 9, cy + 1 + wave(t))], fill=white, width=2)
    d.ellipse((cx - 2, cy - 9, cx + 4, cy - 2), fill=white)
    tongue(d, (cx, cy - 8), (cx - 9, cy - 3 + 2.0 * wave(t, 1, 0.2)), 4.0, -2.0, pale)
    put_safe(img, cx + 2, cy - 5, dim)

    outline(img, ink)

    for k in range(3):
        u = (t / FRAMES + k / 3.0) % 1.0
        wx = cx - 4 - u * 18
        wy = cy - 4 + k * 9 + 2.0 * math.sin(math.tau * u)
        d.line([(wx, wy), (wx + 4, wy)], fill=pale if u < 0.6 else mid)
    spark_px(img, cx + 11, cy - 5 + wave(t, 2), white, pale if t % 2 == 0 else None)
    spark_px(img, cx - 14, cy + 4 + wave(t, 1, 0.5), white)
    return img


def tortoise(t):
    """Terramancy — Tortoise: an ancient moss-draped rune-shell sentinel
    with glowing amber crystal spires and stomping basalt legs."""
    ink = (26, 20, 18, 255)
    dark, rock, lit, edge = (
        (64, 52, 46, 255), (108, 90, 74, 255), (156, 130, 102, 255), (206, 178, 138, 255),
    )
    moss, moss_lit = (54, 114, 56, 255), (118, 198, 104, 255)
    amber, gold, core = (218, 134, 34, 255), (255, 198, 72, 255), (255, 246, 196, 255)
    img, d = canvas()
    step = wave(t)
    bob = -round(abs(step) * 1.1)
    ground = H - 3
    cx = 23

    # Heavy faceted basalt legs stomping slowly.
    def foot(fx, phase, col):
        lift = max(0.0, wave(t, 1, phase)) * 2.5
        d.rectangle((fx - 3, ground - 6 - lift, fx + 3, ground - lift), fill=col)
        d.line([(fx - 3, ground - 6 - lift), (fx + 3, ground - 6 - lift)], fill=lit)
        put_safe(img, fx + 2, ground - 1 - lift, edge)

    foot(15, 0.5, dark)
    foot(29, 0.0, dark)

    # Jagged amber crystal spires growing from the shell ridge.
    sh_y = 21 + bob
    crystals = ((-7, -6, 9, -2), (-1, -12, 14, 0), (5, -8, 10, 3))
    for ox, oy, h, lean in crystals:
        bx, by = cx + ox, sh_y + 1
        d.polygon([
            (bx - 3, by), (bx + lean - 1, by - h), (bx + lean + 2, by - h + 3), (bx + 3, by),
        ], fill=amber)
        d.line([(bx - 1, by - 1), (bx + lean - 1, by - h)], fill=gold)
        put_safe(img, bx + lean - 1, by - h, core)

    # Heavy domed stone shell with moss patches & etched glowing rune.
    d.chord((cx - 14, sh_y - 4, cx + 14, sh_y + 20), 180, 360, fill=rock)
    d.rectangle((cx - 14, sh_y + 7, cx + 14, sh_y + 11), fill=dark)  # lower stone rim
    d.line([(cx - 12, sh_y + 6), (cx + 12, sh_y + 6)], fill=lit)
    # Moss draped over front and back edges.
    d.polygon([(cx - 12, sh_y + 3), (cx - 7, sh_y - 1), (cx - 3, sh_y + 4)], fill=moss)
    d.line([(cx - 11, sh_y + 2), (cx - 7, sh_y - 1)], fill=moss_lit)
    d.polygon([(cx + 6, sh_y + 2), (cx + 11, sh_y + 4), (cx + 9, sh_y + 7)], fill=moss)
    # Etched glowing rune diamond on the flank.
    rx, ry = cx + 1, sh_y + 4
    d.polygon([(rx, ry - 3), (rx + 3, ry), (rx, ry + 3), (rx - 3, ry)], outline=gold)
    if t % 4 < 3:
        put_safe(img, rx, ry, core)

    # Heavy armored stone head peering out under a low brow.
    hx, hy = cx + 14, sh_y + 8
    d.polygon([(hx - 3, hy - 5), (hx + 5, hy - 5), (hx + 7, hy + 1), (hx + 4, hy + 4), (hx - 4, hy + 3)],
        fill=rock)
    d.line([(hx - 2, hy - 4), (hx + 5, hy - 4)], fill=edge)
    d.rectangle((hx + 1, hy - 2, hx + 3, hy), fill=gold)
    put_safe(img, hx + 2, hy - 2, core)

    foot(19, 0.0, rock)
    foot(32, 0.5, rock)
    outline(img, ink)

    # Tiny glowing dust flecks near the stomping feet and crystal tip.
    spark_px(img, cx - 1, sh_y - 13 + wave(t, 2), core)
    if abs(step) > 0.7:
        put_safe(img, 12, ground - 1, lit)
        put_safe(img, 36, ground - 1, lit)
    return img


def mandrake(t):
    """Druidry — Mandrake: a sculpted, expressive hopping root-spirit with gnarled bark shading,
    a lush multi-layered crown of swaying leaves topped by a tiny glowing bud, flailing rootlet arms,
    forked kicking legs, and floating pollen spores."""
    ink = (28, 20, 14, 255)
    bark_deep, bark, root, lit = (
        (82, 54, 32, 255), (124, 86, 50, 255), (176, 134, 78, 255), (222, 188, 124, 255),
    )
    leaf_deep, leaf, leaf_lit, bud, spore = (
        (36, 92, 44, 255), (62, 148, 66, 255), (128, 220, 114, 255),
        (238, 198, 92, 255), (218, 255, 168, 255),
    )
    img, d = canvas()
    u = t / FRAMES
    air = max(0.0, math.sin(math.tau * u))
    squat = max(0.0, -math.sin(math.tau * u))
    cx = 24
    base = H - 3 - round(9.5 * air)
    body_h = 15 - round(3.0 * squat) + round(2.0 * air)
    body_w = 7.5 + round(1.8 * squat) - round(0.8 * air)
    top = base - 5 - body_h

    back_leaves = ((-12, -5), (-5, -12), (4, -12), (11, -6))
    for k, (lx, ly) in enumerate(back_leaves):
        sway = 2.0 * wave(t, 1, k * 0.2)
        tip = (cx + lx - 2.0 * air + sway, top + ly + 5.5 * air - 2.2 * squat)
        tongue(d, (cx + (lx * 0.2), top + 2), tip, 6.0, 2.2 if lx < 0 else -2.2,
            leaf_deep if k in (0, 3) else leaf)
        d.line([(cx + lx * 0.15, top + 1), ((cx + tip[0]) * 0.5, (top + tip[1]) * 0.5)],
            fill=leaf_lit)
    bx = cx + wave(t, 1, 0.1) * 1.5
    by = top - 8 + 3.0 * air - 2.0 * squat
    d.line([(cx, top + 1), (bx, by)], fill=leaf_lit, width=1)
    d.ellipse((bx - 2, by - 2, bx + 2, by + 2), fill=bud)
    put_safe(img, bx, by - 1, spore)

    tuck = 4.0 * air
    splay = 2.2 * squat
    tongue(d, (cx - 3.5, base - 9), (cx - 8.5 - splay, base - tuck), 6.2, 2.0, bark)
    tongue(d, (cx + 3.5, base - 9), (cx + 8.0 + splay, base - tuck * 0.55), 6.2, -2.0, root)
    put_safe(img, cx - 9 - splay, base - tuck + 1, bark_deep)
    put_safe(img, cx + 8 + splay, base - tuck * 0.55 + 1, bark_deep)

    d.ellipse((cx - body_w, top, cx + body_w, base - 5), fill=root)
    d.chord((cx - body_w, top + 4, cx + body_w, base - 5), 25, 175, fill=bark)
    d.ellipse((cx - body_w + 1, top, cx + body_w - 2, base - 9), fill=root)
    arm_y = top + 7 - round(6.5 * air) + round(2.0 * squat)
    d.line([(cx - body_w + 1, top + 6), (cx - body_w - 5, arm_y)], fill=bark, width=2)
    d.line([(cx + body_w - 1, top + 6), (cx + body_w + 5, arm_y - 1)], fill=bark, width=2)
    put_safe(img, cx - body_w - 6, arm_y - 1, bark_deep)
    put_safe(img, cx + body_w + 6, arm_y - 2, bark_deep)
    d.line([(cx - 4, top + 10), (cx - 1, top + 10)], fill=bark_deep)
    d.line([(cx + 1, base - 8), (cx + 4, base - 8)], fill=bark_deep)
    d.polygon([(cx - 6, top + 1), (cx - 2, top + 3), (cx + 2, top + 1), (cx + 6, top + 2)],
        fill=leaf)

    d.rectangle((cx - 3, top + 4, cx - 1, top + 6), fill=ink)
    d.rectangle((cx + 2, top + 4, cx + 4, top + 6), fill=ink)
    eye_c = spore if air > 0.25 else leaf_lit
    put_safe(img, cx - 2, top + 4, eye_c)
    put_safe(img, cx + 3, top + 4, eye_c)
    mouth_h = 2 + round(2.5 * air)
    d.ellipse((cx - 1, top + 7, cx + 2, top + 7 + mouth_h), fill=ink)

    rim(img, root, lit)
    outline(img, ink)

    for k in range(4):
        su = (u + k * 0.25) % 1.0
        sx = cx - 9 + k * 6 + math.sin(math.tau * (su + k * 0.2)) * 2.5
        sy = top - 5 - su * 10
        put_safe(img, sx, sy, spore if su < 0.6 else leaf_lit)
    return img


def raven(t):
    """Umbramancy — Raven: a sleek, unmistakable dark corvid in graceful mid-flight,
    with layered primary wing feathers fanning cleanly, a sharp curved beak, glowing violet eye,
    fanned wedge tail, tucked talons, and trailing shadow-feather motes."""
    ink = (10, 8, 18, 255)
    void, shade, plum, violet, rim_hi, eye = (
        (22, 16, 36, 255), (42, 30, 66, 255), (72, 48, 108, 255),
        (128, 86, 188, 255), (196, 156, 248, 255), (244, 214, 255, 255),
    )
    beak_c, beak_hi = (84, 72, 104, 255), (156, 140, 184, 255)
    img, d = canvas()
    bob = round(2.0 * wave(t))
    flap = wave(t)
    cx, cy = 24, 21 + bob

    d.polygon([
        (cx - 6, cy + 1), (cx - 18, cy + 4 + bob * 0.4), (cx - 21, cy + 1),
        (cx - 19, cy - 3 + bob * 0.4), (cx - 8, cy - 2),
    ], fill=void)
    d.line([(cx - 7, cy - 1), (cx - 19, cy - 3 + bob * 0.4)], fill=violet)

    fy = cy - 4 - flap * 9.0
    d.polygon([
        (cx - 1, cy - 2), (cx - 7, fy), (cx - 14, fy + 2),
        (cx - 10, cy - 1),
    ], fill=void)
    d.line([(cx - 7, fy), (cx - 14, fy + 2)], fill=plum)

    d.polygon([
        (cx - 10, cy + 0), (cx - 3, cy - 5), (cx + 6, cy - 5),
        (cx + 11, cy - 2), (cx + 9, cy + 4), (cx + 1, cy + 6), (cx - 7, cy + 3),
    ], fill=shade)
    d.line([(cx - 2, cy + 5), (cx - 5, cy + 8)], fill=beak_c, width=1)
    d.line([(cx + 1, cy + 5), (cx - 1, cy + 8)], fill=beak_c, width=1)
    d.ellipse((cx + 4, cy - 10, cx + 14, cy - 1), fill=shade)
    d.polygon([(cx + 8, cy - 2), (cx + 11, cy + 1), (cx + 6, cy + 2)], fill=plum)
    d.polygon([
        (cx + 13, cy - 7), (cx + 21, cy - 5), (cx + 22, cy - 3), (cx + 13, cy - 3),
    ], fill=beak_c)
    d.line([(cx + 13, cy - 7), (cx + 21, cy - 5)], fill=beak_hi)
    d.rectangle((cx + 9, cy - 7, cx + 11, cy - 5), fill=eye)
    put_safe(img, cx + 10, cy - 7, (255, 248, 255, 255))

    wy_mid = cy - 4 + flap * 9.5
    wy_tip = cy - 7 + flap * 12.5
    d.polygon([
        (cx + 3, cy - 1), (cx - 2, wy_mid), (cx - 12, wy_tip),
        (cx - 18, wy_tip + 5), (cx - 14, wy_mid + 6), (cx - 7, cy + 3),
    ], fill=shade)
    for k in range(3):
        fx = cx - 10 - k * 3
        fy0 = wy_tip + k * 2
        d.line([(fx, fy0), (fx - 5, fy0 + 4)], fill=plum if k > 0 else violet)
    d.line([(cx + 3, cy - 1), (cx - 2, wy_mid), (cx - 12, wy_tip)], fill=violet)
    d.line([(cx - 12, wy_tip), (cx - 18, wy_tip + 5)], fill=rim_hi)

    outline(img, ink)

    for k in range(3):
        u = (t / FRAMES + k * 0.33) % 1.0
        put_safe(img, cx - 12 - u * 10, cy - 2 + k * 4 - u * 3, rim_hi if u < 0.45 else violet)
    return img


def corpse_candle(t):
    """Floats: the death light, a red flame with a small skull burning in it."""
    deep, red, bright, bone, hollow = (
        (82, 8, 24, 255), (150, 16, 40, 255), (196, 22, 47, 255),
        (232, 214, 196, 255), (60, 6, 18, 255),
    )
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


# The hand bell a familiar answers to, one picture for each school: dark iron, lit from the top
# left, with a turned wooden handle and two enameled bands in the school's color. One clear pixel
# all round for the outline the game draws.
BELL_INK = {
    "k": (22, 18, 28, 255),
    "d": (52, 48, 64, 255), "m": (88, 84, 104, 255), "l": (132, 130, 150, 255),
    "h": (196, 194, 212, 255),
    "w": (58, 36, 30, 255), "W": (96, 62, 44, 255), "L": (146, 102, 66, 255),
    "v": (10, 7, 14, 255),  # the mouth
}
BELL_ART = [
    "........................",
    ".........kkkkkk.........",
    "........kLLWWWwk........",
    "........kLWWWWwk........",
    ".........kLWWwk.........",
    "........kLLWWWwk........",
    ".......kLLWWWWwwk.......",
    "........kLWWWWwk........",
    ".........kLWWwk.........",
    ".........khlmdk.........",
    ".........kkkkkk.........",
    ".........khlmdk.........",
    "........khllmmdk........",
    ".......khllmmmmdk.......",
    ".......khlmmmmmdk.......",
    ".......kddldlddlk.......",
    ".......khlmmmmmdk.......",
    ".......khlmmmmmdk.......",
    "......khllmmmmmmdk......",
    "......khlmmmmmmddk......",
    ".....khllmmmmmmmddk.....",
    "....khllmmmmmmmmmddk....",
    "...khhlllllmmmmmmmddk...",
    "..khllmmmmmmmmmmddddk...",
    "..kkkkkkkkkkkkkkkkkkkk..",
    "....kvvvvvvvvvvvvvvk....",
    "......kkvvkhlkvvkk......",
    "..........kmdk..........",
    "...........kk...........",
    "........................",
]

# The bands' colors: SpellData.SCHOOL_COLORS pushed further apart, as paint on metal has no glow to tell them by
BANDS = {
    "fire": (255, 106, 42), "water": (60, 160, 255), "air": (216, 228, 238),
    "earth": (170, 112, 52), "flora": (90, 200, 80), "shadow": (140, 80, 200),
    "blood": (196, 22, 47),
}
BAND_ROWS = (16, 17, 18, 23, 24)


def bell(color):
    """The bell with its bands enameled in this color, in the metal's own four steps of light."""
    shade = lambda f: tuple(min(255, int(v * f)) for v in color) + (255,)
    enamel = {
        "d": shade(0.42), "m": shade(0.68), "l": shade(0.95),
        "h": tuple(int(v + (255 - v) * 0.55) for v in color) + (255,),
    }
    img = Image.new("RGBA", (24, 30), (0, 0, 0, 0))
    for y, row in enumerate(BELL_ART):
        for x, ch in enumerate(row):
            if ch == ".":
                continue
            ink = BELL_INK[ch]
            if y in BAND_ROWS and ch in enamel:
                # (the engraved line inside the wide band is enameled over)
                ink = enamel["m" if ch == "d" and 16 <= y <= 18 and 7 < x < 16 else ch]
            img.putpixel((x, y), ink)
    return img


def write_bells():
    os.makedirs(OUT, exist_ok=True)
    for school, color in BANDS.items():
        path = os.path.join(OUT, "bell_%s.png" % school)
        bell(color).save(path)
        print("wrote", path)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, draw in (
        ("fire_drake", drake), ("water_jelly", jelly), ("air_sylph", sylph),
        ("earth_tortoise", tortoise), ("flora_mandrake", mandrake), ("shadow_raven", raven),
        ("blood_corpse_candle", corpse_candle),
    ):
        strip = Image.new("RGBA", (W * FRAMES, H), (0, 0, 0, 0))
        for t in range(FRAMES):
            strip.paste(draw(t), (W * t, 0))
        path = os.path.join(OUT, "%s.png" % name)
        strip.save(path)
        print("wrote", path)
    write_bells()


if __name__ == "__main__":
    main()
