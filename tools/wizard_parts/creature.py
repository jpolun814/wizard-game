"""What the drawn creatures' scripts (skeleton.py, knight.py, bear.py, giant.py, goblin.py, sentinel.py) share: making the game's files of their frames, laid out as a wizard
part's are (see atlas.py). Each script draws its own creature.

    art_source/mob_sheets/<name>/sheet.png       every frame, in a grid
    art_source/mob_sheets/<name>/manifest.json   frame size, animations, and the folder under art/ the creature lives in
    art_source/mob_sheets/<name>/<name>.json     the frame table (Aseprite's "JSON hash")
    art/<folder>/<name>.png                      the trimmed atlas the game ships

tools/make_part_frames.gd then makes art/<folder>/<name>.res (SpriteFrames). rebuild_all.py runs them all. None of the output is in the repository."""
import json
import math
import os

import numpy as np
from PIL import Image, ImageFilter

import atlas
import rig
from rig import CX, GY, hexc

COLUMNS = 7


class Form:
    """One smooth mass: tapered limbs blended by the quadratic smooth minimum of their distance fields (https://iquilezles.org/articles/smin/) and then lit
    as a single surface, so no joint shows a seam. For flesh and fur; hard things (bone, plate) are painted piece by piece with rig.Canvas."""

    def __init__(self):
        self.d = np.full(rig.xx.shape, 1e3)

    def add(self, a, b, ra, rb=None, k=3.0):
        """A limb from a to b, its radius going from ra to rb, melted into what is there over about k pixels."""
        rb = ra if rb is None else rb
        dx, dy = b[0] - a[0], b[1] - a[1]
        t = np.clip(((rig.xx - a[0]) * dx + (rig.yy - a[1]) * dy) / max(dx * dx + dy * dy, 1e-6), 0, 1)
        d = np.hypot(rig.xx - a[0] - t * dx, rig.yy - a[1] - t * dy) - (ra + (rb - ra) * t)
        h = np.maximum(k - np.abs(self.d - d), 0) / max(k, 1e-6)
        self.d = np.minimum(self.d, d) - h * h * k * 0.25
        return self

    def paint(self, cv, tones, depth=7.0, line=False, melt=None, bias=0.0):
        """tones: five colors, lightest to the outline's. line: part it from what it covers with a dark edge, except within melt = (point, radius), where it
        grows out of what is under it."""
        m = self.d <= 0.0
        if not m.any():
            return
        inside = np.clip(-self.d / depth, 0, 1)
        height = np.sqrt(1 - (1 - inside) ** 2) * depth * 0.8
        gy, gx = (g * rig.K for g in np.gradient(height))  # (a slope per unit of the design, however fine the grid)
        norm = np.sqrt(gx * gx + gy * gy + 1)
        lit = (gx * 0.35 + gy * 0.70 + 0.62) / norm + bias  # the light comes from above and behind the face, as the wizards' does (rig.LIGHT)
        level = np.where(lit > 0.91, 0, np.where(lit > 0.55, 1, np.where(lit > 0.20, 2, 3))).astype(np.uint8)
        level = np.array(Image.fromarray(level).filter(ImageFilter.ModeFilter(2 * rig.K + 1)))  # no stray single pixels
        before = cv.px[..., 3] > 0
        for i in range(4):
            sel = m & (level == i)
            cv.px[sel, :3] = tones[i]
            cv.px[sel, 3] = 255
        cv.edge[m] = tones[4]
        if line:
            core = m.copy()
            core[1:, :] &= m[:-1, :]
            core[:-1, :] &= m[1:, :]
            core[:, 1:] &= m[:, :-1]
            core[:, :-1] &= m[:, 1:]
            edge = m & ~core & before
            if melt is not None:
                edge &= np.hypot(rig.xx - melt[0][0], rig.yy - melt[0][1]) > melt[1]
            cv.px[edge, :3] = tones[4]


def tones(*colors):
    return [hexc(c) for c in colors]


def along(a, deg, length):
    """From a point, `length` along an angle: 0 points down, + swings forward."""
    r = math.radians(deg)
    return (a[0] + math.sin(r) * length, a[1] + math.cos(r) * length)


def add(a, dx, dy):
    return (a[0] + dx, a[1] + dy)


def mix(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def streak(cv, c, radius, from_deg, to_deg, color=(235, 232, 245), width=2):
    """The air cut by a blade or claws: an arc that brightens toward its end, only where nothing is drawn."""
    fine, width = rig.K, width * rig.K
    for i in range(60 * fine + 1):
        t = i / (60 * fine)
        for k in range(width + 1):
            if k == width and t < 0.5:
                continue
            x, y = along(c, from_deg + (to_deg - from_deg) * t, radius - (k if k < width else width + 1) / fine)
            x, y = int(round(x * fine)), int(round(y * fine))
            if 0 <= x < cv.px.shape[1] and 0 <= y < cv.px.shape[0] and cv.px[y, x, 3] == 0:
                cv.px[y, x] = (*color, int(40 + 190 * t) if k < width else int(110 * t))


def frame_of(cv, size):
    """The creature's frame cut from the canvas: its feet on the bottom edge, the canvas's middle in the middle."""
    w, h = size
    left, bottom = CX * rig.K - w // 2, (GY + 1) * rig.K
    return cv.image().crop((left, bottom - h, left + w, bottom))


def build(name, folder, size, animations, poses, render):
    """animations: name -> (frames a second, loops). poses: name -> list of poses. render(pose) -> a frame of `size`."""
    w, h = size
    frames, table = [], {}
    for anim, pose_list in poses.items():
        fps, loop = animations[anim]
        table[anim] = dict(start=len(frames), count=len(pose_list), fps=fps, loop=loop)
        frames += [render(p) for p in pose_list]
    manifest = dict(folder=folder, frame_size=[w, h], columns=COLUMNS, frame_count=len(frames), animations=table)
    sheet = Image.new("RGBA", (w * COLUMNS, h * -(-len(frames) // COLUMNS)), (0, 0, 0, 0))
    for k, frame in enumerate(frames):
        sheet.paste(frame, ((k % COLUMNS) * w, (k // COLUMNS) * h))
    source = os.path.join(atlas.GAME, "art_source", "mob_sheets", name)
    out = os.path.join(atlas.GAME, "art", *folder.split("/"))
    os.makedirs(source, exist_ok=True)
    os.makedirs(out, exist_ok=True)
    sheet.save(os.path.join(source, "sheet.png"))
    json.dump(manifest, open(os.path.join(source, "manifest.json"), "w"), indent=1)
    # a clear pixel is kept round each picture: the creatures' shader draws their outline in it
    packed, places = atlas.pack(np.array(sheet), manifest, border=1)
    image = os.path.join(out, name + ".png")
    if not os.path.exists(image + ".import"):
        open(image + ".import", "w").write(atlas.IMPORT)
    Image.fromarray(packed).save(image)
    json.dump(atlas.table(name, packed, places, manifest), open(os.path.join(source, name + ".json"), "w"), separators=(",", ":"))
    print("%s: %d frames, atlas %d x %d" % (name, len(frames), packed.shape[1], packed.shape[0]))
