"""The scythe's own casting (Reaper's Culling): a glowing rune draws itself in front of the wizard while the scythe is held back in a two-handed grip,
then the wizard swings straight through the rune to cull it."""
import math

from anims import S, default_pose, kf

TAU = 2 * math.pi
RUNE_AT = (52.0, 42.0)


def draw(i):  # (loop) two-handed guard as the culling rune forms out in front of the wizard
    t = TAU * i / 8
    b = math.sin(t)
    prog = 0.25 + 0.75 * (i / 7.0)
    p = default_pose()
    p.update(ph=28.8 + 0.4 * b, lean=-6 + 1.0 * b, head=-3, fn=(10, 0), ff=(-10, 0), fn_ang=3,
             staff=S(-26 + 4 * b, hand=(8, 0 + 0.6 * b), grip=0.62),
             sway=1.8 * b, beard=0.8 * b, hat_tip=0.8 * b)
    # Two-handed grip: free hand steadies the shaft lower down
    p["hf"] = (2, 34 + 0.6 * b)
    p["scythe_rune"] = dict(at=RUNE_AT, progress=prog, r=11.0, split=0.0)
    p["staff"]["glow"] = 1.4
    return p, dict(fx=[("sparks", dict(at="abs", xy=RUNE_AT, n=3, spread=9, seed=1440 + i))])


def release(i):  # (once) heavy two-handed swing: the curved blade slices straight THROUGH the rune on f2
    def pose(ii):
        p = default_pose()
        p.update(ph=kf(ii, [(0, 29), (1, 26), (2, 25), (4, 25), (7, 29)]),
                 lean=kf(ii, [(0, -8), (1, 10), (2, 18), (4, 21), (7, 4)]), head=-5,
                 px=kf(ii, [(0, -2), (1, 2), (2, 5), (4, 6), (7, 1)]),
                 fn=(kf(ii, [(0, 10), (1, 17), (2, 21), (4, 22), (7, 11)]), 0),
                 ff=(kf(ii, [(0, -10), (1, -13), (2, -16), (4, -16), (7, -9)]), 0), fn_ang=2,
                 # On f2 the blade sweeps directly across RUNE_AT=(52, 42); follow-through completes on f4
                 staff=S(kf(ii, [(0, -35), (1, 32), (2, 74), (3, 92), (4, 104), (7, 24)]),
                         hand=kf(ii, [(0, (5, -2)), (1, (10, -3)), (2, (15, 0)), (3, (18, 2)), (4, (19, 4)), (7, (11, 1))]), grip=0.62),
                 sway=kf(ii, [(0, 3), (1, -4), (2, -9), (4, -11), (7, -2)]), beard=-3, hat_tip=-3)
        # Free hand rides the shaft through the swing (two-handed reap)
        p["hf"] = (kf(ii, [(0, -1), (1, 4), (2, 8), (3, 11), (4, 12), (7, 5)]),
                   kf(ii, [(0, 35), (1, 37), (2, 39), (3, 41), (4, 41), (7, 36)]))
        p["staff"]["glow"] = 1.9
        return p

    p = pose(i)
    if i <= 4:
        split = kf(i, [(0, 0.0), (1, 0.0), (2, 2.5), (3, 5.5), (4, 8.5)])
        p["scythe_rune"] = dict(at=RUNE_AT, progress=1.0, r=11.0, split=split)
    trail = [pose(max(0.0, i - k * 0.28)) for k in range(1, 5)] if 1 <= i <= 4 else []
    fx = {
        0: [("sparks", dict(at="abs", xy=RUNE_AT, n=5, spread=7, seed=1450))],
        1: [("trail", dict(poses=trail)), ("sparks", dict(at="abs", xy=RUNE_AT, n=7, spread=9, seed=1451))],
        2: [("trail", dict(poses=trail)), ("burst", dict(at="abs", xy=RUNE_AT, r=13)), ("ball", dict(at="abs", xy=RUNE_AT, r=6))],
        3: [("trail", dict(poses=trail)), ("ring", dict(at="abs", xy=RUNE_AT, rx=14, ry=20, thick=1.8)),
            ("sparks", dict(at="abs", xy=RUNE_AT, n=12, spread=16, seed=1452, drift=(6, 0)))],
        4: [("sparks", dict(at="abs", xy=RUNE_AT, n=10, spread=20, seed=1453, drift=(8, 0)))],
        5: [("sparks", dict(at="abs", xy=RUNE_AT, n=7, spread=22, seed=1454, drift=(10, 0)))],
        6: [("sparks", dict(at="abs", xy=RUNE_AT, n=4, spread=24, seed=1455, drift=(11, 1)))],
        7: [],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("draw_scythe", 8, draw, 10, True),
    ("release_scythe", 8, release, 16, False),
]
