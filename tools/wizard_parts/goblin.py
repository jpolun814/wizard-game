"""Draws the goblin, our own: a squat, pot-bellied, brick-red thing on short bowed legs, with arms nearly to the ground, a dented cooking pot jammed
on its head for a helmet, bat's ears sticking out under it, two tusks rising from a heavy jaw and a sack tied with rope for a tunic. It holds
nothing (the turret that wears it flings plain bolts, so its attack is a throw). creature.py makes the game's files of it. Frames are 72 x 48 with the
feet on the bottom edge and the body facing right; PixelArt.CHARACTERS has the same size.
usage: python goblin.py"""
import math

import creature
from creature import Form, add, tones
from rig import Canvas, ik, GY, CX

SIZE = (72, 48)
ANIMATIONS = {"idle": (8, True), "walk": (10, True), "attack": (14, False), "hit": (12, False), "death": (8, False)}  # frames a second, loops

SKIN = tones("#e08a62", "#b85a42", "#843430", "#541e2a", "#1e0a10")
FAR = tones("#a85442", "#843a34", "#5c2428", "#3c1620", "#16080c")
SACK = tones("#c4b080", "#97825c", "#685640", "#433628", "#18100c")
POT = tones("#a4aab8", "#6a7082", "#434658", "#2a2a3a", "#0e0e16")
BONE = (238, 230, 200)
EYE, HOT = (150, 240, 255), (240, 255, 255)
MOUTH = (46, 8, 16)
ROPE = (112, 78, 44)
RUST = (138, 80, 52)

THIGH, SHIN = 6.0, 6.5
UPPER, FORE = 9.0, 9.5


def leg(cv, hip, target, colors, melt=None):
    knee, ankle = ik(hip, add(target, -0.5, -1.5), THIGH, SHIN, -1)
    limb = Form().add(hip, knee, 3.4, 2.4, k=1).add(knee, ankle, 2.4, 1.7, k=2).add(ankle, add(target, 4.5, -1.0), 2.2, 1.5, k=2)
    limb.paint(cv, colors, 2.5, line=melt is not None, melt=melt)


def arm(cv, shoulder, target, colors, bend=1, open_hand=False, melt=None):
    elbow, hand = ik(shoulder, target, UPPER, FORE, bend)
    limb = Form().add(shoulder, elbow, 2.8, 1.8, k=1).add(elbow, hand, 1.8, 2.4, k=2).add(hand, hand, 2.7, k=1.5)
    limb.paint(cv, colors, 2.8, line=melt is not None, melt=melt)
    if open_hand:  # three thick fingers
        away = math.atan2(hand[1] - elbow[1], hand[0] - elbow[0])
        for k in (-0.75, 0.0, 0.75):
            tip = (hand[0] + math.cos(away + k) * 4.4, hand[1] + math.sin(away + k) * 4.4)
            Form().add(hand, tip, 1.2, 0.8).paint(cv, colors, 1.5)


