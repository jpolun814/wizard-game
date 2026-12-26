"""The pixel-art rig the drawings here share: a canvas (254x138 unless changed), shaded shapes, and a figure's pose, facing right,
feet on y=GY."""
import math
import numpy as np
from PIL import Image, ImageDraw

W, H = 254, 138
CX, GY = 127, 137
yy, xx = np.mgrid[0:H, 0:W]
K = 1  # pixels to a unit of the design: see fine()
LIGHT = np.array([-0.55, -0.83])


def hexc(s):
    s = s.lstrip("#")
    return tuple(int(s[i:i + 2], 16) for i in (0, 2, 4))


def ramp(*cols):
    return [hexc(c) for c in cols]


# hi, mid, dark, deep
BOOT = ramp("#6c4429", "#4b2c18", "#33190c", "#1e1006")
GOLD = ramp("#fff0a0", "#f0c35a", "#c08a30", "#7a4a18")
ORB = ramp("#fffbe0", "#ffc84a", "#ff8a22", "#b03a10")


def fine(k):
    """Draws the same design with k pixels to each of its units: shapes are given in the same numbers and come out with k times the detail. For a
    picture the game shows large, which is drawn that large and never enlarged."""
    global K, xx, yy
    K = k
    yy, xx = np.mgrid[0:H, 0:W] if k == 1 else (np.mgrid[0:H * k, 0:W * k] + 0.5) / k - 0.5


