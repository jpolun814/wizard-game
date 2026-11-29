"""The athame's own casting: it is slashed about while the stroke is drawn, its point leaving a trail in the school's color, and lunges as the spell goes
off."""
import math

from anims import S, kf, default_pose

TAU = 2 * math.pi


def _slash(t):
    p = default_pose()
    p.update(ph=29.2 + 0.6 * math.sin(2 * t), lean=3 + 5 * math.sin(t), head=-5, px=1.5 * math.sin(t), fn=(11, 0), ff=(-10, 0), fn_ang=3,
             staff=S(68 + 62 * math.sin(t + 0.9), hand=(16 + 4 * math.cos(t), -1 + 8 * math.sin(2 * t)), grip=0.5),
             sway=-2.5 * math.cos(t), beard=1.5 * math.sin(t - 0.5), hat_tip=1.5 * math.sin(t - 0.5))
    p["hf"] = (-11 - 2 * math.sin(t), 47 + 2 * math.cos(t))  # the free hand out behind, for balance
    return p


def draw(i):  # (loop) slashing about
    t = TAU * i / 8
    trail = [_slash(t - k * 0.2) for k in range(1, 7)]
    return _slash(t), dict(fx=[("trail", dict(poses=trail)), ("sparks", dict(n=3, spread=5, seed=800 + i))])


def release(i):  # (once) the lunge
    p = default_pose()
    p.update(ph=kf(i, [(0, 29), (1, 24), (4, 24), (7, 29)]), lean=kf(i, [(0, -6), (1, 24), (4, 23), (7, 6)]), head=-8,
             px=kf(i, [(0, -4), (1, 8), (4, 8), (7, 1)]), fn=(kf(i, [(0, 8), (1, 27), (4, 27), (7, 11)]), 0),
             ff=(kf(i, [(0, -9), (1, -19), (4, -19), (7, -10)]), 0), fn_ang=2,
             staff=S(kf(i, [(0, 84), (1, 91), (4, 91), (7, 66)]), hand=kf(i, [(0, (2, 6)), (1, (21, 1)), (4, (21, 1)), (7, (13, 1))]), grip=0.5),
             sway=kf(i, [(0, 3), (1, -11), (4, -9), (7, -2)]), beard=-3, hat_tip=-4)
    p["hf"] = (kf(i, [(0, 6), (1, -19), (4, -19), (7, -6)]), kf(i, [(0, 44), (1, 40), (4, 40), (7, 42)]))  # flung back as the blade goes in
    fx = {
        0: [("sparks", dict(n=4, spread=5, seed=810))],
        1: [("sparks", dict(n=6, spread=6, seed=811))],
        2: [("burst", dict(r=9))],
        3: [("burst", dict(r=11)), ("sparks", dict(n=8, spread=10, seed=813))],
        4: [("sparks", dict(n=9, spread=14, seed=814, drift=(5, -1)))],
        5: [("sparks", dict(n=6, spread=17, seed=815, drift=(8, -2)))],
        6: [("sparks", dict(n=3, spread=19, seed=816, drift=(10, -3)))],
        7: [],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("draw_athame", 8, draw, 12, True),
    ("release_athame", 8, release, 16, False),
]