def head(cv, c, tilt=0.0, jaw=0.0, eye=1.0, pot_slip=0.0):
    ca, sa = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))

    def R(x, y):
        return (c[0] + x * ca - y * sa, c[1] + x * sa + y * ca)

    Form().add(R(3, -1), R(9, -4), 2.0, 0.4, k=1).paint(cv, FAR, 2.0)  # the far ear
    skull = Form().add(R(0, 0), R(1.5, 0.5), 4.6, 4.4, k=1).add(R(1, 3.0 + jaw * 0.4), R(5, 3.5 + jaw * 0.5), 2.6, 2.4, k=2)  # a heavy lower jaw
    skull.paint(cv, SKIN, 3.8)
    Form().add(R(4.5, 0), R(6.5, 0.8), 1.7, 1.5, k=1).paint(cv, SKIN, 1.8, line=True, melt=(R(4, 0), 2.0))  # a snub nose
    ear = Form().add(R(-2.5, 0), R(-8, -1), 2.8, 2.0, k=1).add(R(-8, -1), R(-12, -5), 1.8, 0.3, k=2)
    ear.paint(cv, SKIN, 2.5, line=True)
    for x, y in ((-5, -0), (-6, -0), (-7, -1), (-8, -1), (-9, -2), (-10, -3)):
        cv.dot(*R(x, y), SKIN[3])
    if jaw > 0.8:
        mouth = Form().add(R(1.5, 2.6 + jaw * 0.15), R(5.5, 2.6 + jaw * 0.2), 0.3 + jaw * 0.3)
        cv.px[mouth.d <= 0] = (*MOUTH, 255)
    else:
        for x in range(1, 7):
            cv.dot(*R(x, 2.6), SKIN[4])
    for x in (2, 6):  # tusks
        cv.dot(*R(x, 2.2 + jaw * 0.4), BONE)
        cv.dot(*R(x, 1.2 + jaw * 0.4), BONE)
    if eye > 0.0:
        cv.dot(*R(2, -0.8), EYE)
        cv.dot(*R(3, -0.8), HOT if eye > 0.7 else EYE)
        cv.glow_disc(R(2.5, -0.8), 2.2, EYE, int(100 * eye))
    else:
        cv.dot(*R(2, -0.6), SKIN[4])
        cv.dot(*R(3, -0.6), SKIN[4])
    # the pot, upside down, its handle sticking out behind
    k = pot_slip
    dome = Form().add(R(-1.5, -4.5 - k), R(2.0, -4.5 - k), 3.8, 3.6, k=1)
    dome.paint(cv, POT, 3.2, line=True)
    Form().add(R(-5.5, -2.4 - k), R(6.0, -2.4 - k), 1.2, 1.2).paint(cv, POT, 1.5, line=True)  # its rim
    Form().add(R(-5, -4.0 - k), R(-10, -7.5 - k), 0.9, 0.9).paint(cv, POT, 1.2)  # the handle
    cv.dot(*R(1, -6.0 - k), POT[3])  # a dent
    cv.dot(*R(2, -5.0 - k), POT[3])
    for x, y in ((-3, -5), (3, -4), (-1, -2.4), (4, -2.4)):
        cv.dot(*R(x, y - k), RUST)


def draw(cv, p):
    """One pose. Feet and hands are (x from the middle, height above the ground); lean tips the whole upper body, up to lying flat at 90."""
    px, ph, lean = p.get("px", 0.0), p.get("ph", 11.0), p.get("lean", 18.0)
    pelvis = (CX + px, GY - ph)
    a = math.radians(lean)
    up, fwd = (math.sin(a), -math.cos(a)), (math.cos(a), math.sin(a))

    def body(u, v):
        return (pelvis[0] + up[0] * u + fwd[0] * v, pelvis[1] + up[1] * u + fwd[1] * v)

    def place(pt):
        return (CX + pt[0], GY - 1 - pt[1])

    leg(cv, body(0, -2.5), place(p.get("far_foot", (-5, 0))), FAR)
    arm(cv, body(10, -2), place(p.get("far_hand", (-9, 9))), FAR, p.get("far_elbow", 1), p.get("far_open", False))
    torso = Form().add(body(1, 1), body(4, 2), 5.6, 6.2, k=1).add(body(4, 2), body(10, 0), 6.2, 4.6, k=3)  # the belly, then narrow shoulders
    torso.paint(cv, SKIN, 5.5)
    leg(cv, body(0, 2.0), place(p.get("near_foot", (5, 0))), SKIN, melt=(body(0, 2.0), 3.0))
    sway = p.get("sway", 0.0)
    sack = Form().add(body(10, -0.5), body(4, 1.5), 4.4, 6.0, k=1).add(body(4, 1.5), body(-1.5, 0.5 - sway * 0.4), 6.0, 5.6, k=3)
    sack.paint(cv, SACK, 5.0, line=True)
    for v in range(-6, 8):
        cv.dot(*body(2.5, v), ROPE)  # the belt
    cv.dot(*body(1.5, 5), ROPE)
    cv.dot(*body(0.5, 5.5), ROPE)
    for u, v in ((7, 3), (6, 3), (6, 2), (-0.5, -2)):
        cv.dot(*body(u, v), SACK[3])  # a patch and a tear
    head(cv, add(body(13, 3), p.get("head_x", 0.0) + 1.0, p.get("head_y", 0.0)), p.get("head_tilt", 0.0), p.get("jaw", 0.0), p.get("eye", 1.0), p.get("pot", 0.0))
    shoulder = body(9.5, -0.5)
    arm(cv, shoulder, place(p.get("hand", (9, 6))), SKIN, p.get("elbow", 1), p.get("open", False), melt=(shoulder, 3.0))


def render(p):
    cv = Canvas()
    draw(cv, p)
    cv.finish_outline()
    if p.get("streak"):
        creature.streak(cv, (CX + p["px"] + 3, GY - 20), 18, 150, 80, width=1)
    return creature.frame_of(cv, SIZE)


