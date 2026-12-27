"""Draws the familiars: the small elemental spirits that follow a wizard. Our own work, drawn
pixel by pixel, one art pixel to a world pixel, facing right like the wizard. One for each school.
The light round it is not in the picture: the game lays a soft glow under it.

Each familiar PNG is a 2-row sprite sheet of FRAMES columns:
    row 0 (y = 0):  move  (active flying, floating, stomping, or hopping)
    row 1 (y = H):  idle  (calm breathing, blinking, gentle sway; feet planted for walkers)

    uv run --isolated --with pillow python tools/make_familiar_art.py

Writes art/familiars/<school>_<spirit>.png and art/familiars/bell_<school>.png.
"""
import math
import os

from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "familiars")
FRAMES = 12
W, H = 56, 52
GROUND = H - 3  # feet 2 px above the bottom edge of each row


def wave(t, k=1.0, shift=0.0):
    """A smooth periodic loop over FRAMES frames: -1..1, k whole turns per loop."""
    return math.sin(math.tau * (t / FRAMES * k + shift))


def canvas():
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def put_safe(img, x, y, color):
    ix, iy = int(round(x)), int(round(y))
    if 0 <= ix < img.width and 0 <= iy < img.height:
        img.putpixel((ix, iy), color)


def blend_px(img, x, y, color, alpha=1.0):
    ix, iy = int(round(x)), int(round(y))
    if not (0 <= ix < img.width and 0 <= iy < img.height):
        return
    if alpha >= 0.99:
        img.putpixel((ix, iy), color)
        return
    dr, dg, db, da = img.getpixel((ix, iy))
    sr, sg, sb, sa = color
    a = (sa / 255.0) * alpha
    oa = a + (da / 255.0) * (1.0 - a)
    if oa <= 0.0:
        return
    r = int(round((sr * a + dr * (da / 255.0) * (1.0 - a)) / oa))
    g = int(round((sg * a + dg * (da / 255.0) * (1.0 - a)) / oa))
    b = int(round((sb * a + db * (da / 255.0) * (1.0 - a)) / oa))
    img.putpixel((ix, iy), (r, g, b, int(round(oa * 255))))


def spark_px(img, x, y, core, halo=None):
    put_safe(img, x, y, core)
    if halo is not None:
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            put_safe(img, x + dx, y + dy, halo)


def catmull_rom(pts, samples_per_seg=8, closed=False):
    """Smooth spline curve through control points so silhouettes look organic, not boxy."""
    n = len(pts)
    if n < 3:
        return list(pts)
    out = []
    count = n if closed else n - 1
    for i in range(count):
        if closed:
            p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        else:
            p0 = pts[max(0, i - 1)]
            p1 = pts[i]
            p2 = pts[min(n - 1, i + 1)]
            p3 = pts[min(n - 1, i + 2)]
        for s in range(samples_per_seg):
            u = s / float(samples_per_seg)
            u2 = u * u
            u3 = u2 * u
            x = 0.5 * (
                (2.0 * p1[0])
                + (-p0[0] + p2[0]) * u
                + (2.0 * p0[0] - 5.0 * p1[0] + 4.0 * p2[0] - p3[0]) * u2
                + (-p0[0] + 3.0 * p1[0] - 3.0 * p2[0] + p3[0]) * u3
            )
            y = 0.5 * (
                (2.0 * p1[1])
                + (-p0[1] + p2[1]) * u
                + (2.0 * p0[1] - 5.0 * p1[1] + 4.0 * p2[1] - p3[1]) * u2
                + (-p0[1] + 3.0 * p1[1] - 3.0 * p2[1] + p3[1]) * u3
            )
            out.append((x, y))
    if not closed:
        out.append(pts[-1])
    return out


def blob(d, pts, fill, outline=None, samples=6):
    """Draw a smooth closed organic shape."""
    poly = catmull_rom(pts, samples_per_seg=samples, closed=True)
    d.polygon(poly, fill=fill, outline=outline)


def stroke_capsule(img, pts, r_fn, color_fn, samples=10):
    """Sweep a circular brush along a spline with variable radius and color."""
    curve = catmull_rom(pts, samples_per_seg=samples, closed=False)
    n = len(curve)
    px = img.load()
    w, h = img.size
    for i, (cx, cy) in enumerate(curve):
        u = i / max(1, n - 1)
        r = max(0.35, r_fn(u))
        col = color_fn(u)
        ir = int(math.ceil(r))
        ix0, iy0 = int(round(cx)), int(round(cy))
        for dy in range(-ir, ir + 1):
            yy = iy0 + dy
            if not (0 <= yy < h):
                continue
            for dx in range(-ir, ir + 1):
                xx = ix0 + dx
                if not (0 <= xx < w):
                    continue
                if dx * dx + dy * dy <= (r + 0.15) * (r + 0.15):
                    px[xx, yy] = col


def tongue(d, root, tip, width, bend, color, power=0.82, steps=12):
    """One tapered curling ribbon, tentacle, feather, or lick of flame."""
    (x0, y0), (x1, y1) = root, tip
    dx, dy = x1 - x0, y1 - y0
    length = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / length, dx / length
    left, right = [], []
    for i in range(steps):
        u = i / float(steps - 1)
        curl = bend * math.sin(u * math.pi)
        x, y = x0 + dx * u + nx * curl, y0 + dy * u + ny * curl
        half = width * 0.5 * (1.0 - u) ** power
        left.append((x + nx * half, y + ny * half))
        right.append((x - nx * half, y - ny * half))
    d.polygon(left + right[::-1], fill=color)


def selout(img, dark, lit=None):
    """Selective dark-gothic 1px outline: crisp shadow ink below-right, slightly softer tinted
    edge along the lit upper-left so shapes read richly instead of chunky black boxes."""
    src = img.copy()
    px = src.load()
    out = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            if px[x, y][3] > 0:
                continue
            hit = False
            up_left_lit = False
            for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
                if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] > 170:
                    hit = True
                    if ny > y or nx > x:
                        up_left_lit = True
            if hit:
                out[x, y] = (lit if (lit is not None and up_left_lit) else dark)


def shade_band(img, ramp_map):
    """Tiny organic top-left directional highlight / bottom-right shadow helper for flat fills."""
    src = img.copy()
    px = src.load()
    out = img.load()
    w, h = img.size
    for y in range(h):
        for x in range(w):
            c = px[x, y]
            if c not in ramp_map:
                continue
            hi, lo = ramp_map[c]
            open_top = y == 0 or px[x, y - 1][3] == 0
            open_bot = y == h - 1 or px[x, y + 1][3] == 0
            open_left = x == 0 or px[x - 1, y][3] == 0
            open_right = x == w - 1 or px[x + 1, y][3] == 0
            if hi is not None and (open_top or (open_left and not open_bot)):
                out[x, y] = hi
            elif lo is not None and (open_bot or open_right):
                out[x, y] = lo