class Canvas:
    def __init__(self):
        self.px = np.zeros((H * K, W * K, 4), np.uint8)
        self.edge = np.zeros((H * K, W * K, 3), np.uint8)
        self.glows = []

    # ---- masks -------------------------------------------------------
    @staticmethod
    def capsule(a, b, r):
        ax, ay = a
        bx, by = b
        dx, dy = bx - ax, by - ay
        L2 = dx * dx + dy * dy
        if L2 < 1e-6:
            t = np.zeros_like(xx, float)
        else:
            t = np.clip(((xx - ax) * dx + (yy - ay) * dy) / L2, 0, 1)
        px_, py_ = ax + t * dx, ay + t * dy
        ox, oy = xx - px_, yy - py_
        d = np.sqrt(ox * ox + oy * oy)
        m = d <= r
        s = (ox * LIGHT[0] + oy * LIGHT[1]) / max(r, 0.5)
        return m, s

    @staticmethod
    def ellipse(c, rx, ry, rot=0.0):
        cr, sr = math.cos(rot), math.sin(rot)
        ox, oy = xx - c[0], yy - c[1]
        u = (ox * cr + oy * sr) / rx
        v = (-ox * sr + oy * cr) / ry
        m = u * u + v * v <= 1.0
        s = (ox * LIGHT[0] + oy * LIGHT[1]) / max(rx, ry)
        return m, s

    @staticmethod
    def poly(pts):
        im = Image.new("L", (W * K, H * K), 0)
        ImageDraw.Draw(im).polygon([(float(x) * K + (K - 1) / 2, float(y) * K + (K - 1) / 2) for x, y in pts], fill=255)
        m = np.array(im) > 0
        cx = sum(p[0] for p in pts) / len(pts)
        cy = sum(p[1] for p in pts) / len(pts)
        R = max(max(p[0] for p in pts) - min(p[0] for p in pts),
                max(p[1] for p in pts) - min(p[1] for p in pts)) / 2 + 1e-3
        s = ((xx - cx) * LIGHT[0] + (yy - cy) * LIGHT[1]) / R
        return m, s

    # ---- painting ----------------------------------------------------
    def paint(self, ms, rmp, hi=0.42, lo=-0.2, inner_outline=True, bias=0.0):
        m, s = ms
        if not m.any():
            return
        s = s + bias
        before = self.px[..., 3] > 0
        lvl = np.where(s > hi, 0, np.where(s > lo, 1, 2))
        for i in range(3):
            sel = m & (lvl == i)
            self.px[sel, :3] = rmp[i]
            self.px[sel, 3] = 255
        self.edge[m] = rmp[3]
        if inner_outline:
            er = m.copy()
            er[1:, :] &= m[:-1, :]
            er[:-1, :] &= m[1:, :]
            er[:, 1:] &= m[:, :-1]
            er[:, :-1] &= m[:, 1:]
            b = m & ~er & before
            self.px[b, :3] = rmp[3]

    def dot(self, x, y, col, a=255):
        x, y = int(round(x)) * K, int(round(y)) * K
        if 0 <= x < W * K and 0 <= y < H * K:
            self.px[y:y + K, x:x + K] = (*col, a)
            self.edge[y:y + K, x:x + K] = col

    def finish_outline(self):
        a = self.px[..., 3] > 0
        n = np.zeros_like(a)
        n[1:, :] |= a[:-1, :]
        n[:-1, :] |= a[1:, :]
        n[:, 1:] |= a[:, :-1]
        n[:, :-1] |= a[:, 1:]
        ring = n & ~a
        # colour from neighbours' edge colour
        e = self.edge.astype(int)
        acc = np.zeros((*a.shape, 3), int)
        cnt = np.zeros(a.shape, int)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            sa = np.roll(a, (dy, dx), (0, 1))
            se = np.roll(e, (dy, dx), (0, 1))
            acc += se * sa[..., None]
            cnt += sa
        cnt = np.maximum(cnt, 1)
        col = (acc // cnt[..., None]).astype(np.uint8)
        self.px[ring, :3] = col[ring]
        self.px[ring, 3] = 255
        self.apply_glows()

    def glow_disc(self, c, r, col, a):
        self.glows.append((c, r, col, a))

    def apply_glows(self):
        for c, r, col, a in self.glows:
            d = np.sqrt((xx - c[0]) ** 2 + (yy - c[1]) ** 2)
            m = (d <= r) & (self.px[..., 3] < a)
            self.px[m, :3] = col
            self.px[m, 3] = a

    def tint(self, col, amt):
        m = self.px[..., 3] > 0
        for i in range(3):
            ch = self.px[..., i].astype(float)
            self.px[..., i] = np.where(m, ch * (1 - amt) + col[i] * amt, ch).astype(np.uint8)

    def image(self):
        return Image.fromarray(self.px, "RGBA")


# ---------------------------------------------------------------- math
def add(a, b, k=1.0):
    return (a[0] + b[0] * k, a[1] + b[1] * k)


def ik(root, target, l1, l2, bend):
    dx, dy = target[0] - root[0], target[1] - root[1]
    d = math.hypot(dx, dy)
    d = min(max(d, abs(l1 - l2) + 0.01), l1 + l2 - 0.01)
    ux, uy = dx / (math.hypot(dx, dy) or 1), dy / (math.hypot(dx, dy) or 1)
    a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    h = math.sqrt(max(0, l1 * l1 - a * a))
    mid = (root[0] + ux * a, root[1] + uy * a)
    knee = (mid[0] - uy * h * bend, mid[1] + ux * h * bend)
    end = (root[0] + ux * d, root[1] + uy * d)
    return knee, end


def lerp(a, b, t):
    return a + (b - a) * t


# ---------------------------------------------------------------- the wizard
LEG1, LEG2 = 15.2, 15.2
PH_ADJ = 1.6
FOOT = 5.0
ARM1, ARM2 = 11.0, 11.0


def default_pose():
    return dict(
        px=0.0, ph=28.5, lean=4.0, head=0.0,           # pelvis offset x, height above ground, torso lean, head tilt
        fn=(4, 0), ff=(-4, 0),                          # near/far foot targets (x rel CX, height above ground)
        fn_ang=0.0, ff_ang=0.0,                         # foot pitch (deg, + = toes up)
        hn=None, hf=None,                               # hand targets, world offsets rel. CX,GY (x, height)
        staff=None,                                     # dict(base=(x,h), ang=deg, grip=0.45) or dict(hand='near',ang=..)
        sway=0.0, book=0.0, beard=0.0, flash=0.0,
        fx=None, hat_tip=0.0, lying=False,
    )