def poses():
    out = {"idle": [], "walk": [], "attack": [], "hit": [], "death": []}
    for k in range(8):
        t = 2 * math.pi * k / 8
        b = math.sin(t)
        out["idle"].append(dict(ph=11 + 0.6 * b, lean=18 + 2 * b, hand=(9 + 0.5 * b, 6 + b), far_hand=(-9 - 0.5 * b, 9 + b),
                                head_y=0.7 * math.sin(t - 1.2), pot=max(0.0, math.sin(t - 2.2)), jaw=max(0.0, math.sin(t - 2.0)), eye=0.85 + 0.15 * b))
    for k in range(8):  # a waddle
        t = 2 * math.pi * k / 8
        s, c = math.sin(t), math.cos(t)
        out["walk"].append(dict(ph=10.4 + 1.6 * abs(c), lean=22 + 5 * s, near_foot=(6 * s, max(0.0, c) * 3.5), far_foot=(-6 * s, max(0.0, -c) * 3.5),
                                hand=(8 - 6 * s, 7 + abs(c)), far_hand=(-5 + 6 * s, 9 + abs(s)), head_y=-0.6 * abs(s), pot=max(0.0, -abs(c) + 0.7), sway=1.5 * c))
    # it winds the near arm back over the pot, then flings it forward
    out["attack"] = [
        dict(px=-1, ph=11, lean=8, near_foot=(6, 0), far_foot=(-6, 0), hand=(-8, 18), open=True, far_hand=(10, 15), far_open=True, jaw=1),
        dict(px=-2, ph=11, lean=-2, near_foot=(6, 0), far_foot=(-7, 0), hand=(-12, 27), elbow=-1, open=True, far_hand=(12, 18), far_open=True, jaw=2, head_tilt=-8, pot=1),
        dict(px=-3, ph=11, lean=-6, near_foot=(6, 0), far_foot=(-7, 0), hand=(-13, 29), elbow=-1, open=True, far_hand=(13, 19), far_open=True, jaw=2.5, head_tilt=-12, pot=1.5),
        dict(px=3, ph=10, lean=40, near_foot=(10, 0), far_foot=(-8, 0), hand=(23, 18), open=True, far_hand=(-12, 17), jaw=3, head_tilt=6, sway=2, pot=2, streak=True),
        dict(px=2, ph=10, lean=36, near_foot=(9, 0), far_foot=(-8, 0), hand=(20, 10), open=True, far_hand=(-11, 15), jaw=1.5, sway=1, pot=0.5),
        dict(px=1, ph=11, lean=24, near_foot=(6, 0), far_foot=(-6, 0), hand=(13, 6), far_hand=(-9, 10), jaw=0.5),
    ]
    out["hit"] = [
        dict(px=-3, ph=11, lean=-14, near_foot=(4, 0), far_foot=(-8, 0), hand=(13, 18), open=True, far_hand=(-13, 20), far_open=True, head_tilt=-20, jaw=3, eye=0.4, pot=3),
        dict(px=-2, ph=11, lean=-2, near_foot=(4, 0), far_foot=(-7, 0), hand=(12, 12), open=True, far_hand=(-11, 14), head_tilt=-9, jaw=2, eye=0.6, pot=2),
        dict(px=-1, ph=11, lean=10, near_foot=(5, 0), far_foot=(-6, 0), hand=(10, 8), far_hand=(-10, 11), head_tilt=-4, jaw=1, eye=0.8, pot=0.5),
    ]
    out["death"] = [
        dict(px=-3, ph=10.5, lean=-18, near_foot=(5, 0), far_foot=(-8, 0), hand=(11, 16), open=True, far_hand=(-14, 16), far_open=True, head_tilt=-18, jaw=3, eye=0.5, pot=3),
        dict(px=-3, ph=7, lean=14, near_foot=(7, 0), far_foot=(-11, 0), hand=(14, 3), far_hand=(-9, 4), head_tilt=16, jaw=2, eye=0.35, pot=2),
        dict(px=-4, ph=7.5, lean=60, near_foot=(-11, 1), far_foot=(-14, 0), hand=(15, 2), far_hand=(4, 2), head_y=1, jaw=1.5, eye=0.2, pot=1),
        dict(px=-6, ph=7, lean=88, near_foot=(-17, 0), far_foot=(-16, 0), hand=(13, 1), open=True, far_hand=(3, 1), head_x=-1, head_y=-1, jaw=1, eye=0.0),
    ]
    return out


if __name__ == "__main__":
    creature.build("goblin", "mobs/goblin", SIZE, ANIMATIONS, poses(), render)
