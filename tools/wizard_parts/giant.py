"""Draws the giant, our own: a hulking bald brute with a heavy brow, a ragged dark beard and a tusk, dressed in rough hides, carrying a great studded club
(owner, 2026-11-29: a giant with a club). creature.py makes the game's files of it. Frames are 292 x 192, one art pixel to one world pixel (the
design below is in units of two pixels, rig.fine), with the feet on the bottom edge and the body facing
right; PixelArt.CHARACTERS has the same size. The attack's fourth frame is the blow: mob.gd holds the first three for as long as the giant's wind-up.
usage: python giant.py"""
import math

import creature
import rig
from creature import Form, add, along, mix, tones
from rig import Canvas, ik, GY, CX

SIZE = (292, 192)
ANIMATIONS = {"idle": (8, True), "walk": (10, True), "attack": (14, False), "hit": (12, False), "death": (8, False)}  # frames a second, loops

SKIN = tones("#d0b298", "#a68674", "#77595a", "#51394a", "#1e1018")
FAR = tones("#8e7168", "#725654", "#543e48", "#3a2a38", "#150b12")
HIDE = tones("#8a6a46", "#664a34", "#46302a", "#2e1e22", "#120a0c")
HAIR = tones("#5a3e38", "#40282c", "#2c1a24", "#1e101a", "#0c060a")
WOOD = tones("#b08254", "#86583a", "#5c382c", "#3c2222", "#180c0c")
IRON = tones("#c2c8da", "#868ea6", "#565c74", "#34384c", "#14151e")
BONE = tones("#f4ecd0", "#d6c8a4", "#a09274", "#6c5e4c", "#2a2018")
EYE = (255, 170, 60)
MOUTH = (84, 22, 30)

THIGH, SHIN = 23.0, 20.0
LIFT = 6.0  # how much higher than its pose says everything stands while it is upright
UPPER, FORE = 17.0, 17.0
CLUB = 33.0  # from the hand to the middle of the club's head


def leg(cv, hip, target, colors, melt=None):
    knee, ankle = ik(hip, add(target, -1.0, -4.0), THIGH, SHIN, -1)
    limb = Form().add(hip, knee, 8.2, 5.4, k=1).add(knee, mix(knee, ankle, 0.35), 5.6, 6.0, k=4).add(mix(knee, ankle, 0.35), ankle, 6.0, 3.8, k=3)
    limb.add(ankle, add(target, 7.0, -2.5), 4.0, 2.8, k=3).add(add(target, -2, -3), add(target, 4, -2.5), 3.4, 3.0, k=3)
    limb.paint(cv, colors, 6.0, line=melt is not None, melt=melt)
    for x in (4, 7):  # toes
        cv.dot(target[0] + x, target[1] - 1, colors[4])
        cv.dot(target[0] + x, target[1] - 2, colors[4])


def arm(cv, shoulder, target, colors, bend=1, melt=None):
    elbow, hand = ik(shoulder, target, UPPER, FORE, bend)
    limb = Form().add(shoulder, mix(shoulder, elbow, 0.5), 7.4, 6.8, k=1).add(mix(shoulder, elbow, 0.5), elbow, 6.8, 4.6, k=3)
    limb.add(elbow, mix(elbow, hand, 0.35), 5.0, 6.4, k=3).add(mix(elbow, hand, 0.35), hand, 6.4, 3.8, k=3).add(hand, hand, 5.0, k=2.5)
    limb.paint(cv, colors, 6.0, line=melt is not None, melt=melt)
    wrap = Form().add(mix(elbow, hand, 0.58), mix(elbow, hand, 0.82), 5.4, 4.6)  # a strap of hide round the wrist
    wrap.paint(cv, HIDE, 4.0, line=True)
    return hand


def fist(cv, hand, colors):
    Form().add(add(hand, -1, 0), add(hand, 2, 0), 4.6, 4.2).paint(cv, colors, 4.0, line=True)
    for k in (-2, 1):
        cv.dot(hand[0] + 2, hand[1] + k, colors[4])
        cv.dot(hand[0] + 3, hand[1] + k, colors[4])


