"""The candelabra's own casting: kept upright the whole time (never turned horizontal), with three school-colored flames that flare up on release."""
import math

from anims import S, default_pose, kf

TAU = 2 * math.pi


def draw(i):  # (loop) held steady upright while the three flames flicker
    t = TAU * i / 8
    b = math.sin(t)
    p = default_pose()
    p.update(ph=29.2 + 0.4 * b, lean=2 + 0.6 * b, head=-3, fn=(10, 0), ff=(-8, 0), fn_ang=3,
             staff=S(88, hand=(15, 3 + 0.4 * b), grip=0.5), sway=1.0 * b, beard=0.6 * b, hat_tip=0.6 * b)
    p["hf"] = (10, 38 + 0.5 * b)
    p["candelabra"] = dict(at=(25.0, 42.0 + 0.6 * b), flare=0, t=i / 8.0)
    return p, dict(fx=[("rise", dict(at="abs", xy=(25.0, 49.0), n=3, h=9, seed=1210 + i, t=i / 8, w=7))])


def release(i):  # (once) thrust forward STILL UPRIGHT; all three flames flare and blast straight ahead
    p = default_pose()
    p.update(ph=kf(i, [(0, 29), (1, 25.5), (4, 25.5), (7, 29)]),
             lean=kf(i, [(0, -1), (1, 16), (4, 17), (7, 4)]), head=-4,
             px=kf(i, [(0, -1), (1, 4), (7, 1)]),
             fn=(kf(i, [(0, 10), (1, 18), (4, 18), (7, 10)]), 0),
             ff=(kf(i, [(0, -8), (1, -14), (4, -14), (7, -9)]), 0), fn_ang=2,
             staff=S(90, hand=kf(i, [(0, (14, 3)), (1, (20, 4)), (4, (20, 4)), (7, (14, 3))]), grip=0.5),
             sway=kf(i, [(0, 1), (1, -9), (7, -1)]), beard=-2, hat_tip=-2)
    p["hf"] = (kf(i, [(0, 10), (1, 13), (7, 10)]), kf(i, [(0, 38), (1, 38), (7, 38)]))
    cx = kf(i, [(0, 25), (1, 30), (2, 32), (4, 31), (7, 26)])
    p["candelabra"] = dict(at=(cx, 41.0), flare=2 if 1 <= i <= 3 else (1 if i == 4 else 0), t=i / 8.0, burst=(i >= 2))
    blast = (cx + 6.0, 46.0)
    fx = {
        0: [("sparks", dict(at="abs", xy=(cx, 47), n=5, spread=8, seed=1220))],
        1: [("ball", dict(at="abs", xy=blast, r=5))],
        2: [("burst", dict(at="abs", xy=blast, r=12)), ("ball", dict(at="abs", xy=blast, r=6)),
            ("ring", dict(at="abs", xy=blast, rx=10, ry=15, thick=2.0))],
        3: [("burst", dict(at="abs", xy=blast, r=14)), ("ring", dict(at="abs", xy=blast, rx=14, ry=20, thick=1.8)),
            ("sparks", dict(at="abs", xy=blast, n=12, spread=16, seed=1221, drift=(6, 0)))],
        4: [("ring", dict(at="abs", xy=blast, rx=18, ry=24, thick=1.5)),
            ("sparks", dict(at="abs", xy=blast, n=10, spread=20, seed=1222, drift=(8, 0)))],
        5: [("sparks", dict(at="abs", xy=blast, n=8, spread=22, seed=1223, drift=(10, 0)))],
        6: [("sparks", dict(at="abs", xy=blast, n=5, spread=24, seed=1224, drift=(11, 1)))],
        7: [("sparks", dict(at="abs", xy=blast, n=2, spread=25, seed=1225, drift=(12, 2)))],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("draw_candelabra", 8, draw, 8, True),
    ("release_candelabra", 8, release, 16, False),
]