def draw_wing_membrane(d, shoulder, ribs, fill, bone, highlight, edge_col):
    """Scalloped bat/drake wing built from arched finger ribs."""
    poly = [shoulder]
    for tip in ribs:
        poly.append(tip)
    # Add scalloped inward curves between adjacent wingtips.
    scalloped = [shoulder, ribs[0]]
    for i in range(len(ribs) - 1):
        a, b = ribs[i], ribs[i + 1]
        mx = (a[0] + b[0]) * 0.5
        my = (a[1] + b[1]) * 0.5
        vx, vy = mx - shoulder[0], my - shoulder[1]
        scalloped.append((shoulder[0] + vx * 0.68, shoulder[1] + vy * 0.68))
        scalloped.append(b)
    scalloped.append((
        shoulder[0] + (ribs[-1][0] - shoulder[0]) * 0.35,
        shoulder[1] + (ribs[-1][1] - shoulder[1]) * 0.35 + 2.5,
    ))
    d.polygon(scalloped, fill=fill)
    for i, tip in enumerate(ribs):
        d.line([shoulder, tip], fill=highlight if i == 0 else bone, width=1)
    # Subtle rim along the scalloped trailing edge.
    for i in range(1, len(scalloped) - 1):
        d.line([scalloped[i], scalloped[i + 1]], fill=edge_col, width=1)


# ---------------------------------------------------------------------------
# 1. Pyromancy — Drake
# ---------------------------------------------------------------------------
def drake(t, idle=False):
    ink = (30, 10, 14, 255)
    ink_lit = (68, 22, 22, 255)
    ash, dark, deep, red, orange, amber, yellow, white = (
        (60, 26, 26, 255), (96, 22, 20, 255), (138, 30, 22, 255), (196, 52, 20, 255),
        (242, 104, 26, 255), (255, 168, 46, 255), (255, 220, 102, 255), (255, 248, 214, 255),
    )
    img, d = canvas()
    ph = t / FRAMES
    if idle:
        bob = wave(t, 1) * 1.8
        flap = wave(t, 1, 0.1) * 0.55
        lean = 0.0
        blink = t in (9, 10)
    else:
        bob = wave(t, 1, 0.2) * 2.6
        flap = wave(t, 1, 0.0)
        lean = 2.6
        blink = False

    # Back wing (sweeps opposite slightly / darker ember membrane).
    sh_x, sh_y = 28 + lean * 0.4, 24 + bob
    bw_up = flap * (4.0 if idle else 9.0)
    draw_wing_membrane(
        d, (sh_x, sh_y),
        [
            (sh_x - 8, sh_y - 11 - bw_up * 0.9),
            (sh_x - 14, sh_y - 7 - bw_up * 0.65),
            (sh_x - 12, sh_y - 1 - bw_up * 0.35),
        ],
        dark, deep, red, ink_lit,
    )

    # Sinuous coiling wyrm body from tail tip to neck.
    pts = []
    if idle:
        for i in range(6):
            u = i / 5.0
            sx = 14 + 21 * u + math.sin(math.tau * (u * 0.9 - ph)) * 2.0
            sy = 39 - 14 * u - 5.5 * math.sin(u * math.pi * 1.25) + bob * (0.4 + 0.6 * u)
            pts.append((sx, sy))
    else:
        for i in range(6):
            u = i / 5.0
            sx = 12 + 25 * u + math.sin(math.tau * (u * 0.8 - ph)) * 1.8
            sy = 36 - 9 * u - 4.0 * math.sin(u * math.pi * 1.35) + bob * (0.5 + 0.5 * u)
            pts.append((sx, sy))

    curve = catmull_rom(pts, samples_per_seg=8, closed=False)
    tx, ty = curve[0]

    # Multi-layer flame plume streaming off the tail tip.
    tw = wave(t, 2, 0.15)
    f_len = 8.5 if idle else 11.5
    for col, grow, w in ((deep, 1.05, 6.2), (red, 0.88, 5.0), (orange, 0.68, 3.6), (yellow, 0.42, 2.0)):
        tip = (
            tx - (4.5 if idle else 7.5) * grow,
            ty - f_len * grow + tw * 1.8,
        )
        tongue(d, (tx, ty), tip, w, 2.6 * wave(t, 1, 0.3), col)

    # Sculpted body scales + warm molten underbelly.
    def body_r(u):
        return 1.3 + 3.6 * math.sin(math.pi * min(1.0, u * 0.82 + 0.10))

    stroke_capsule(img, pts, body_r, lambda u: deep if int(u * 14) % 3 else ash, samples=8)

    # Glowing belly ridge and rib vents.
    for i, (sx, sy) in enumerate(curve):
        u = i / max(1, len(curve) - 1)
        if u > 0.2:
            r = body_r(u) * 0.62
            col = amber if u > 0.55 else orange
            d.ellipse((sx - r * 0.6, sy - r * 0.15, sx + r * 0.85, sy + r * 0.9), fill=col)
            if 0.3 < u < 0.85 and i % 6 == 0:
                put_safe(img, sx + 1, sy, yellow)

    # Tiny tucked fore-claw.
    cx0, cy0 = curve[int(len(curve) * 0.68)]
    d.line([(cx0 + 1, cy0 + 3), (cx0 + 3, cy0 + 6), (cx0 + 5, cy0 + 6)], fill=deep, width=1)
    put_safe(img, cx0 + 5, cy0 + 6, amber)

    # Front wing with full sweeping arc.
    fw_up = flap * (4.5 if idle else 11.0)
    fw_back = 1.0 - abs(flap) * 0.25
    draw_wing_membrane(
        d, (sh_x - 1, sh_y + 1),
        [
            (sh_x - 11 * fw_back, sh_y - 10 + fw_up * 0.85),
            (sh_x - 18 * fw_back, sh_y - 3 + fw_up * 1.0),
            (sh_x - 15 * fw_back, sh_y + 3 + fw_up * 0.72),
            (sh_x - 9 * fw_back, sh_y + 6 + fw_up * 0.35),
        ],
        red, deep, amber, orange,
    )

    # Sculpted curved horned drake head (no blocky polygon or square eye).
    hx, hy = curve[-1]
    hx += 1.0
    hy -= 1.0
    # Swept curved horns.
    tongue(d, (hx - 2, hy - 3), (hx - 10, hy - 11 + bob * 0.25), 3.4, -2.0, ash)
    tongue(d, (hx - 3, hy - 4), (hx - 8, hy - 9 + bob * 0.25), 1.6, -1.6, red)
    # Organic snout & brow crest.
    blob(d, [
        (hx - 4, hy - 2), (hx + 1, hy - 6), (hx + 6, hy - 4),
        (hx + 11, hy - 1), (hx + 10, hy + 2), (hx + 4, hy + 4), (hx - 3, hy + 3),
    ], fill=deep)
    d.line([(hx + 1, hy - 5), (hx + 7, hy - 3)], fill=orange)
    d.line([(hx + 3, hy + 1), (hx + 10, hy)], fill=amber)  # glowing jaw slit
    put_safe(img, hx + 9, hy - 2, white)  # nostril spark
    # Almond glowing eye with blink.
    if blink:
        d.line([(hx + 2, hy - 1), (hx + 5, hy - 1)], fill=ink)
    else:
        d.line([(hx + 2, hy - 2), (hx + 5, hy - 2)], fill=yellow)
        d.line([(hx + 3, hy - 1), (hx + 5, hy - 1)], fill=amber)
        put_safe(img, hx + 4, hy - 2, white)

    # Puff of ember breath on move frames.
    if not idle and t % 6 < 3:
        p = (t % 6) / 3.0
        bx = hx + 12 + p * 2.5
        by = hy - 1 - p * 2.0
        spark_px(img, bx, by, white if p < 0.35 else yellow, orange if p < 0.65 else None)

    selout(img, ink, ink_lit)

    # Rising soft embers around the drake.
    for k in range(3):
        u = (ph + k * 0.33) % 1.0
        ex = 15 + k * 10 + math.sin(math.tau * u) * 2.8
        ey = 40 - u * 22
        put_safe(img, ex, ey, white if u < 0.2 else (yellow if u < 0.55 else orange))
    return img