def club(cv, hand, deg):
    """A tree's limb: narrow at the grip, knotted and heavy at the head, banded and studded with iron."""
    d = (math.sin(math.radians(deg)), math.cos(math.radians(deg)))
    n = (-d[1], d[0])

    def at(t, s=0.0):
        return (hand[0] + d[0] * t + n[0] * s, hand[1] + d[1] * t + n[1] * s)

    for t, s, side in ((CLUB - 8, 5.0, 1), (CLUB, 6.0, -1), (CLUB + 2, 5.5, 1)):  # iron spikes, their roots hidden in the wood
        Form().add(at(t, s * side), at(t + 1.5, (s + 5.0) * side), 2.0, 0.3).paint(cv, IRON, 2.0)
    wood = Form().add(at(-9), at(6), 2.4, 2.2, k=1).add(at(6), at(CLUB - 10), 2.2, 4.4, k=3).add(at(CLUB - 10), at(CLUB), 4.4, 6.6, k=4)
    wood.add(at(CLUB), at(CLUB + 1), 6.6, 6.0, k=3).add(at(CLUB - 6, 4.0), at(CLUB - 5, 4.5), 2.6, k=3).add(at(CLUB - 14, -2.5), at(CLUB - 13, -3.0), 1.8, k=2)
    wood.paint(cv, WOOD, 6.0, line=True, melt=(at(0), 6.0))
    for t, s in ((12, 0.5), (13, 0.5), (14, 0.0), (19, -1.0), (20, -1.0), (CLUB - 3, 2.0), (CLUB - 2, 2.0), (CLUB, -1.0)):  # the grain
        cv.dot(*at(t, s), WOOD[3])
    for s in range(-6, 7):
        cv.dot(*at(CLUB - 3.5, s), IRON[1] if s < 2 else IRON[2])
        cv.dot(*at(CLUB - 4.5, s), IRON[3])
    cv.dot(*at(-10), WOOD[2])


def face(cv, c, tilt=0.0, jaw=0.0, eye=1.0):
    ca, sa = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))

    def R(x, y):
        return (c[0] + x * ca - y * sa, c[1] + x * sa + y * ca)

    skull = Form().add(R(-1, -2), R(1, -1.5), 7.8, 7.6, k=1)
    skull.add(R(0, 2), R(6, 5 + jaw * 0.6), 5.6, 3.8, k=4)  # the jaw, thrust forward
    skull.add(R(1, -3.5), R(8, -2.5), 2.8, 2.2, k=2.5)  # the brow
    skull.paint(cv, SKIN, 7.0)
    Form().add(R(6.5, -0.5), R(9.5, 1.5), 1.8, 2.5, k=2).paint(cv, SKIN, 2.5, line=True, melt=(R(6, -1.5), 2.5))  # the nose
    ear = Form().add(R(-4.5, -0.5), R(-7.5, -4), 2.6, 0.8)
    ear.paint(cv, SKIN, 2.5, line=True)
    beard = Form().add(R(-3, 4), R(3, 8 + jaw), 3.4, 4.2, k=2).add(R(3, 8 + jaw), R(5, 15 + jaw), 4.0, 0.4, k=3)
    beard.add(R(-1, 8), R(-2, 13 + jaw), 2.4, 0.3, k=2.5).add(R(5, 8 + jaw), R(9, 11 + jaw), 2.0, 0.3, k=2)
    beard.paint(cv, HAIR, 4.0)
    if jaw > 0.8:
        mouth = Form().add(R(3, 4.5 + jaw * 0.3), R(8, 4.5 + jaw * 0.5), 0.5 + jaw * 0.35)
        cv.px[mouth.d <= 0] = (*MOUTH, 255)
    else:
        for x in range(3, 9):
            cv.dot(*R(x, 4.5), SKIN[4])
    Form().add(R(6.5, 5.5 + jaw * 0.6), R(7.5, 2.5 + jaw * 0.4), 1.1, 0.3).paint(cv, BONE, 1.5)  # the tusk
    for x in range(1, 9):
        cv.dot(*R(x, -1.2), SKIN[4] if x > 2 else SKIN[3])  # the shadow under the brow
    if eye > 0.0:
        cv.dot(*R(4, -0.2), EYE)
        cv.dot(*R(5, -0.2), (255, 214, 130) if eye > 0.7 else EYE)
    else:
        cv.dot(*R(4, 0), SKIN[4])
        cv.dot(*R(5, 0), SKIN[4])
    Form().add(R(-6, -5), R(-9, 3), 2.8, 0.4, k=2).add(R(-5, -7), R(-9, -3), 2.4, 0.4, k=2.5).paint(cv, HAIR, 3.0)  # a fringe of hair at the back


