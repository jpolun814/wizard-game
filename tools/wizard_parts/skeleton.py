"""Draws the skeleton, our own: bare bones, nothing held and nothing worn (owner, 2026-11-29). creature.py makes the game's files of it. Frames are
114 x 79 with the feet on the bottom edge and the body facing right; PixelArt.CHARACTERS has the same size.
usage: python skeleton.py"""
import math

import creature
from creature import add, along
from rig import Canvas, ramp, ik, GY, CX

SIZE = (114, 79)
ANIMATIONS = {"idle": (8, True), "walk": (10, True), "attack": (14, False), "hit": (12, False), "death": (8, False)}  # frames a second, loops

BONE = ramp("#efe6cc", "#c9bb98", "#8d7d66", "#3b2f2c")
OLD = ramp("#b8ab8c", "#8f8068", "#625646", "#2a2222")  # the bones on the far side
SOCKET = (26, 14, 22)
EMBER = (255, 122, 40)
HOT = (255, 214, 120)

THIGH, SHIN = 13.0, 13.0
UPPER, FORE = 10.5, 10.5


def bone(cv, a, b, col, r=1.25, knob=1.9):
    cv.paint(cv.capsule(a, b, r), col, inner_outline=False)
    for end in (a, b):
        cv.paint(cv.ellipse(end, knob, knob), col)


def foot(cv, ankle, col, pitch=0.0):
    toe = along(ankle, 90 + pitch, 5.5)
    cv.paint(cv.capsule(add(ankle, 0, 0.5), add(toe, 0, 0.8), 1.4), col)


def leg(cv, hip, target, col, pitch=0.0):
    knee, ankle = ik(hip, target, THIGH, SHIN, -1)
    bone(cv, hip, knee, col, 1.35)
    bone(cv, knee, ankle, col, 1.1, 1.7)
    foot(cv, ankle, col, pitch)


def hand_of(cv, wrist, deg, col, spread=1.0):
    """A bony hand: a small palm and three fingers along an angle."""
    cv.paint(cv.ellipse(wrist, 1.6, 1.6), col)
    for k in (-1, 0, 1):
        knuckle = along(wrist, deg + 28 * k * spread, 2.2)
        tip = along(knuckle, deg + 12 * k * spread + 18, 2.4)
        cv.paint(cv.capsule(wrist, knuckle, 0.65), col, inner_outline=False)
        cv.paint(cv.capsule(knuckle, tip, 0.55), col, inner_outline=False)


def arm(cv, shoulder, target, col, bend=1, fingers=40.0, spread=1.0):
    elbow, hand = ik(shoulder, target, UPPER, FORE, bend)
    bone(cv, shoulder, elbow, col, 1.15, 1.7)
    bone(cv, elbow, hand, col, 1.0, 1.5)
    hand_of(cv, hand, fingers, col, spread)
    return hand


def skull(cv, c, tilt=0.0, jaw=0.0, eye=1.0):
    ca, sa = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))

    def R(x, y):
        return (c[0] + x * ca - y * sa, c[1] + x * sa + y * ca)

    cv.paint(cv.poly([R(-1, 2.5 + jaw), R(5.5, 3.2 + jaw), R(5, 6 + jaw), R(1, 6 + jaw), R(-2, 3 + jaw)]), BONE, bias=-0.15)  # the jaw
    cv.paint(cv.ellipse(R(0, -0.5), 5.6, 5.2), BONE)
    cv.paint(cv.poly([R(0, 0), R(6, 0), R(6.4, 3.6), R(1, 4)]), BONE)  # the face
    for x in (2, 3, 4):
        for y in (0, 1):
            cv.dot(*R(x, y), SOCKET)
    cv.dot(*R(5.6, 2.2), SOCKET)  # the nose
    for x in (2, 4):
        cv.dot(*R(x, 4 + jaw * 0.5), SOCKET)  # gaps in the teeth
    cv.dot(*R(-2, -3), BONE[2])  # a crack
    cv.dot(*R(-1, -2), BONE[2])
    cv.dot(*R(-1, -1), BONE[2])
    if eye > 0.0:
        cv.dot(*R(3, 0.5), HOT if eye > 0.7 else EMBER)
        cv.glow_disc(R(3, 0.5), 2.6, EMBER, int(120 * eye))