# ---------------------------------------------------------------------------
# 2. Aquamagy — Jelly
# ---------------------------------------------------------------------------
def jelly(t, idle=False):
    ink = (12, 20, 48, 255)
    ink_lit = (38, 78, 138, 255)
    deep, mid, bright, cyan, glow, pearl = (
        (24, 52, 120, 255), (42, 108, 186, 255), (68, 162, 228, 255),
        (110, 214, 248, 255), (186, 242, 255, 255), (244, 253, 255, 255),
    )
    img, d = canvas()
    ph = t / FRAMES
    if idle:
        pulse = wave(t, 1, 0.2) * 1.1
        bob = wave(t, 1, 0.0) * 2.0
        drift = 0.0
        blink = t in (10, 11)
    else:
        pulse = wave(t, 1, 0.15) * 2.4
        bob = wave(t, 1, 0.35) * 2.8
        drift = -3.6
        blink = False

    cx, cy = 29 + (0 if idle else 2), 18 + bob

    # Flowing layered translucent tentacles with delayed wave follow-through.
    t_specs = [
        (-9.0, 17.5, 2.2, deep, 0.0),
        (-5.5, 21.0, 2.8, mid, 0.14),
        (-2.0, 23.0, 3.2, bright, 0.26),
        (1.8, 22.0, 3.0, mid, 0.38),
        (5.5, 20.0, 2.6, bright, 0.50),
        (8.8, 16.5, 2.1, deep, 0.64),
    ]
    for ox, length, width, col, lag in t_specs:
        wob = wave(t, 1, lag) * (2.6 if idle else 4.2)
        root = (cx + ox * (1.0 + pulse * 0.04), cy + 4.5)
        tip = (cx + ox * 0.85 + drift + wob, cy + 5 + length - pulse * 0.6)
        tongue(d, root, tip, width, wob * 0.85, col, power=0.72)
        if col in (bright, mid):
            spark_px(img, root[0] + (tip[0] - root[0]) * 0.62, root[1] + (tip[1] - root[1]) * 0.62, glow)

    # Organic dome bell with smooth wavy scalloped rim (no identical circles or rectangle face!).
    bw = 11.8 + pulse * 0.85
    bh = 10.6 - pulse * 0.55
    bell_pts = [
        (cx - bw, cy + 4.5),
        (cx - bw * 0.96, cy - bh * 0.25),
        (cx - bw * 0.62, cy - bh * 0.92),
        (cx, cy - bh * 1.1),
        (cx + bw * 0.62, cy - bh * 0.92),
        (cx + bw * 0.96, cy - bh * 0.25),
        (cx + bw, cy + 4.5),
    ]
    # Wavy scalloped underside.
    for i in range(5):
        u = 1.0 - (i + 0.5) / 5.0
        sx = cx - bw + u * (2.0 * bw)
        dip = 2.6 if i % 2 == 0 else 0.7
        bell_pts.append((sx, cy + 4.5 + dip + math.sin(math.tau * (ph + i * 0.2)) * 0.8))
    blob(d, bell_pts, fill=deep, samples=5)

    # Inner translucent layers + soft glow.
    blob(d, [
        (cx - bw * 0.82, cy + 2.5),
        (cx - bw * 0.74, cy - bh * 0.35),
        (cx - bw * 0.42, cy - bh * 0.78),
        (cx, cy - bh * 0.88),
        (cx + bw * 0.42, cy - bh * 0.78),
        (cx + bw * 0.74, cy - bh * 0.35),
        (cx + bw * 0.82, cy + 2.5),
        (cx, cy + 3.2),
    ], fill=mid, samples=5)

    blob(d, [
        (cx - bw * 0.58, cy - bh * 0.15),
        (cx - bw * 0.44, cy - bh * 0.66),
        (cx + bw * 0.08, cy - bh * 0.74),
        (cx + bw * 0.50, cy - bh * 0.46),
        (cx + bw * 0.42, cy - bh * 0.08),
    ], fill=bright, samples=4)

    # Soft specular crest.
    d.arc((cx - bw * 0.62, cy - bh * 0.86, cx + bw * 0.52, cy + 1), 205, 325, fill=glow, width=1)
    put_safe(img, cx - bw * 0.32, cy - bh * 0.68, pearl)
    put_safe(img, cx - bw * 0.2, cy - bh * 0.72, pearl)

    # Gentle dark inner bell shadow with expressive glowing crescent eyes.
    blob(d, [
        (cx - 4.4, cy + 1.8), (cx, cy + 0.6), (cx + 4.4, cy + 1.8),
        (cx + 3.2, cy + 4.8), (cx, cy + 5.2), (cx - 3.2, cy + 4.8),
    ], fill=deep, samples=4)
    if blink:
        d.line([(cx - 2.6, cy + 3.0), (cx - 1.0, cy + 3.0)], fill=cyan)
        d.line([(cx + 1.0, cy + 3.0), (cx + 2.6, cy + 3.0)], fill=cyan)
    else:
        put_safe(img, cx - 2.2, cy + 2.8, glow)
        put_safe(img, cx - 1.4, cy + 2.2, pearl)
        put_safe(img, cx + 1.6, cy + 2.2, pearl)
        put_safe(img, cx + 2.4, cy + 2.8, glow)

    # Delicate bioluminescent rim highlights following the scalloped edge.
    for i in range(5):
        sx = cx - bw * 0.7 + i * (bw * 0.35)
        sy = cy + 4.6 + (1.4 if i % 2 == 0 else -0.2)
        put_safe(img, sx, sy, cyan if i % 2 == 0 else glow)

    selout(img, ink, ink_lit)

    # Floating delicate water bubbles.
    for k in range(3):
        u = (ph + k * 0.33) % 1.0
        px = cx + math.sin(math.tau * (u + k * 0.2)) * 15.0 + drift * u * 0.8
        py = cy + 10 - u * 19
        put_safe(img, px, py, pearl if k == 0 else glow)
    return img


