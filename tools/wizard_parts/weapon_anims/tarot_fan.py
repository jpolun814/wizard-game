"""The tarot fan's own casting: one card floats up out of the fan and hangs over the open hand, glowing in the school's color, and bursts as the spell
goes off. The card is the pose field `card` (at = (x, height), turn = degrees, wide = 0..1 as it spins, or gone=True once burst); parts.py draws it for the
tarot fan alone: the card in the magic layer, and one card fewer in the fan."""
import math

from anims import S, kf, default_pose

TAU = 2 * math.pi
HOVER = (24.0, 46.0)  # where the card hangs while the stroke is drawn: in front of the chest, near body center


def _stance(breath):
    p = default_pose()
    p.update(ph=28.6 + 0.5 * breath, lean=3 + 1.0 * breath, head=-4, fn=(11, 0), ff=(-9, 0), fn_ang=3,
             staff=S(42, hand=(6, -1 + 0.5 * breath), grip=0.5), sway=1.2 * breath, beard=0.8 * breath, hat_tip=0.8 * breath)
    p["hf"] = (22, 36 + 0.5 * breath)  # open palm under the chest-level card
    return p


def lift(i):  # (once) the card slides out of the fan to chest height
    k = [0.18, 0.55, 0.86][i]
    p = _stance(0.0)
    at = (15 + (HOVER[0] - 15) * k, 44 + (HOVER[1] - 44) * k)
    p["card"] = dict(at=at, turn=28 * (1 - k), wide=1.0)
    return p, dict(fx=[("sparks", dict(at="abs", xy=at, n=3 + i, spread=4, seed=700 + i))])


def draw(i):  # (loop) the card hangs, bobs and turns in front of the chest
    t = TAU * i / 8
    p = _stance(math.sin(t))
    at = (HOVER[0], HOVER[1] + 1.5 * math.sin(t))
    p["card"] = dict(at=at, turn=8 * math.sin(t + 1.2), wide=[1.0, 0.85, 0.5, 0.85, 1.0, 0.85, 0.5, 0.85][i])
    return p, dict(fx=[("sparks", dict(at="abs", xy=at, n=3, spread=8, seed=750 + i))])


def release(i):  # (once) a low sidearm flick straight forward at chest height, and the card bursts
    p = default_pose()
    p.update(ph=kf(i, [(0, 29), (1, 26), (4, 26), (7, 28.8)]), lean=kf(i, [(0, -4), (1, 16), (4, 17), (7, 5)]), head=-5,
             px=kf(i, [(0, -2), (1, 4), (4, 4), (7, 0)]), fn=(kf(i, [(0, 10), (1, 19), (4, 19), (7, 11)]), 0),
             ff=(kf(i, [(0, -9), (1, -15), (4, -15), (7, -10)]), 0), fn_ang=2,
             staff=S(kf(i, [(0, 38), (1, 30), (7, 40)]), hand=kf(i, [(0, (3, -1)), (1, (0, 0)), (7, (6, -1))]), grip=0.5),
             sway=kf(i, [(0, 2), (1, -9), (7, -2)]), beard=-2, hat_tip=-2)
    p["hf"] = (kf(i, [(0, 10), (1, 28), (2, 34), (4, 32), (7, 20)]),
               kf(i, [(0, 43), (1, 44), (2, 44), (4, 44), (7, 39)]))  # whipped straight forward at chest height
    burst = (44, 43)
    if i < 2:
        p["card"] = dict(at=[(24, 45), (36, 44)][i], turn=[78, 86][i], wide=0.65 if i == 1 else 0.9)
    elif i == 2:
        # keep the card at the burst on frame 2 so tips.json matches the flash (see WizardShow.launch_tip)
        p["card"] = dict(at=burst, turn=90, wide=0.5)
    elif i < 6:
        p["card"] = dict(gone=True)  # burst: it is neither in the air nor back in the fan yet
    fx = {
        0: [("sparks", dict(at="abs", xy=(24, 45), n=5, spread=6, seed=760))],
        1: [("sparks", dict(at="abs", xy=(30, 44), n=7, spread=5, seed=761, drift=(-6, 0)))],
        2: [("burst", dict(at="abs", xy=burst, r=11)), ("ball", dict(at="abs", xy=burst, r=5))],
        3: [("burst", dict(at="abs", xy=burst, r=14)), ("ring", dict(at="abs", xy=burst, rx=10, ry=15, thick=2.0)),
            ("sparks", dict(at="abs", xy=burst, n=12, spread=16, seed=762, drift=(6, 0)))],
        4: [("ring", dict(at="abs", xy=burst, rx=14, ry=20, thick=1.8)),
            ("sparks", dict(at="abs", xy=burst, n=12, spread=20, seed=763, drift=(8, 0)))],
        5: [("sparks", dict(at="abs", xy=burst, n=9, spread=22, seed=764, drift=(10, 0)))],
        6: [("sparks", dict(at="abs", xy=burst, n=5, spread=24, seed=765, drift=(12, 1)))],
        7: [("sparks", dict(at="abs", xy=burst, n=2, spread=25, seed=766, drift=(12, 2)))],
    }[i]
    return p, dict(fx=fx)


ANIMS = [
    ("lift_tarot_fan", 3, lift, 14, False),
    ("draw_tarot_fan", 8, draw, 8, True),
    ("release_tarot_fan", 8, release, 16, False),
]