def draw(cv, p):
    """One pose. Feet and hands are (x from the middle, height above the ground); lean tips the whole upper body, up to lying flat at 90."""
    px, ph, lean = p.get("px", 0.0), p.get("ph", 38.0), p.get("lean", 15.0)
    lift = LIFT * (1.0 - min(abs(lean), 90.0) / 90.0)
    pelvis = (CX + px, GY - ph - lift)
    a = math.radians(lean)
    up, fwd = (math.sin(a), -math.cos(a)), (math.cos(a), math.sin(a))

    def body(u, v):
        return (pelvis[0] + up[0] * u + fwd[0] * v, pelvis[1] + up[1] * u + fwd[1] * v)

    def place(pt):
        return (CX + pt[0], GY - 1 - pt[1])

    hand, far_hand = (add(place(p.get(key, at)), 0.0, -lift) for key, at in (("hand", (23, 40)), ("far_hand", (-15, 37))))
    sway = p.get("sway", 0.0)

    if "club_at" in p:  # let go of: it stands, falls and lies on its own, behind its owner
        x, h, deg = p["club_at"]
        club(cv, place((x, h)), deg)
    leg(cv, body(-1, -4), place(p.get("far_foot", (-11, 1))), FAR)
    arm(cv, body(25, -6), far_hand, FAR, p.get("far_elbow", 1))
    torso = Form().add(body(0, 0), body(9, 1.5), 9.0, 10.8, k=1)  # hips and gut
    torso.add(body(9, 1.5), body(22, 0), 10.8, 12.4, k=7).add(body(25, -5), body(28, 2), 10.0, 10.5, k=7)  # chest and the heap of its shoulders
    torso.add(body(28, 2), body(36, 8), 7.0, 5.6, k=5)  # the neck
    torso.paint(cv, SKIN, 11.0)
    for u, v in ((19, 5), (19, 6), (19, 7), (19, 8), (20, 9), (20, 4), (8, 9), (7, 9), (8, 10)):  # the breast and the navel
        cv.dot(*body(u, v), SKIN[3])
    leg(cv, body(-1, 3), place(p.get("near_foot", (10, 1))), SKIN, melt=(body(-1, 3), 8.0))
    skirt = Form().add(body(3, -7), body(3, 8), 3.8, 3.8, k=1).add(body(2, -6), body(-9, -8 - sway), 4.6, 2.2, k=3)
    skirt.add(body(2, 0), body(-11, 1 - sway * 0.6), 5.0, 1.6, k=3).add(body(2, 6), body(-8, 9 + sway * 0.4), 4.6, 1.8, k=3)
    skirt.paint(cv, HIDE, 5.0, line=True)
    strap = Form().add(body(5, 9), body(18, 2), 2.8, 3.2, k=1).add(body(18, 2), body(31, -5), 3.2, 4.6, k=2)  # a hide slung over the far shoulder
    strap.paint(cv, HIDE, 4.0, line=True)
    for s in range(-8, 10):
        cv.dot(*body(3.0, s), HAIR[2])  # the rope belt
        cv.dot(*body(4.0, s), HIDE[0])
    face(cv, add(body(38, 11), p.get("head_x", 0.0), p.get("head_y", 0.0)), p.get("head_tilt", 0.0) + lean * 0.3, p.get("jaw", 0.0), p.get("eye", 1.0))
    shoulder = body(26, -2)
    held = arm(cv, shoulder, hand, SKIN, p.get("elbow", 1), melt=(shoulder, 9.0))
    if "club_at" not in p:
        club(cv, held, p.get("club", 0.0))
        fist(cv, held, SKIN)


def render(p):
    cv = Canvas()
    draw(cv, p)
    cv.finish_outline()
    if p.get("streak"):
        creature.streak(cv, (CX + p["px"] + 12, GY - 44), 46, 155, 62, width=4)
    return creature.frame_of(cv, SIZE)