# ---------------------------------------------------------------------------
# 3. Aerokinesis — Sylph
# ---------------------------------------------------------------------------
def sylph(t, idle=False):
    ink = (28, 38, 64, 255)
    ink_lit = (78, 102, 144, 255)
    dim, mid, pale, white, cyan = (
        (86, 114, 158, 255), (144, 178, 218, 255), (212, 232, 248, 255),
        (248, 252, 255, 255), (176, 224, 255, 255),
    )
    img, d = canvas()
    ph = t / FRAMES
    if idle:
        bob = wave(t, 1) * 2.0
        beat = wave(t, 1, 0.1) * 0.5
        lean = 0.0
        blink = t in (8, 9)
    else:
        bob = wave(t, 1, 0.25) * 2.5
        beat = wave(t, 2, 0.0)
        lean = 3.5
        blink = False

    cx, cy = 30 + lean * 0.4, 24 + bob

    def gossamer_wing(angle_deg, length, width, fill, vein, rim_c):
        a = math.radians(angle_deg)
        ux, uy = math.cos(a), math.sin(a)
        nx, ny = -uy, ux
        r = (cx - 1.5, cy)
        pts = [
            r,
            (r[0] + ux * length * 0.35 + nx * width * 0.7, r[1] + uy * length * 0.35 + ny * width * 0.7),
            (r[0] + ux * length * 0.78 + nx * width * 0.95, r[1] + uy * length * 0.78 + ny * width * 0.95),
            (r[0] + ux * length, r[1] + uy * length),
            (r[0] + ux * length * 0.72 - nx * width * 0.45, r[1] + uy * length * 0.72 - ny * width * 0.45),
            (r[0] + ux * length * 0.30 - nx * width * 0.35, r[1] + uy * length * 0.30 - ny * width * 0.35),
        ]
        blob(d, pts, fill=fill, samples=4)
        d.line([r, (r[0] + ux * length * 0.85, r[1] + uy * length * 0.85)], fill=vein)
        d.line([r, (r[0] + ux * length * 0.58 + nx * width * 0.45,
                    r[1] + uy * length * 0.58 + ny * width * 0.45)], fill=rim_c)

    # Layered translucent double wings (lower pair + upper pair).
    gossamer_wing(158 + 14 * beat, 13.5, 4.4, dim, mid, pale)
    gossamer_wing(-116 - 18 * beat, 19.0, 5.8, dim, pale, white)
    gossamer_wing(-152 - 16 * beat, 21.0, 6.2, mid, white, cyan)

    # Swirling gossamer wind-tail ribbon streaming behind.
    tail_dx = -11.0 if idle else -17.0
    tongue(d, (cx - 1.5, cy + 5), (cx + tail_dx + wave(t, 1) * 2.5, cy + 17 + wave(t, 1, 0.3) * 1.6),
           5.8, 3.6 + wave(t, 1) * 1.2, mid)
    tongue(d, (cx + 1.0, cy + 5), (cx + tail_dx * 0.6 + wave(t, 1, 0.4) * 2.0, cy + 19),
           4.4, 2.2 - wave(t, 1) * 1.0, pale)

    # Slender graceful torso and tunic.
    blob(d, [
        (cx - 2.2, cy - 2.2), (cx + 2.5 + lean * 0.25, cy - 1.0),
        (cx + 2.0, cy + 4.5), (cx + 3.2, cy + 8.5),
        (cx - 3.5, cy + 8.0), (cx - 1.6, cy + 3.5),
    ], fill=pale, samples=4)
    # Reaching delicate arm.
    stroke_capsule(img, [
        (cx + 1.5, cy + 0.0),
        (cx + 5.0 + lean * 0.3, cy + 2.2),
        (cx + 9.0 + lean * 0.4, cy + 0.5 + wave(t, 1, 0.2) * 1.4),
    ], lambda u: 1.4 - 0.5 * u, lambda _u: white, samples=5)

    # Head with flowing wind-swept hair.
    blob(d, [
        (cx - 2.6, cy - 8.2), (cx + 2.8, cy - 9.0),
        (cx + 4.5, cy - 5.2), (cx + 2.8, cy - 1.8), (cx - 2.4, cy - 2.5),
    ], fill=white, samples=4)
    tongue(d, (cx - 0.5, cy - 8.0), (cx - (9.0 if idle else 13.5), cy - 3.0 + wave(t, 1, 0.2) * 2.2),
           4.6, -2.2, pale)
    if blink:
        d.line([(cx + 1, cy - 5), (cx + 3, cy - 5)], fill=dim)
    else:
        put_safe(img, cx + 2.4, cy - 5.2, dim)
        put_safe(img, cx + 2.8, cy - 5.8, cyan)

    selout(img, ink, ink_lit)

    # Soft breeze streaks and twinkles.
    for k in range(3):
        u = (ph + k / 3.0) % 1.0
        wx = cx - 5 - u * (15 if idle else 20)
        wy = cy - 6 + k * 8 + math.sin(math.tau * u) * 2.0
        d.line([(wx, wy), (wx + (3 if idle else 5), wy)], fill=pale if u < 0.6 else mid)
    spark_px(img, cx + 12, cy - 6 + wave(t, 2), white, pale if t % 3 == 0 else None)
    return img


