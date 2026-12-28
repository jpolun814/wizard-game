"""The bone flute's own casting: played near the lips while pixel music notes drift out in the school's color, bursting forward on release."""
import math

from anims import S, default_pose, kf

TAU = 2 * math.pi


def draw(i):  # (loop) music notes bobbing out of the flute end
    t = TAU * i / 8
    b = math.sin(t)
    p = default_pose()
    p.update(ph=29.2 + 0.4 * b, lean=1 + 0.6 * b, head=2, fn=(10, 0), ff=(-8, 0), fn_ang=3,
             staff=S(88, hand=(14, -4 + 0.4 * b), grip=0.25), sway=0.8 * b, beard=0.6 * b, hat_tip=0.6 * b)
    p["hf"] = (16, 48 + 0.4 * b)
    fx, fy = 16.0, 51.0
    notes = [
        (fx + 18.0 + ((i * 2) % 10), fy + 2.0 + math.sin(t) * 3.0),
        (fx + 22.0 + ((i * 2 + 5) % 12), fy + 6.0 + math.cos(t) * 3.0),
    ]
    p["flute"] = dict(at=(fx, fy), notes=notes)
    return p, dict(fx=[("sparks", dict(at="abs", xy=(fx + 16, fy - 1), n=2, spread=4, seed=1310 + i))])


def release(i):  # (once) sharp puff forward: a stream of school-colored music notes bursts out
    p = default_pose()
    p.update(ph=kf(i, [(0, 29), (1, 26), (4, 26), (7, 29)]),
             lean=kf(i, [(0, 0), (1, 13), (4, 14), (7, 3)]), head=1,
             px=kf(i, [(0, -1), (1, 3), (7, 0)]),
             fn=(kf(i, [(0, 10), (1, 16), (4, 16), (7, 10)]), 0),
             ff=(kf(i, [(0, -8), (1, -12), (4, -12), (7, -8)]), 0), fn_ang=2,
             staff=S(90, hand=kf(i, [(0, (14, -3)), (1, (19, -2)), (4, (19, -2)), (7, (14, -3))]), grip=0.25),
             sway=kf(i, [(0, 1), (1, -7), (7, -1)]), beard=-1, hat_tip=-1)
    p["hf"] = (kf(i, [(0, 16), (1, 22), (4, 22), (7, 16)]), kf(i, [(0, 48), (1, 47), (4, 47), (7, 48)]))
    fx_at, fy_at = 18.0, 48.0
    notes = []
    if 1 <= i <= 6:
        s = i * 4.5
        notes = [
            (fx_at + 16 + s, fy_at + 4 + i * 0.8),
            (fx_at + 19 + s * 0.8, fy_at - 3 - i * 0.6),
            (fx_at + 14 + s * 1.1, fy_at + 0.5),
        ]
    p["flute"] = dict(at=(fx_at, fy_at), notes=notes)
    blast = (fx_at + 16.0, fy_at - 1.0)
    fx = {
        0: [("sparks", dict(at="abs", xy=blast, n=4, spread=5, seed=1320))],
        1: [("ball", dict(at="abs", xy=blast, r=4))],
        2: [("burst", dict(at="abs", xy=blast, r=10)), ("ring", dict(at="abs", xy=blast, rx=9, ry=13, thick=2.0))],
        3: [("ring", dict(at="abs", xy=blast, rx=13, ry=18, thick=1.8)),
            ("sparks", dict(at="abs", xy=blast, n=10, spread=14, seed=1321, drift=(7, 0)))],
        4: [("sparks", dict(at="abs", xy=blast, n=9, spread=18, seed=1322, drift=(10, 0)))],
        5: [("sparks", dict(at="abs", xy=blast, n=7, spread=20, seed=1323, drift=(11, 0)))],
        6: [("sparks", dict(at="abs", xy=blast, n=4, spread=22, seed=1324, drift=(12, 1)))],
        7: [],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("draw_bone_flute", 8, draw, 10, True),
    ("release_bone_flute", 8, release, 16, False),
]
