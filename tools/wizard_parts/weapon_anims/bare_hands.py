"""Bare hands casting: no weapon; a spinning school-colored rune sigil floats in front of the palms and snaps forward on release."""
import math

from anims import S, default_pose, kf

TAU = 2 * math.pi


def draw(i):  # (loop) rune circle rotating in front of both open palms
    t = TAU * i / 8
    b = math.sin(t)
    p = default_pose()
    p.update(ph=29.2 + 0.4 * b, lean=2 + 0.6 * b, head=-3, fn=(10, 0), ff=(-8, 0), fn_ang=3,
             staff=S(88, hand=(13, 3 + 0.4 * b), grip=0.5), sway=1.0 * b, beard=0.6 * b, hat_tip=0.6 * b)
    p["hf"] = (17, 42 + 0.6 * b)
    at = (28.0, 42.0 + 1.2 * b)
    p["sigil"] = dict(at=at, ang=t, r=9.0)
    return p, dict(fx=[("sparks", dict(at="abs", xy=at, n=3, spread=9, seed=1110 + i))])


def release(i):  # (once) both palms push forward; sigil bursts at chest height
    p = default_pose()
    p.update(ph=kf(i, [(0, 29), (1, 25.5), (4, 25.5), (7, 29)]),
             lean=kf(i, [(0, -1), (1, 17), (4, 18), (7, 4)]), head=-4,
             px=kf(i, [(0, -1), (1, 4), (7, 1)]),
             fn=(kf(i, [(0, 10), (1, 18), (4, 18), (7, 10)]), 0),
             ff=(kf(i, [(0, -8), (1, -14), (4, -14), (7, -9)]), 0), fn_ang=2,
             staff=S(90, hand=kf(i, [(0, (12, 3)), (1, (20, 4)), (4, (20, 4)), (7, (12, 3))]), grip=0.5),
             sway=kf(i, [(0, 1), (1, -9), (7, -1)]), beard=-2, hat_tip=-2)
    p["hf"] = (kf(i, [(0, 15), (1, 22), (4, 22), (7, 16)]), kf(i, [(0, 41), (1, 41), (4, 41), (7, 40)]))
    at = (kf(i, [(0, 28), (1, 34), (2, 36), (4, 34), (7, 29)]), 41.0)
    p["sigil"] = dict(at=at, ang=i * 0.65, r=kf(i, [(0, 9), (1, 10), (2, 12), (4, 10), (7, 9)]))
    fx = {
        0: [("sparks", dict(at="abs", xy=at, n=6, spread=8, seed=1120))],
        1: [("ball", dict(at="abs", xy=at, r=5))],
        2: [("burst", dict(at="abs", xy=at, r=12)), ("ball", dict(at="abs", xy=at, r=6)),
            ("ring", dict(at="abs", xy=at, rx=10, ry=15, thick=2.2))],
        3: [("burst", dict(at="abs", xy=at, r=14)), ("ring", dict(at="abs", xy=at, rx=14, ry=20, thick=1.8)),
            ("sparks", dict(at="abs", xy=at, n=12, spread=16, seed=1121, drift=(6, 0)))],
        4: [("ring", dict(at="abs", xy=at, rx=18, ry=24, thick=1.5)),
            ("sparks", dict(at="abs", xy=at, n=10, spread=20, seed=1122, drift=(8, 0)))],
        5: [("sparks", dict(at="abs", xy=at, n=8, spread=22, seed=1123, drift=(10, 0)))],
        6: [("sparks", dict(at="abs", xy=at, n=5, spread=24, seed=1124, drift=(11, 1)))],
        7: [("sparks", dict(at="abs", xy=at, n=2, spread=25, seed=1125, drift=(12, 2)))],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("draw_bare_hands", 8, draw, 10, True),
    ("release_bare_hands", 8, release, 16, False),
]