# ---------------------------------------------------------------------------
# 4. Terramancy — Badger
# ---------------------------------------------------------------------------
def badger(t, idle=False):
    ink = (22, 16, 14, 255)
    ink_lit = (72, 56, 46, 255)
    fur_d, fur, fur_m, cream, cream_sh = (
        (46, 40, 42, 255), (76, 66, 64, 255), (114, 98, 88, 255),
        (228, 212, 186, 255), (176, 156, 132, 255),
    )
    claw, claw_hi = (168, 152, 136, 255), (224, 214, 198, 255)
    amber, gold, core = (218, 132, 34, 255), (255, 198, 72, 255), (255, 248, 206, 255)
    img, d = canvas()
    ph = t / FRAMES
    cx = 26
    if idle:
        bob = wave(t, 1) * 0.7
        head_bob = wave(t, 1, 0.25) * 0.85
        head_dx = 0.0
        rear_dy = 0.0
        front_dy = 0.0
        arch = 0.0
        stretch = 0.0
        blink = t in (9, 10)
    else:
        # Real badger bound / gallop: front pair reaches forward, back pair tucks and kicks.
        ph_rad = math.tau * ph
        gather = math.sin(ph_rad * 2.0 - math.pi * 0.5)
        arch = max(0.0, -gather) * 2.0
        stretch = max(0.0, gather) * 1.6
        pitch = math.sin(ph_rad)
        bob = -abs(math.sin(ph_rad)) * 1.8 - arch * 0.4
        rear_dy = pitch * 1.6
        front_dy = -pitch * 1.4
        head_bob = -pitch * 1.3 + 1.2
        head_dx = stretch * 0.9
        blink = False

    def paw(px, phase, col, big_claws=False):
        if idle:
            lift = 0.0
            stride = 0.0
            lean = 0.0
        else:
            s = math.sin(math.tau * (ph + phase))
            c = math.sin(math.tau * (ph + phase - 0.25))  # swings forward while lifted
            lift = max(0.0, s) * 3.6
            stride = c * 3.8
            lean = c * 2.2
        x = px + stride
        gy = GROUND - lift
        hip_x = px + stride * 0.35
        hip_y = gy - 7.8
        blob(d, [
            (hip_x - 2.8, hip_y),
            (hip_x + 2.8, hip_y),
            (x + 3.2 + lean * 0.2, gy - 2.2),
            (x + 2.8, gy),
            (x - 2.8, gy),
            (x - 3.0 + lean * 0.2, gy - 2.6),
        ], fill=col, samples=4)
        if big_claws:
            cy_off = -0.4 if stride > 0 else 0.0
            d.line([(x + 2.2, gy - 1.6 + cy_off), (x + 5.6, gy - 0.9 + cy_off)], fill=claw, width=1)
            d.line([(x + 2.4, gy - 0.5), (x + 6.0, gy + 0.1)], fill=claw_hi, width=1)
        else:
            put_safe(img, x + 2.0, gy - 0.8, claw)

    # Back legs (bound together, slight offset so both read clearly).
    paw(16, 0.54, fur_d, False)
    paw(19, 0.46, fur_m, False)

    # Stubby tufted tail flicking on the bound.
    by = 34 + bob
    tail_flick = 0.0 if idle else math.sin(math.tau * ph) * 2.2 - 1.2
    tongue(d, (cx - 12 - stretch * 0.4, by + 2 + rear_dy),
           (cx - 20 - stretch * 0.6, by + 0.5 + tail_flick + wave(t, 1, 0.3) * 0.8),
           5.2, 1.0, fur_d)
    tongue(d, (cx - 13 - stretch * 0.4, by + 1 + rear_dy),
           (cx - 19 - stretch * 0.6, by - 0.2 + tail_flick + wave(t, 1, 0.3) * 0.8),
           2.4, 0.8, cream_sh)

    # Low, muscular badger torso with spine flex.
    blob(d, [
        (cx - 14.0 - stretch * 0.6, by + 4.0 + rear_dy),
        (cx - 13.5 - stretch * 0.5, by - 2.5 + rear_dy),
        (cx - 6.0, by - 6.5 - arch),
        (cx + 4.5, by - 6.2 - arch * 0.6),
        (cx + 12.5 + stretch * 0.6, by - 2.5 + front_dy),
        (cx + 13.0 + stretch * 0.5, by + 5.5 + front_dy),
        (cx + 4.0, by + 8.5 - arch * 0.4),
        (cx - 7.0, by + 8.2 - arch * 0.4),
    ], fill=fur, samples=5)
    # Warm pale saddle stripe along upper back.
    blob(d, [
        (cx - 11.0 - stretch * 0.4, by - 1.8 + rear_dy),
        (cx - 5.5, by - 5.8 - arch),
        (cx + 4.0, by - 5.6 - arch * 0.6),
        (cx + 10.5 + stretch * 0.5, by - 2.0 + front_dy),
        (cx + 3.0, by - 0.5 - arch * 0.3),
        (cx - 6.0, by - 0.8 - arch * 0.3),
    ], fill=fur_m, samples=4)
    d.arc((cx - 12, by + 2, cx + 11, by + 10), 15, 165, fill=fur_d, width=2)

    # Rounded badger head with iconic pale blaze and dark eye mask.
    hx, hy = cx + 13.5 + head_dx, by + 0.2 + head_bob + front_dy * 0.5
    blob(d, [(hx - 3.5, hy - 5.5), (hx - 2.0, hy - 9.0), (hx + 1.0, hy - 6.2)], fill=fur_d, samples=3)
    put_safe(img, hx - 1.8, hy - 7.8, cream_sh)
    blob(d, [
        (hx - 4.5, hy - 3.8),
        (hx + 1.5, hy - 6.5),
        (hx + 7.5, hy - 3.8),
        (hx + 11.8, hy - 0.8),
        (hx + 11.0, hy + 2.5),
        (hx + 5.0, hy + 5.0),
        (hx - 3.8, hy + 4.5),
    ], fill=cream, samples=5)
    blob(d, [
        (hx - 1.5, hy - 3.2),
        (hx + 4.5, hy - 2.6),
        (hx + 7.8, hy - 0.2),
        (hx + 4.5, hy + 2.6),
        (hx - 2.0, hy + 2.2),
    ], fill=fur_d, samples=4)
    blob(d, [(hx - 6.0, hy - 4.2), (hx - 4.2, hy - 8.2), (hx - 1.2, hy - 4.8)], fill=fur_d, samples=3)
    put_safe(img, hx - 4.0, hy - 7.0, cream)
    d.ellipse((hx + 9.5, hy - 1.6, hx + 12.2, hy + 1.0), fill=ink)
    put_safe(img, hx + 10.6, hy - 1.0, fur_m)
    if blink:
        d.line([(hx + 2.2, hy - 0.4), (hx + 4.8, hy - 0.4)], fill=cream_sh)
    else:
        d.line([(hx + 2.2, hy - 1.2), (hx + 4.8, hy - 0.8)], fill=gold)
        put_safe(img, hx + 3.4, hy - 1.2, core)

    # Front paws (bound together, big digging claws reaching forward).
    paw(31, 0.05, fur_d, True)
    paw(34, 0.97, fur_m, True)

    selout(img, ink, ink_lit)

    # Dirt puffs kicking off the rear paws during push-off.
    if not idle and t in (1, 2, 7, 8):
        put_safe(img, 11 - (t % 2) * 2, GROUND - 1 - (t % 2), fur_m)
        put_safe(img, 9 - (t % 2) * 2, GROUND - 2 - (t % 2), amber)
    return img


