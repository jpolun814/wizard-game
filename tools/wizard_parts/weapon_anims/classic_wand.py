"""The classic wand's own casting (Swish & Flick): copied from wand.py so both wands share the same flourish and whip-flick (each file owns its own copy)."""
import math

from anims import S, default_pose, kf

TAU = 2 * math.pi


def draw(i):  # (loop) figure-8 flourish with spark trail
    t = TAU * i / 8

    def pose(tt):
        p = default_pose()
        ang = 68 + 26 * math.sin(tt)
        p.update(ph=29.2 + 0.4 * math.sin(2 * tt), lean=3 + 2.5 * math.cos(tt), head=-3,
                 fn=(10, 0), ff=(-8, 0), fn_ang=3,
                 staff=S(ang, hand=(15 + 3 * math.cos(tt), 2 + 4 * math.sin(2 * tt)), grip=0.32),
                 sway=-1.5 * math.sin(tt), beard=0.8 * math.sin(tt), hat_tip=0.8 * math.sin(tt))
        p["hf"] = (8, 39 + 0.6 * math.sin(tt))
        p["staff"]["glow"] = 1.6
        return p

    p = pose(t)
    trail = [pose(t - k * 0.25) for k in range(1, 6)]
    return p, dict(fx=[("trail", dict(poses=trail)), ("sparks", dict(at="tip", n=3, spread=5, seed=1400 + i))])


def release(i):  # (once) snappy whip-flick straight forward at chest height
    p = default_pose()
    p.update(ph=kf(i, [(0, 29), (1, 25.5), (4, 25.5), (7, 29)]),
             lean=kf(i, [(0, -3), (1, 18), (4, 19), (7, 5)]), head=-4,
             px=kf(i, [(0, -1), (1, 4), (7, 1)]),
             fn=(kf(i, [(0, 10), (1, 18), (4, 18), (7, 10)]), 0),
             ff=(kf(i, [(0, -8), (1, -14), (4, -14), (7, -9)]), 0), fn_ang=2,
             staff=S(kf(i, [(0, 48), (1, 91), (4, 92), (7, 74)]),
                     hand=kf(i, [(0, (10, 0)), (1, (20, 4)), (4, (20, 4)), (7, (14, 2))]), grip=0.32),
             sway=kf(i, [(0, 2), (1, -9), (7, -2)]), beard=-2, hat_tip=-2)
    p["hf"] = (kf(i, [(0, 8), (1, -6), (4, -6), (7, 6)]), kf(i, [(0, 39), (1, 40), (4, 40), (7, 39)]))
    p["staff"]["glow"] = 1.9
    fx = {
        0: [("sparks", dict(at="tip", n=5, spread=6, seed=1410))],
        1: [("ball", dict(at="tip", r=5))],
        2: [("burst", dict(at="tip", r=12)), ("ball", dict(at="tip", r=6)),
            ("ring", dict(at="tip", rx=9, ry=14, thick=2.0))],
        3: [("burst", dict(at="tip", r=14)), ("ring", dict(at="tip", rx=14, ry=20, thick=1.8)),
            ("sparks", dict(at="tip", n=12, spread=16, seed=1411, drift=(6, 0)))],
        4: [("ring", dict(at="tip", rx=18, ry=24, thick=1.5)),
            ("sparks", dict(at="tip", n=10, spread=20, seed=1412, drift=(8, 0)))],
        5: [("sparks", dict(at="tip", n=8, spread=22, seed=1413, drift=(10, 0)))],
        6: [("sparks", dict(at="tip", n=5, spread=24, seed=1414, drift=(11, 1)))],
        7: [("sparks", dict(at="tip", n=2, spread=25, seed=1415, drift=(12, 2)))],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("draw_classic_wand", 8, draw, 12, True),
    ("release_classic_wand", 8, release, 16, False),
]