def torso(cv, pelvis, lean, breathe=0.0):
    """Spine, ribs and hips. Returns where the shoulders and the head go."""
    neck = along(pelvis, 180 - lean, 19.0 + breathe)

    def spine(t, forward=0.0):
        return (pelvis[0] + (neck[0] - pelvis[0]) * t + forward, pelvis[1] + (neck[1] - pelvis[1]) * t)

    cv.paint(cv.capsule(spine(0, -1.5), spine(1, -1.5), 1.3), OLD, inner_outline=False)
    for t in (0.08, 0.2, 0.32):
        cv.paint(cv.ellipse(spine(t, -1.0), 1.9, 1.3), BONE)
    for t, out, drop in ((0.46, 5.0, 2.6), (0.60, 6.6, 2.4), (0.74, 7.2, 2.2), (0.88, 6.0, 1.8)):  # ribs, curving round to the front
        back, side, front = spine(t, -1.5), spine(t, out * 0.55), spine(t, out * 0.75)
        cv.paint(cv.capsule(back, side, 0.95), BONE, inner_outline=False)
        cv.paint(cv.capsule(side, add(front, 0, drop), 0.9), BONE, inner_outline=False)
    cv.paint(cv.capsule(spine(0.5, 4.6), spine(0.92, 3.6), 0.8), BONE, inner_outline=False)  # the breastbone
    cv.paint(cv.ellipse(add(pelvis, 0, 0.5), 4.4, 3.0), BONE)
    cv.dot(pelvis[0] + 1, pelvis[1] + 1, SOCKET)
    cv.dot(pelvis[0] + 2, pelvis[1] + 1, SOCKET)
    return spine(0.93, -0.5), spine(1.0, 0.8)


def draw(cv, p):
    """One pose. Hands and feet are (x from the middle, height above the ground)."""
    px, ph, lean = p.get("px", 0.0), p.get("ph", 26.5), p.get("lean", 7.0)
    pelvis = (CX + px, GY - ph)

    def place(pt):
        return (CX + pt[0], GY - 1 - pt[1])

    far_foot, near_foot = p.get("far_foot", (-8, 0)), p.get("near_foot", (6, 0))
    hand, far_hand = p.get("hand", (-3, 23)), p.get("far_hand", (9, 24))

    leg(cv, add(pelvis, -2, 1), place(far_foot), OLD, p.get("far_pitch", 0.0))
    shoulders = (pelvis[0] + math.sin(math.radians(lean)) * 18.0, pelvis[1] - math.cos(math.radians(lean)) * 18.0)
    arm(cv, add(shoulders, -1.5, 0.5), place(far_hand), OLD, p.get("far_elbow", 1), p.get("far_fingers", 45.0), p.get("spread", 1.0))
    near_sh, head = torso(cv, pelvis, lean, p.get("breathe", 0.0))
    leg(cv, add(pelvis, 1.5, 1), place(near_foot), BONE, p.get("near_pitch", 0.0))
    skull(cv, add(head, 1.5 + p.get("head_x", 0.0), -5.5 + p.get("head_y", 0.0)), p.get("head_tilt", 0.0), p.get("jaw", 0.0), p.get("eye", 1.0))
    cv.paint(cv.ellipse(add(near_sh, -1.0, 1.0), 2.2, 2.0), BONE)  # the shoulder's knob
    arm(cv, add(near_sh, -1.0, 1.0), place(hand), BONE, p.get("elbow", 1), p.get("fingers", 30.0), p.get("spread", 1.0))


def heap(cv, settle):
    """What is left: the ribs fallen over, long bones across one another and the skull rolled off."""
    g = GY - 1
    for x0, y0, x1, y1, col in ((-24, 1.0, -14, 3.0, OLD), (9, 1.0, 19, 1.5, OLD)):
        bone(cv, (CX + x0, g - y0), (CX + x1, g - y1), col, 0.9, 1.5)
    up = 1.0 - settle
    cv.paint(cv.capsule((CX - 11, g - 1.0), (CX + 8, g - 1.0), 0.9), OLD)
    for k, x in enumerate((-6, -1, 4)):  # the rib cage on its back: hoops standing up from the spine, with room between them
        high = 9.0 + 3 * up - 1.5 * abs(k - 1)
        cv.paint(cv.capsule((CX + x - 1.5, g - 1.5), (CX + x, g - high), 0.6), BONE, inner_outline=False)
        cv.paint(cv.capsule((CX + x, g - high), (CX + x + 2.5, g - high + 2.5), 0.6), BONE, inner_outline=False)
    cv.paint(cv.ellipse((CX - 12, g - 2.5), 3.2, 2.5), BONE)  # the hips
    cv.dot(CX - 12, g - 3, SOCKET)
    bone(cv, (CX - 22, g - 6 + 4 * settle), (CX - 14, g - 1.0), BONE, 0.9, 1.6)
    bone(cv, (CX + 8, g - 7 + 5.5 * settle), (CX + 13, g - 1.0), BONE, 0.9, 1.4)
    hand_of(cv, (CX - 27, g - 1.5), -80, BONE)
    skull(cv, (CX + 19 + 3 * settle, g - 5.5 - 5 * up), 12 + 20 * settle, 1.0, 0.5 * up)


