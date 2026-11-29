"""The tarot fan's own casting: one card floats up out of the fan and hangs over the open hand, glowing in the school's color, and bursts as the spell
goes off. The card is the pose field `card` (at = (x, height), turn = degrees, wide = 0..1 as it spins, or gone=True once burst); parts.py draws it for the
tarot fan alone: the card in the magic layer, and one card fewer in the fan."""
import math

from anims import S, kf, default_pose

TAU = 2 * math.pi
HOVER = (23.0, 70.0)  # where the card hangs while the stroke is drawn: in front of the face, not over it


def _stance(breath):
    p = default_pose()
    p.update(ph=29.8 + 0.5 * breath, lean=1 + 0.8 * breath, head=-5, fn=(9, 0), ff=(-8, 0), fn_ang=3,
             staff=S(48, hand=(11, 3 + 0.6 * breath), grip=0.5), sway=1.2 * breath, beard=1.0 * breath, hat_tip=1.0 * breath)
    p["hf"] = (21, 54 + 0.6 * breath)  # open under the card
    return p


def lift(i):  # (once) the card slides out of the fan and rises
    k = [0.18, 0.55, 0.86][i]
    p = _stance(0.0)
    p["card"] = dict(at=(15 + (HOVER[0] - 15) * k, 52 + (HOVER[1] - 52) * k), turn=34 * (1 - k), wide=1.0)
    return p, dict(fx=[("sparks", dict(at="abs", xy=(15 + 6 * k, 51 + 12 * k), n=3 + i, spread=4, seed=700 + i))])


def draw(i):  # (loop) the card hangs, bobs and turns
    t = TAU * i / 8
    p = _stance(math.sin(t))
    at = (HOVER[0], HOVER[1] + 1.8 * math.sin(t))
    p["card"] = dict(at=at, turn=6 * math.sin(t + 1.4), wide=[1.0, 0.92, 0.7, 0.92, 1.0, 0.92, 0.7, 0.92][i])
    return p, dict(fx=[("rise", dict(at="abs", xy=(at[0], at[1] - 12), n=4, h=14, seed=710 + i, t=i / 8, w=6)),
                       ("sparks", dict(at="abs", xy=at, n=3, spread=9, seed=720 + i))])


def release(i):  # (once) a flick of the hand, and the card bursts
    p = default_pose()
    p.update(ph=kf(i, [(0, 30), (1, 27), (4, 27), (7, 29.5)]), lean=kf(i, [(0, -3), (1, 14), (4, 15), (7, 5)]), head=-5,
             px=kf(i, [(0, -1), (1, 2), (7, 0)]), fn=(kf(i, [(0, 9), (1, 15), (4, 15), (7, 10)]), 0),
             ff=(kf(i, [(0, -8), (1, -12), (4, -12), (7, -9)]), 0), fn_ang=2,
             staff=S(kf(i, [(0, 48), (1, 40), (7, 46)]), hand=kf(i, [(0, (9, 4)), (1, (8, 6)), (7, (11, 3))]), grip=0.5),
             sway=kf(i, [(0, 2), (1, -7), (7, -1)]), beard=-2, hat_tip=-2)
    p["hf"] = (kf(i, [(0, 15), (1, 28), (3, 29), (7, 21)]), kf(i, [(0, 58), (1, 60), (3, 59), (7, 52)]))  # the free hand flicks it away
    if i < 2:
        p["card"] = dict(at=[(23, 68), (33, 66)][i], turn=[8, 40][i], wide=1.0)
    elif i < 6:
        p["card"] = dict(gone=True)  # burst: it is neither in the air nor back in the fan yet
    burst = (37, 65)
    fx = {
        0: [("sparks", dict(at="abs", xy=(23, 68), n=6, spread=8, seed=730))],
        1: [("sparks", dict(at="abs", xy=(33, 66), n=6, spread=6, seed=731))],
        2: [("burst", dict(at="abs", xy=burst, r=11)), ("ball", dict(at="abs", xy=burst, r=5))],
        3: [("burst", dict(at="abs", xy=burst, r=14)), ("sparks", dict(at="abs", xy=burst, n=12, spread=16, seed=732))],
        4: [("ring", dict(at="abs", xy=burst, rx=17, ry=16, thick=2.0)), ("sparks", dict(at="abs", xy=burst, n=12, spread=20, seed=733))],
        5: [("sparks", dict(at="abs", xy=burst, n=10, spread=24, seed=734, drift=(5, 2)))],
        6: [("sparks", dict(at="abs", xy=burst, n=6, spread=27, seed=735, drift=(7, 4)))],
        7: [("sparks", dict(at="abs", xy=burst, n=3, spread=29, seed=736, drift=(8, 6)))],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("lift_tarot_fan", 3, lift, 14, False),
    ("draw_tarot_fan", 8, draw, 8, True),
    ("release_tarot_fan", 8, release, 16, False),
]