# ---------------------------------------------------------------------------
# 5. Druidry — Mandrake
# ---------------------------------------------------------------------------
def mandrake(t, idle=False):
    ink = (26, 18, 12, 255)
    ink_lit = (74, 54, 34, 255)
    bark_d, bark, root, root_hi = (
        (78, 50, 28, 255), (124, 84, 48, 255), (176, 134, 78, 255), (226, 192, 126, 255),
    )
    leaf_d, leaf, leaf_hi, bud, spore = (
        (32, 86, 40, 255), (58, 144, 62, 255), (132, 224, 114, 255),
        (244, 202, 88, 255), (222, 255, 174, 255),
    )
    img, d = canvas()
    ph = t / FRAMES
    cx = 28

    if idle:
        # Feet planted firmly on GROUND; gentle swaying breathe & blink.
        air = 0.0
        squat = 0.5 + 0.5 * wave(t, 1)
        sway_x = wave(t, 1, 0.15) * 1.0
        base = GROUND
        body_h = 15.0 - squat * 1.2
        body_w = 8.2 + squat * 0.6
        blink = t in (9, 10)
    else:
        # Lively hop with anticipation squat, launch stretch, peak tuck, landing squash.
        s = math.sin(math.tau * ph)
        air = max(0.0, s)
        squat = max(0.0, -s)
        sway_x = 0.0
        base = GROUND - round(7.5 * air)  # plenty of headroom inside H=52!
        body_h = 14.5 - 2.6 * squat + 2.4 * air
        body_w = 8.0 + 1.8 * squat - 0.9 * air
        blink = False

    top = base - 5.0 - body_h
    head_cx = cx + sway_x

    # Lush multi-blade swaying leaf crown (well inside frame bounds!).
    crown = [
        (-13, -4, 6.2, leaf_d, 0.0),
        (-7, -10, 6.8, leaf, 0.18),
        (1, -11, 6.5, leaf, 0.34),
        (8, -10, 6.4, leaf, 0.52),
        (13, -4, 5.8, leaf_d, 0.70),
    ]
    for lx, ly, w, col, lag in crown:
        sway = wave(t, 1, lag) * (1.8 if idle else 2.6)
        tip = (head_cx + lx + sway, top + ly + 3.2 * air - 1.5 * squat)
        tongue(d, (head_cx + lx * 0.2, top + 2.0), tip, w, 2.0 if lx < 0 else -2.0, col, power=0.68)
        d.line([(head_cx + lx * 0.2, top + 1.0),
                ((head_cx + lx * 0.2 + tip[0]) * 0.5, (top + 1.0 + tip[1]) * 0.5)], fill=leaf_hi)

    # Golden bud on a curved stem (stays comfortably below y=3).
    bx = head_cx + wave(t, 1, 0.1) * 1.6
    by = max(6.0, top - 7.0 + 2.0 * air - 1.2 * squat)
    d.line([(head_cx, top + 1.0), (bx, by)], fill=leaf_hi, width=1)
    d.ellipse((bx - 2.2, by - 2.2, bx + 2.2, by + 2.2), fill=bud)
    put_safe(img, bx - 0.5, by - 1.0, spore)

    # Organic forked root legs (planted on GROUND when idle; kicking/tucked on hop).
    tuck = 3.2 * air
    splay = 1.6 * squat if not idle else 0.0
    tongue(d, (cx - 3.6, base - 9.0), (cx - 7.8 - splay, base - tuck), 6.2, 1.8, bark, power=0.65)
    tongue(d, (cx + 3.6, base - 9.0), (cx + 7.8 + splay, base - tuck * 0.6), 6.2, -1.8, root, power=0.65)

    # Bulbous root body.
    blob(d, [
        (head_cx - body_w, top + body_h * 0.55),
        (head_cx - body_w * 0.85, top + 2.0),
        (head_cx, top - 0.5),
        (head_cx + body_w * 0.85, top + 2.0),
        (head_cx + body_w, top + body_h * 0.55),
        (head_cx + body_w * 0.65, base - 5.0),
        (head_cx, base - 4.0),
        (head_cx - body_w * 0.65, base - 5.0),
    ], fill=root, samples=5)
    # Warm shaded belly & bark texture strokes.
    d.arc((head_cx - body_w + 1, top + 4, head_cx + body_w - 1, base - 4), 20, 165, fill=bark, width=2)
    d.line([(head_cx - 4.5, top + 10.5), (head_cx - 1.5, top + 10.8)], fill=bark_d)
    d.line([(head_cx + 1.5, base - 7.5), (head_cx + 4.2, base - 7.8)], fill=bark_d)
    # Top-left soft highlight.
    d.arc((head_cx - body_w + 1.5, top + 1, head_cx + body_w - 2, base - 8), 195, 290, fill=root_hi, width=1)

    # Expressive little root arms.
    arm_y = top + 6.5 - (6.0 * air if not idle else -wave(t, 1, 0.3) * 1.6) + 1.5 * squat
    stroke_capsule(img, [
        (head_cx - body_w + 1, top + 6.5),
        (head_cx - body_w - 3.0, (top + 6.5 + arm_y) * 0.5),
        (head_cx - body_w - 5.5, arm_y),
    ], lambda u: 1.8 - 0.6 * u, lambda _u: bark, samples=4)
    stroke_capsule(img, [
        (head_cx + body_w - 1, top + 6.5),
        (head_cx + body_w + 3.0, (top + 6.5 + arm_y) * 0.5),
        (head_cx + body_w + 5.5, arm_y - 0.8),
    ], lambda u: 1.8 - 0.6 * u, lambda _u: root, samples=4)

    # Leaf collar framing the head.
    blob(d, [
        (head_cx - 6.5, top + 1.5), (head_cx - 2.0, top + 3.5),
        (head_cx + 2.0, top + 1.5), (head_cx + 6.5, top + 2.2),
        (head_cx + 4.5, top + 0.0), (head_cx - 4.5, top + 0.0),
    ], fill=leaf, samples=3)

    # Cute expressive face.
    if blink:
        d.line([(head_cx - 4.0, top + 5.8), (head_cx - 1.5, top + 5.8)], fill=ink)
        d.line([(head_cx + 1.8, top + 5.8), (head_cx + 4.2, top + 5.8)], fill=ink)
    else:
        d.ellipse((head_cx - 4.0, top + 4.2, head_cx - 1.4, top + 7.0), fill=ink)
        d.ellipse((head_cx + 1.8, top + 4.2, head_cx + 4.4, top + 7.0), fill=ink)
        eye_c = spore if (air > 0.25 or idle) else leaf_hi
        put_safe(img, head_cx - 3.0, top + 4.9, eye_c)
        put_safe(img, head_cx + 2.8, top + 4.9, eye_c)
    mouth_h = 1.6 if idle else (1.8 + 2.4 * air)
    d.ellipse((head_cx - 1.2, top + 7.8, head_cx + 1.6, top + 7.8 + mouth_h), fill=ink)

    selout(img, ink, ink_lit)

    # Soft floating pollen spores.
    for k in range(3):
        su = (ph + k * 0.33) % 1.0
        sx = head_cx - 10 + k * 10 + math.sin(math.tau * (su + k * 0.2)) * 2.5
        sy = max(4.0, top - 3.0 - su * 9.0)
        put_safe(img, sx, sy, spore if su < 0.6 else leaf_hi)
    return img


