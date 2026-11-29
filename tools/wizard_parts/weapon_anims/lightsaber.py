"""The lightsaber's own casting: it is twirled by the wrist while the stroke is drawn, the blade glowing in the school's color, and lunges as the spell goes
off."""
import math

from anims import S, kf, default_pose
from parts import BLADE, CX, GY, skeleton, weapon_line

TAU = 2 * math.pi


def draw(i):  # (loop) the twirl: the wrist rolls the blade round in full circles, once out in front and once back by the hip
    u = i / 16  # one loop is two turns of the blade
    t = TAU * u
    turn = TAU * 2 * u
    ang = (35 + 720 * u) % 360
    front = math.cos(t)  # 1 out in front, -1 back by the hip
    p = default_pose()
    p.update(ph=29.6 + 0.5 * math.sin(turn), lean=1 + 3 * front, head=-4, px=1.2 * front, fn=(10, 0), ff=(-9, 0), fn_ang=3,
             staff=S(ang, hand=(9 + 8 * front + 2 * math.sin(turn), 3 - 3 * front - 2 * math.cos(turn)), grip=0.5),
             sway=-1.5 * math.sin(turn), beard=1.2 * math.sin(turn - 0.5), hat_tip=1.2 * math.sin(turn - 0.5))
    p["hf"] = (-9 - 2 * front, 40 + math.sin(turn))  # the free hand loose behind
    return p, dict(fx=[("sparks", dict(n=2, spread=4, seed=800 + i))])


def release(i):  # (once) the lunge
    p = default_pose()
    p.update(ph=kf(i, [(0, 29), (1, 24), (4, 24), (7, 29)]), lean=kf(i, [(0, -6), (1, 24), (4, 23), (7, 6)]), head=-8,
             px=kf(i, [(0, -4), (1, 8), (4, 8), (7, 1)]), fn=(kf(i, [(0, 8), (1, 27), (4, 27), (7, 11)]), 0),
             ff=(kf(i, [(0, -9), (1, -19), (4, -19), (7, -10)]), 0), fn_ang=2,
             staff=S(kf(i, [(0, 84), (1, 91), (4, 91), (7, 66)]), hand=kf(i, [(0, (2, 6)), (1, (21, 1)), (4, (21, 1)), (7, (13, 1))]), grip=0.5),
             sway=kf(i, [(0, 3), (1, -11), (4, -9), (7, -2)]), beard=-3, hat_tip=-4)
    p["hf"] = (kf(i, [(0, 6), (1, -19), (4, -19), (7, -6)]), kf(i, [(0, 44), (1, 40), (4, 40), (7, 42)]))  # flung back as the blade goes in
    _, top, d = weapon_line(p, skeleton(p), "lightsaber")
    end = (top[0] + d[0] * BLADE - CX, GY - top[1] - d[1] * BLADE)  # the burst goes off at the end of the blade, not at the hilt
    fx = {
        0: [("sparks", dict(n=4, spread=5, seed=810))],
        1: [("sparks", dict(n=6, spread=6, seed=811))],
        2: [("burst", dict(at="abs", xy=end, r=9))],
        3: [("burst", dict(at="abs", xy=end, r=11)), ("sparks", dict(n=8, spread=10, seed=813))],
        4: [("sparks", dict(n=9, spread=14, seed=814, drift=(5, -1)))],
        5: [("sparks", dict(n=6, spread=17, seed=815, drift=(8, -2)))],
        6: [("sparks", dict(n=3, spread=19, seed=816, drift=(10, -3)))],
        7: [],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("draw_lightsaber", 16, draw, 20, True),
    ("release_lightsaber", 8, release, 16, False),
]
