"""The orb's own casting: levitates freely out in front of the wizard while orbiting stars circle it, then surges forward on a two-handed shove."""
import math

from anims import S, default_pose, kf

TAU = 2 * math.pi


def draw(i):  # (loop) hands hover back while the orb floats freely in front
    t = TAU * i / 8
    b = math.sin(t)
    p = default_pose()
    p.update(ph=29.2 + 0.4 * b, lean=2 + 0.6 * b, head=-3, fn=(10, 0), ff=(-8, 0), fn_ang=3,
             staff=S(88, hand=(10, 3 + 0.5 * b), grip=0.5), sway=1.0 * b, beard=0.6 * b, hat_tip=0.6 * b)
    p["hf"] = (16, 38 + 0.8 * b)
    at = (31.0, 42.0 + 1.8 * b)
    p["orb_float"] = dict(at=at)
    p["staff"]["glow"] = 2.0
    return p, dict(fx=[("stars", dict(at="abs", xy=at, t=i / 8.0, n=3, rx=9, ry=4)),
                       ("sparks", dict(at="abs", xy=at, n=3, spread=8, seed=1420 + i))])


def release(i):  # (once) hands shove forward; the floating orb surges ahead and bursts
    p = default_pose()
    p.update(ph=kf(i, [(0, 29), (1, 25.5), (4, 25.5), (7, 29)]),
             lean=kf(i, [(0, -1), (1, 17), (4, 18), (7, 4)]), head=-4,
             px=kf(i, [(0, -1), (1, 4), (7, 1)]),
             fn=(kf(i, [(0, 10), (1, 18), (4, 18), (7, 10)]), 0),
             ff=(kf(i, [(0, -8), (1, -14), (4, -14), (7, -9)]), 0), fn_ang=2,
             staff=S(90, hand=kf(i, [(0, (10, 3)), (1, (19, 3)), (4, (20, 3)), (7, (12, 3))]), grip=0.5),
             sway=kf(i, [(0, 1), (1, -9), (7, -1)]), beard=-2, hat_tip=-2)
    p["hf"] = (kf(i, [(0, 14), (1, 22), (4, 22), (7, 16)]), kf(i, [(0, 39), (1, 40), (4, 40), (7, 39)]))
    at = (kf(i, [(0, 31), (1, 37), (2, 40), (4, 38), (7, 32)]), 42.0)
    p["orb_float"] = dict(at=at)
    p["staff"]["glow"] = 2.1
    fx = {
        0: [("stars", dict(at="abs", xy=at, t=0.1, n=3, rx=10, ry=4))],
        1: [("ball", dict(at="abs", xy=at, r=6)), ("sparks", dict(at="abs", xy=at, n=7, spread=7, seed=1430))],
        2: [("burst", dict(at="abs", xy=at, r=13)), ("ball", dict(at="abs", xy=at, r=7)),
            ("ring", dict(at="abs", xy=at, rx=11, ry=16, thick=2.2))],
        3: [("burst", dict(at="abs", xy=at, r=15)), ("ring", dict(at="abs", xy=at, rx=15, ry=21, thick=1.9)),
            ("sparks", dict(at="abs", xy=at, n=12, spread=16, seed=1431, drift=(6, 0)))],
        4: [("ring", dict(at="abs", xy=at, rx=19, ry=25, thick=1.5)),
            ("sparks", dict(at="abs", xy=at, n=10, spread=20, seed=1432, drift=(8, 0)))],
        5: [("sparks", dict(at="abs", xy=at, n=8, spread=22, seed=1433, drift=(10, 0)))],
        6: [("sparks", dict(at="abs", xy=at, n=5, spread=24, seed=1434, drift=(11, 1)))],
        7: [("sparks", dict(at="abs", xy=at, n=2, spread=25, seed=1435, drift=(12, 2)))],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("draw_orb_hand", 8, draw, 10, True),
    ("release_orb_hand", 8, release, 16, False),
]