# ---------------------------------------------------------------------------
# 6. Umbramancy — Raven
# ---------------------------------------------------------------------------
def raven(t, idle=False):
    ink = (10, 8, 18, 255)
    ink_lit = (58, 42, 92, 255)
    void, shade, plum, violet, rim_hi, eye = (
        (22, 16, 36, 255), (42, 28, 66, 255), (76, 48, 114, 255),
        (134, 90, 196, 255), (204, 164, 250, 255), (244, 218, 255, 255),
    )
    beak_d, beak, beak_hi = (56, 46, 74, 255), (92, 78, 118, 255), (162, 144, 194, 255)
    img, d = canvas()
    ph = t / FRAMES
    if idle:
        bob = wave(t, 1) * 1.4
        flap = wave(t, 1, 0.1) * 0.42
        blink = t in (9, 10)
    else:
        bob = wave(t, 1, 0.25) * 2.4
        flap = wave(t, 1, 0.0)
        blink = False

    cx, cy = 28, 27 + bob

    # Layered fanned wedge tail feathers.
    for i, ang in enumerate((-18, -4, 12)):
        ra = math.radians(180 + ang)
        tx = cx - 9 + math.cos(ra) * 11
        ty = cy + 1 + math.sin(ra) * 6 + bob * 0.3
        tongue(d, (cx - 6, cy + 1), (tx, ty), 4.6, 1.0, void if i == 1 else shade, power=0.6)
    d.line([(cx - 8, cy - 1), (cx - 19, cy - 2 + bob * 0.3)], fill=violet)

    # Back wing (swept silhouette behind body).
    bw_y = cy - 4.0 - flap * (4.0 if idle else 11.5)
    draw_wing_membrane(
        d, (cx + 1, cy - 2),
        [
            (cx - 5, bw_y - 3),
            (cx - 12, bw_y),
            (cx - 14, bw_y + 4),
        ],
        void, plum, violet, plum,
    )

    # Sleek teardrop corvid body (no flat polygon).
    blob(d, [
        (cx - 10.5, cy + 1.0),
        (cx - 4.0, cy - 4.5),
        (cx + 5.5, cy - 4.5),
        (cx + 10.5, cy - 1.5),
        (cx + 8.5, cy + 4.0),
        (cx + 1.5, cy + 6.0),
        (cx - 7.0, cy + 3.8),
    ], fill=shade, samples=5)
    # Soft violet breast sheen.
    blob(d, [
        (cx + 3.0, cy - 2.0), (cx + 9.0, cy - 1.0),
        (cx + 7.5, cy + 3.5), (cx + 2.5, cy + 3.0),
    ], fill=plum, samples=4)

    # Tucked curved talons.
    d.line([(cx - 2, cy + 5), (cx - 5, cy + 8.5), (cx - 6.5, cy + 8.5)], fill=beak, width=1)
    d.line([(cx + 1, cy + 5), (cx - 1, cy + 8.5), (cx - 2.5, cy + 8.5)], fill=beak, width=1)

    # Rounded sleek head with subtle nape crest tuft.
    blob(d, [
        (cx + 4.0, cy - 6.0),
        (cx + 6.0, cy - 10.2),
        (cx + 11.0, cy - 9.8),
        (cx + 13.5, cy - 6.0),
        (cx + 11.5, cy - 1.8),
        (cx + 5.8, cy - 2.0),
    ], fill=shade, samples=4)
    # Feathered neck ruff.
    tongue(d, (cx + 5.0, cy - 9.0), (cx + 1.5, cy - 10.5), 2.8, 0.8, plum)

    # Sleek curved pointed raven beak (NOT a huge flat block!).
    blob(d, [
        (cx + 12.2, cy - 7.6),
        (cx + 17.5, cy - 6.4),
        (cx + 20.6, cy - 4.0),
        (cx + 17.2, cy - 3.6),
        (cx + 12.2, cy - 3.6),
    ], fill=beak, samples=4)
    d.line([(cx + 12.5, cy - 7.4), (cx + 18.0, cy - 6.0)], fill=beak_hi)
    d.line([(cx + 13.0, cy - 4.6), (cx + 19.6, cy - 4.2)], fill=beak_d)

    # Almond glowing violet eye (not a square block!) with glint & blink.
    if blink:
        d.line([(cx + 8.5, cy - 6.0), (cx + 11.2, cy - 6.0)], fill=ink)
    else:
        d.line([(cx + 8.6, cy - 6.5), (cx + 11.2, cy - 6.2)], fill=violet)
        d.line([(cx + 9.0, cy - 5.6), (cx + 11.2, cy - 5.6)], fill=eye)
        put_safe(img, cx + 10.0, cy - 6.2, (255, 248, 255, 255))

    # Front feathered wing with distinct spread primary tips.
    wy_mid = cy - 4.5 + flap * (4.0 if idle else 9.5)
    wy_tip = cy - 7.0 + flap * (5.5 if idle else 13.5)
    draw_wing_membrane(
        d, (cx + 2.5, cy - 1.5),
        [
            (cx - 2.0, wy_mid - 1.0),
            (cx - 10.0, wy_tip),
            (cx - 17.0, wy_tip + 2.5),
            (cx - 15.0, wy_tip + 6.0),
            (cx - 11.0, wy_mid + 5.5),
        ],
        shade, plum, violet, violet,
    )
    # Subtle primary feather shading.
    for k in range(3):
        fx = cx - 9.5 - k * 2.8
        fy = wy_tip + 1.5 + k * 2.0
        d.line([(fx, fy), (fx - 4.5, fy + 3.0)], fill=void if k > 0 else plum)

    selout(img, ink, ink_lit)

    # Trailing shadow feather wisps.
    for k in range(3):
        u = (ph + k * 0.33) % 1.0
        put_safe(img, cx - 12 - u * 11, cy - 2 + k * 4 - u * 3, rim_hi if u < 0.45 else violet)
    return img