def poses():
    out = {"idle": [], "walk": [], "attack": [], "hit": [], "death": []}
    for k in range(10):
        t = 2 * math.pi * k / 10
        b = math.sin(t)
        out["idle"].append(dict(ph=38 + 0.8 * b, lean=15 + 1.5 * b, hand=(30 + 0.4 * b, 35 + b), club=135.0 + 1.5 * b, far_hand=(-15 - 0.8 * b, 37 + 1.5 * b),
                                head_y=0.7 * math.sin(t - 1.2), jaw=max(0.0, math.sin(t - 2.0)) * 1.4, eye=0.85 + 0.15 * b))
    for k in range(12):
        t = 2 * math.pi * k / 12
        s, c = math.sin(t), math.cos(t)
        out["walk"].append(dict(ph=37 + 1.8 * abs(c), lean=19, near_foot=(1 + 15 * s, 1 + max(0.0, c) * 8), far_foot=(-1 - 15 * s, 1 + max(0.0, -c) * 8),
                                hand=(28 - 3 * s, 36 + abs(c)), club=136 + 4 * s, far_hand=(-8 + 12 * s, 37 + 2 * abs(s)), head_y=-0.8 * abs(s), sway=2 * c))
    out["attack"] = [
        dict(px=-3, ph=39, lean=4, near_foot=(14, 1), far_foot=(-15, 1), hand=(14, 50), club=140, far_hand=(-16, 46), jaw=1.5),
        dict(px=-6, ph=38, lean=-5, near_foot=(15, 1), far_foot=(-17, 1), hand=(-8, 63), elbow=-1, club=-107, far_hand=(14, 58), jaw=3, head_tilt=-10),
        dict(px=-7, ph=37, lean=-9, near_foot=(16, 1), far_foot=(-18, 1), hand=(-16, 65), elbow=-1, club=-96, far_hand=(18, 56), jaw=3.5, head_tilt=-14),
        dict(px=7, ph=32, lean=34, near_foot=(24, 1), far_foot=(-19, 1), hand=(34, 28), club=54, far_hand=(-20, 48), jaw=3.5, head_tilt=4, sway=4, streak=True),
        dict(px=6, ph=33, lean=30, near_foot=(23, 1), far_foot=(-18, 1), hand=(31, 23), club=52, far_hand=(-17, 40), jaw=1.5, sway=2),
    ]
    out["hit"] = [
        dict(px=-6, ph=39, lean=-4, near_foot=(10, 1), far_foot=(-17, 1), hand=(27, 42), club=122, far_hand=(-22, 52), head_x=-2, head_tilt=-20, jaw=4, eye=0.4),
        dict(px=-5, ph=39, lean=0, near_foot=(10, 1), far_foot=(-15, 1), hand=(28, 39), club=128, far_hand=(-19, 45), head_tilt=-12, jaw=2.5, eye=0.6),
        dict(px=-3, ph=40, lean=7, near_foot=(10, 1), far_foot=(-13, 1), hand=(29, 36), club=133, far_hand=(-16, 40), head_tilt=-5, jaw=1, eye=0.8),
    ]
    out["death"] = [
        dict(px=-5, ph=38, lean=-6, near_foot=(11, 1), far_foot=(-16, 1), hand=(18, 34), far_hand=(-20, 40), club_at=(30, 36, 140), head_tilt=-18, jaw=4, eye=0.6),
        dict(px=-6, ph=24, lean=18, near_foot=(9, 1), far_foot=(-26, 2), hand=(20, 18), far_hand=(-10, 20), club_at=(28, 20, 112), head_tilt=14, jaw=2, eye=0.4),
        dict(px=-8, ph=19, lean=52, near_foot=(-6, 1), far_foot=(-32, 2), hand=(31, 8), far_hand=(8, 5), club_at=(24, 5, 90), head_tilt=6, jaw=2, eye=0.25),
        dict(px=-10, ph=13, lean=80, near_foot=(-38, 3), far_foot=(-42, 2), hand=(17, 3), far_hand=(6, 4), club_at=(24, 3, 90), head_y=-7, jaw=1, eye=0.1),
        dict(px=-10, ph=11, lean=88, near_foot=(-42, 2), far_foot=(-40, 2), hand=(16, 3), far_hand=(5, 3), club_at=(24, 2, 90), head_y=-8, jaw=0.5, eye=0.0),
    ]
    return out


if __name__ == "__main__":
    rig.fine(2)
    creature.build("giant", "mobs/giant", SIZE, ANIMATIONS, poses(), render)
