"""The book's own casting (Floating Tome): the grimoire rises open in front of the wizard while pages turn by themselves and school-colored runes glow,
then snaps forward to blast straight out of the open spread at chest height."""
import math

from anims import S, default_pose, kf

TAU = 2 * math.pi
HOVER = (28.0, 43.0)  # right in front of the chest, near body center (39 px)


def _stance(breath):
    p = default_pose()
    p.update(ph=29.2 + 0.4 * breath, lean=2 + 0.6 * breath, head=-2, fn=(10, 0), ff=(-8, 0), fn_ang=3,
             staff=S(88, hand=(10, 2 + 0.4 * breath), grip=0.5), sway=1.0 * breath, beard=0.6 * breath, hat_tip=0.6 * breath)
    p["hf"] = (17, 36 + 1.0 * breath)
    return p


def lift(i):  # (once) the tome floats out and opens
    k = [0.25, 0.6, 0.9][i]
    p = _stance(0.0)
    at = (17 + (HOVER[0] - 17) * k, 41 + (HOVER[1] - 41) * k)
    p["book_open"] = dict(at=at, flip=0.2 * k)
    p["staff"]["glow"] = 1.3 + 0.3 * k
    return p, dict(fx=[("sparks", dict(at="abs", xy=at, n=3 + i, spread=5, seed=910 + i))])


def draw(i):  # (loop) the open tome hovers, bobs, and flips its pages
    t = TAU * i / 8
    b = math.sin(t)
    p = _stance(b)
    at = (HOVER[0], HOVER[1] + 2.2 * b)
    p["book_open"] = dict(at=at, flip=i / 7.0)
    p["staff"]["glow"] = 1.6
    return p, dict(fx=[("rise", dict(at="abs", xy=(at[0], at[1] - 8), n=4, h=12, seed=920 + i, t=i / 8, w=7)),
                       ("sparks", dict(at="abs", xy=at, n=3, spread=8, seed=930 + i))])


def release(i):  # (once) both hands push the open spread forward; the spell blasts straight out of the pages
    p = default_pose()
    p.update(ph=kf(i, [(0, 29), (1, 26), (4, 26), (7, 29)]),
             lean=kf(i, [(0, 0), (1, 16), (4, 17), (7, 4)]), head=-3,
             px=kf(i, [(0, 0), (1, 3), (7, 0)]),
             fn=(kf(i, [(0, 10), (1, 17), (4, 17), (7, 10)]), 0),
             ff=(kf(i, [(0, -8), (1, -13), (4, -13), (7, -8)]), 0), fn_ang=2,
             staff=S(90, hand=kf(i, [(0, (10, 2)), (1, (19, 3)), (4, (19, 3)), (7, (11, 2))]), grip=0.5),
             sway=kf(i, [(0, 1), (1, -8), (7, -1)]), beard=-2, hat_tip=-2)
    p["hf"] = (kf(i, [(0, 14), (1, 24), (4, 24), (7, 17)]), kf(i, [(0, 42), (1, 41), (4, 41), (7, 38)]))
    bx = kf(i, [(0, 28), (1, 34), (2, 36), (5, 34), (7, 29)])
    at = (bx, 42.0)
    face_fwd = 1 <= i <= 5
    p["book_open"] = dict(at=at, flip=0.0, face_fwd=face_fwd)
    p["staff"]["glow"] = 1.9
    blast = (at[0] + (5.0 if face_fwd else 0.0), at[1])
    fx = {
        0: [("sparks", dict(at="abs", xy=blast, n=6, spread=7, seed=940))],
        1: [("ball", dict(at="abs", xy=blast, r=5)), ("sparks", dict(at="abs", xy=blast, n=7, spread=6, seed=941))],
        2: [("burst", dict(at="abs", xy=blast, r=12)), ("ball", dict(at="abs", xy=blast, r=6)),
            ("ring", dict(at="abs", xy=blast, rx=10, ry=15, thick=2.2))],
        3: [("burst", dict(at="abs", xy=blast, r=14)), ("ring", dict(at="abs", xy=blast, rx=14, ry=20, thick=1.9)),
            ("sparks", dict(at="abs", xy=blast, n=12, spread=16, seed=942, drift=(6, 0)))],
        4: [("ring", dict(at="abs", xy=blast, rx=18, ry=24, thick=1.5)),
            ("sparks", dict(at="abs", xy=blast, n=11, spread=20, seed=943, drift=(8, 0)))],
        5: [("sparks", dict(at="abs", xy=blast, n=9, spread=22, seed=944, drift=(10, 0)))],
        6: [("sparks", dict(at="abs", xy=blast, n=5, spread=24, seed=945, drift=(11, 1)))],
        7: [("sparks", dict(at="abs", xy=blast, n=2, spread=25, seed=946, drift=(12, 2)))],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("lift_book", 3, lift, 14, False),
    ("draw_book", 8, draw, 8, True),
    ("release_book", 8, release, 16, False),
]