# ---------------------------------------------------------------------------
# 7. Necromancy — Corpse Candle
# ---------------------------------------------------------------------------
def corpse_candle(t, idle=False):
    ink = (30, 6, 14, 255)
    ink_lit = (92, 14, 30, 255)
    deep, red, bright, hot, bone, bone_sh, hollow, ember = (
        (86, 10, 26, 255), (156, 18, 42, 255), (212, 34, 58, 255),
        (255, 118, 92, 255), (236, 218, 198, 255), (188, 160, 144, 255),
        (48, 6, 16, 255), (255, 196, 152, 255),
    )
    img, d = canvas()
    ph = t / FRAMES
    if idle:
        bob = wave(t, 1) * 1.8
        lean = 0.0
        skull_bob = wave(t, 1, 0.25) * 0.9
    else:
        bob = wave(t, 1, 0.2) * 2.2
        lean = -6.5
        skull_bob = wave(t, 1, 0.1) * 1.2

    cx, cy = 28 + (0 if idle else 2), 31 + bob

    # Multi-layered organic flickering flame tongues.
    layers = (
        (deep, 1.08, 16.0, 25.0, 0.0),
        (red, 0.92, 13.0, 21.5, 0.12),
        (bright, 0.72, 10.0, 17.0, 0.24),
        (hot, 0.44, 6.2, 10.5, 0.36),
    )
    for col, grow, width, height, lag in layers:
        tip = (
            cx + lean * grow + wave(t, 1, lag) * 3.0,
            cy - height + wave(t, 2, lag) * 1.8,
        )
        tongue(d, (cx, cy + 1.5), tip, width, wave(t, 1, lag + 0.3) * 3.2, col, power=0.72)
        r = width * 0.44 + 0.6
        d.ellipse((cx - r, cy - r * 0.8 + 1.5, cx + r, cy + r * 0.8 + 1.5), fill=col)

    # Small side flame wisp licking upward.
    wisp_side = -1 if t % 4 < 2 else 1
    tongue(
        d, (cx + wisp_side * 5.0, cy - 1.5),
        (cx + wisp_side * 7.5 + lean * 0.4, cy - 11.5 - (t % 3) * 1.5),
        3.2, wisp_side * 1.8, bright,
    )

    # Sculpted small gothic skull bobbing independently inside the flame.
    sx = cx + (0.0 if idle else 1.5)
    sy = cy - 1.5 + skull_bob
    blob(d, [
        (sx - 4.2, sy - 2.0),
        (sx - 3.6, sy - 5.2),
        (sx, sy - 6.0),
        (sx + 3.8, sy - 5.0),
        (sx + 4.4, sy - 1.8),
        (sx + 3.0, sy + 1.5),
        (sx + 2.2, sy + 3.6),
        (sx - 2.2, sy + 3.6),
        (sx - 3.2, sy + 1.2),
    ], fill=bone, samples=4)
    # Subtle cheekbone shading.
    d.line([(sx - 3.2, sy + 1.0), (sx - 2.0, sy + 3.2)], fill=bone_sh)
    d.line([(sx + 3.2, sy + 1.0), (sx + 2.0, sy + 3.2)], fill=bone_sh)
    # Shadowed eye sockets with pulsing crimson pinpoints.
    d.ellipse((sx - 2.6, sy - 2.2, sx - 0.6, sy - 0.2), fill=hollow)
    d.ellipse((sx + 0.8, sy - 2.2, sx + 2.8, sy - 0.2), fill=hollow)
    if t % 6 in (1, 2, 3, 4):
        put_safe(img, sx - 1.4, sy - 1.2, bright)
        put_safe(img, sx + 2.0, sy - 1.2, bright)
    # Nose & jaw teeth notches.
    put_safe(img, sx + 0.1, sy + 0.8, hollow)
    put_safe(img, sx - 1.0, sy + 2.9, hollow)
    put_safe(img, sx + 1.0, sy + 2.9, hollow)

    # Dark gothic selective outline (matching the other 6 familiars!).
    selout(img, ink, ink_lit)

    # Soft dripping blood-light droplets below the candle.
    for k in range(3):
        u = (ph + k / 3.0) % 1.0
        dx = cx - 6.0 + k * 6.0 + lean * 0.2 * u
        dy = min(H - 3, cy + 7.5 + u * 10.0)
        put_safe(img, dx, dy, ember if u < 0.28 else (bright if u < 0.65 else red))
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

# The bands' colors: SpellData.SCHOOL_COLORS pushed further apart, as paint on metal has no glow
# to tell them by.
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


def check_bounds(img, name, row, frame_idx):
    """Ensure nothing clips past the edge of a frame."""
    bbox = img.getbbox()
    if bbox is None:
        return
    x0, y0, x1, y1 = bbox
    if x0 < 1 or y0 < 1 or x1 > W - 1 or y1 > H - 1:
        print(f"WARNING clip risk: {name} {row} frame {frame_idx} bbox={bbox} in {W}x{H}")


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, draw in (
        ("fire_drake", drake), ("water_jelly", jelly), ("air_sylph", sylph),
        ("earth_badger", badger), ("flora_mandrake", mandrake), ("shadow_raven", raven),
        ("blood_corpse_candle", corpse_candle),
    ):
        sheet = Image.new("RGBA", (W * FRAMES, H * 2), (0, 0, 0, 0))
        for t in range(FRAMES):
            move_f = draw(t, idle=False)
            idle_f = draw(t, idle=True)
            check_bounds(move_f, name, "move", t)
            check_bounds(idle_f, name, "idle", t)
            sheet.paste(move_f, (W * t, 0))
            sheet.paste(idle_f, (W * t, H))
        path = os.path.join(OUT, "%s.png" % name)
        sheet.save(path)
        print("wrote", path)
    write_bells()


if __name__ == "__main__":
    main()
