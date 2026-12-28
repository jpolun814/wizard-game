"""The censer's own casting: a chained brass incense burner swung in a glowing arc while drawing, then whipped straight forward at chest height."""
import math

from anims import S, default_pose, kf

TAU = 2 * math.pi


def _stance(breath):
    p = default_pose()
    p.update(ph=29.2 + 0.4 * breath, lean=2 + 0.6 * breath, head=-3, fn=(10, 0), ff=(-8, 0), fn_ang=3,
             staff=S(88, hand=(15, 1 + 0.4 * breath), grip=0.2), sway=1.0 * breath, beard=0.6 * breath, hat_tip=0.6 * breath)
    p["hf"] = (8, 40 + 0.5 * breath)
    return p


def draw(i):  # (loop) swinging gently back and forth
    t = TAU * i / 8
    p = _stance(math.sin(t))
    hx, hy = 18.0, 48.0
    ang = math.sin(t) * 0.85
    cx = hx + math.sin(ang) * 14.0
    cy = hy - math.cos(ang) * 14.0
    p["censer"] = dict(hand=(hx, hy), at=(cx, cy))
    return p, dict(fx=[("rise", dict(at="abs", xy=(cx, cy + 4), n=3, h=10, seed=1010 + i, t=i / 8, w=5)),
                       ("sparks", dict(at="abs", xy=(cx, cy), n=3, spread=6, seed=1020 + i))])


def release(i):  # (once) whipped straight forward horizontally at chest height
    p = default_pose()
    p.update(ph=kf(i, [(0, 29), (1, 25.5), (4, 25.5), (7, 29)]),
             lean=kf(i, [(0, -1), (1, 17), (4, 18), (7, 4)]), head=-4,
             px=kf(i, [(0, -1), (1, 4), (7, 1)]),
             fn=(kf(i, [(0, 10), (1, 18), (4, 18), (7, 10)]), 0),
             ff=(kf(i, [(0, -8), (1, -14), (4, -14), (7, -9)]), 0), fn_ang=2,
             staff=S(90, hand=kf(i, [(0, (9, 2)), (1, (20, 1)), (4, (20, 1)), (7, (11, 2))]), grip=0.2),
             sway=kf(i, [(0, 1), (1, -9), (7, -1)]), beard=-2, hat_tip=-2)
    p["hf"] = (kf(i, [(0, 13), (1, 14), (7, 13)]), kf(i, [(0, 39), (1, 39), (7, 38)]))
    hx, hy = 22.0, 47.0
    reach = kf(i, [(0, 4), (1, 16), (2, 22), (4, 20), (7, 10)])
    cy = kf(i, [(0, 36), (1, 41), (2, 43), (4, 42), (7, 36)])
    at = (hx + reach, cy)
    p["censer"] = dict(hand=(hx, hy), at=at, flare=(1 <= i <= 3))
    fx = {
        0: [("sparks", dict(at="abs", xy=at, n=5, spread=6, seed=1030))],
        1: [("ball", dict(at="abs", xy=at, r=5)), ("sparks", dict(at="abs", xy=at, n=7, spread=6, seed=1031))],
        2: [("burst", dict(at="abs", xy=at, r=12)), ("ball", dict(at="abs", xy=at, r=6)),
            ("ring", dict(at="abs", xy=at, rx=10, ry=15, thick=2.0))],
        3: [("burst", dict(at="abs", xy=at, r=14)), ("ring", dict(at="abs", xy=at, rx=14, ry=20, thick=1.8)),
            ("sparks", dict(at="abs", xy=at, n=12, spread=16, seed=1032, drift=(6, 0)))],
        4: [("ring", dict(at="abs", xy=at, rx=18, ry=24, thick=1.5)),
            ("sparks", dict(at="abs", xy=at, n=10, spread=20, seed=1033, drift=(8, 0)))],
        5: [("sparks", dict(at="abs", xy=at, n=8, spread=22, seed=1034, drift=(10, 0)))],
        6: [("sparks", dict(at="abs", xy=at, n=5, spread=24, seed=1035, drift=(11, 1)))],
        7: [("sparks", dict(at="abs", xy=at, n=2, spread=25, seed=1036, drift=(12, 2)))],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("draw_censer", 8, draw, 8, True),
    ("release_censer", 8, release, 16, False),
]