def poses():
    out = {"idle": [], "walk": [], "attack": [], "hit": [], "death": []}
    for k in range(7):
        t = 2 * math.pi * k / 7
        b = math.sin(t)
        out["idle"].append(dict(ph=26.3 + 0.7 * b, lean=8 + 1.0 * b, breathe=0.4 * b, hand=(-2 - 0.5 * b, 23 + b), far_hand=(10 + 0.5 * b, 25 + b),
                                head_y=0.4 * math.sin(t - 1.0), jaw=max(0.0, math.sin(t - 2.0)), eye=0.85 + 0.15 * math.sin(2 * t)))
    for k in range(7):
        t = 2 * math.pi * k / 7
        s, c = math.sin(t), math.cos(t)
        out["walk"].append(dict(ph=26.0 + 1.3 * abs(c), lean=11, near_foot=(11.5 * s, max(0.0, c) * 6), far_foot=(-11.5 * s, max(0.0, -c) * 6),
                                near_pitch=-18 * max(0.0, c), far_pitch=-18 * max(0.0, -c), hand=(1 - 9 * s, 23 + 2 * max(0.0, -s)),
                                far_hand=(5 + 9 * s, 24 + 2 * max(0.0, s)), fingers=30 - 15 * s, head_y=-0.5 * abs(s)))
    out["attack"] = [  # both claws drawn back, then raked down through whoever is in front
        dict(px=-2, ph=25, lean=0, near_foot=(9, 0), far_foot=(-10, 0), hand=(-14, 38), fingers=-110, far_hand=(8, 34), jaw=1, spread=1.4),
        dict(px=-4, ph=24, lean=-8, near_foot=(10, 0), far_foot=(-11, 0), hand=(-8, 52), elbow=-1, fingers=-150, far_hand=(11, 36), jaw=2, head_tilt=-8, spread=1.5),
        dict(px=1, ph=25, lean=12, near_foot=(12, 0), far_foot=(-11, 0), hand=(17, 47), elbow=-1, fingers=120, far_hand=(-6, 34), jaw=3, spread=1.5),
        dict(px=5, ph=21, lean=27, near_foot=(16, 0), far_foot=(-12, 0), hand=(27, 27), fingers=60, far_hand=(-9, 30), jaw=3, head_tilt=8, spread=1.3, swipe=True),
        dict(px=3, ph=23, lean=19, near_foot=(14, 0), far_foot=(-11, 0), hand=(20, 18), fingers=25, far_hand=(-2, 28), jaw=1, head_tilt=5),
    ]
    out["hit"] = [
        dict(px=-4, ph=25, lean=-12, near_foot=(5, 0), far_foot=(-11, 0), hand=(-16, 32), fingers=-70, far_hand=(6, 40), far_fingers=130, head_x=-2,
             head_tilt=-18, jaw=3, eye=0.4, spread=1.5),
        dict(px=-3, ph=25.5, lean=-5, near_foot=(6, 0), far_foot=(-10, 0), hand=(-11, 26), fingers=-20, far_hand=(9, 32), head_x=-1, head_tilt=-8, jaw=1.5, eye=0.7),
    ]
    out["death"] = [
        dict(px=-3, ph=21, lean=-10, near_foot=(8, 0), far_foot=(-10, 0), hand=(-15, 20), far_hand=(8, 22), head_x=-2, head_tilt=-22, jaw=3, eye=0.5),
        dict(px=-4, ph=12, lean=16, near_foot=(10, 0), far_foot=(-9, 0), hand=(-4, 4), fingers=80, far_hand=(14, 5), far_fingers=80, head_x=2, head_y=4,
             head_tilt=30, jaw=3, eye=0.3),
        dict(heap=0.3),
        dict(heap=1.0),
    ]
    return out


def render(p):
    cv = Canvas()
    if "heap" in p:
        heap(cv, p["heap"])
    else:
        draw(cv, p)
    cv.finish_outline()
    if p.get("swipe"):
        for r in (25, 20, 15):  # three claws' worth
            creature.streak(cv, (CX + p["px"] + 14, GY - 32), r, 150, 70, width=1)
    return creature.frame_of(cv, SIZE)


if __name__ == "__main__":
    creature.build("skeleton", "mobs/skeleton", SIZE, ANIMATIONS, poses(), render)
