"""Helpers for writing poses, and the hit, death and jump poses of the first wizard, which the parts still play (poses._reuse)."""
from rig import default_pose, lerp


def S(ang=0, hand=None, **kw):
    d = dict(ang=ang)
    if hand is not None:
        d["hand"] = hand
    d.update(kw)
    return d


def kf(i, keys):
    """keys: list of (frame, value) linear interpolation (values may be tuples)."""
    for (f0, v0), (f1, v1) in zip(keys, keys[1:]):
        if f0 <= i <= f1:
            t = (i - f0) / max(f1 - f0, 1e-6)
            if isinstance(v0, tuple):
                return tuple(lerp(a, b, t) for a, b in zip(v0, v1))
            return lerp(v0, v1, t)
    return keys[-1][1]


# ------------------------------------------------------------------ hit (4)
def hit(i):
    p = default_pose()
    lean = kf(i, [(0, -14), (1, -22), (2, -12), (3, -2)])
    p.update(ph=kf(i, [(0, 28.5), (1, 27), (2, 28.5), (3, 30)]), lean=lean, head=kf(i, [(0, -10), (1, -14), (2, -6), (3, 0)]),
             px=kf(i, [(0, -2), (1, -4), (2, -3), (3, -1)]),
             fn=(kf(i, [(0, 11), (1, 12), (3, 8)]), 0), ff=(kf(i, [(0, -9), (1, -12), (3, -7)]), 0),
             staff=S(kf(i, [(0, -16), (1, -26), (2, -8), (3, 2)]), hand=(12, -4 + (2 if i == 1 else 0)), grip=0.5),
             sway=kf(i, [(0, 6), (1, 9), (2, 3), (3, 0)]), book=4, beard=kf(i, [(0, 5), (1, 8), (2, 3), (3, 0)]),
             hat_tip=5, flash=kf(i, [(0, 0.55), (1, 0.25), (2, 0.08), (3, 0)]))
    p["hf"] = (kf(i, [(0, -6), (1, -9), (3, 8)]), kf(i, [(0, 44), (1, 46), (3, 36)]))
    return p, dict(fx=[("sparks", dict(at="head", n=6, spread=14, seed=200 + i))] if i < 2 else [])


# ------------------------------------------------------------------ death (7)
def death(i):
    p = default_pose()
    fx = []
    if i <= 2:
        p.update(ph=kf(i, [(0, 27), (1, 22), (2, 17.5)]), lean=kf(i, [(0, -16), (1, -20), (2, -6)]),
                 head=kf(i, [(0, -12), (1, -14), (2, 5)]), px=kf(i, [(0, -3), (1, -5), (2, -4)]),
                 fn=(kf(i, [(0, 11), (1, 12), (2, 15)]), kf(i, [(0, 0), (2, 0)])),
                 ff=(kf(i, [(0, -9), (1, -12), (2, -14)]), kf(i, [(0, 0), (1, 1), (2, 3)])),
                 staff=S(kf(i, [(0, 4), (1, 25), (2, 70)]), hand=(13, -6), grip=0.5),
                 sway=kf(i, [(0, 6), (1, 8), (2, 3)]), book=5, beard=5, hat_tip=6)
        p["hf"] = (-6, 44 - 8 * i)
        if i == 2:
            p["staff"] = dict(ang=0, base=(26, 3), top=(-44, 8))  # clatter to the floor
            p["hn"] = (14, 22)
            p["staff"]["glow"] = 0.6
        else:
            p["staff"]["glow"] = 0.8
    elif i == 3:   # slump to the knees
        p.update(ph=15, lean=22, head=18, px=-3, fn=(10, 0), ff=(-17, 3), fn_ang=0, ff_ang=-40,
                 staff=dict(ang=0, base=(26, 3), top=(-44, 8), glow=0.5), sway=3, book=3, beard=4, hat_tip=5)
        p["hn"] = (16, 18)
        p["hf"] = (8, 14)
    else:          # fall forward onto the ground, ending flat out
        k = {4: 0, 5: 1, 6: 2}[i]
        p.update(ph=[10.5, 7.5, 5.6][k], lean=[52, 77, 89][k], head=[10, 6, 2][k], head_rot=[48, 78, 90][k],
                 px=[-7, -11, -13][k],
                 fn=([-14, -30, -36][k], [1.5, 1, 0.5][k]), ff=([-20, -34, -40][k], [1.5, 1, 0.5][k]),
                 fn_ang=-70, ff_ang=-70, lbend=-1,
                 staff=dict(ang=0, base=(16, 2), top=(60, [4, 3.5, 3][k]), glow=[0.35, 0.2, 0.1][k]),
                 sway=[-8, -14, -17][k], flap=[0.7, 0.3, 0.15][k], nobook=(k >= 1), book=2, beard=[3, 1, 0][k], hat_tip=[6, 8, 10][k])
        p["hn"] = ([22, 26, 28][k], [8, 4.5, 3][k])
        p["hf"] = ([16, 22, 25][k], [6, 3.5, 2.5][k])
    return p, dict(fx=fx)


# ------------------------------------------------------------------ jump (2)
def jump(i):
    p = default_pose()
    p.update(ph=[33, 36][i], lean=[10, 4][i], head=-3, fn=(9, [4, 8][i]), ff=([-10, -6][i], [0, 3][i]), fn_ang=[-15, -25][i],
             ff_ang=[-30, -40][i],
             staff=S([44, 30][i], hand=(13, [-12, -14][i]), grip=0.45), sway=[4, 7][i], book=[4, 6][i],
             beard=[3, 5][i], hat_tip=[4, 6][i])
    p["hf"] = ([-3, 3][i], [43, 46][i])
    return p, {}
