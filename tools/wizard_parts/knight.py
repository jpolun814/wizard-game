"""Draws the castle's knight, our own: dark steel, a great helm with a red plume, a crimson tabard, a longsword and a kite shield. creature.py makes the game's
files of it. Frames are 182 x 76 with the feet on the bottom edge and the body facing right; PixelArt.CHARACTERS has the same size.
usage: python knight.py"""
import math

import creature
from creature import add, along
from rig import Canvas, ramp, ik, GY, CX

SIZE = (182, 76)
ANIMATIONS = {"idle": (8, True), "walk": (10, True), "attack": (14, False), "hit": (12, False), "death": (8, False)}  # frames a second, loops

STEEL = ramp("#c6ccdc", "#848ca6", "#50566e", "#191a28")
FAR = ramp("#8a91a8", "#5b6178", "#383c50", "#12131e")  # the limbs on the far side
CLOTH = ramp("#a83a40", "#7a222e", "#4e1424", "#220810")
GOLD = ramp("#f0d080", "#c09040", "#80561e", "#2e1c08")
LEATHER = ramp("#7a5238", "#563624", "#3a2218", "#1c0e0a")
BLADE = ramp("#f4f6fc", "#bcc4d4", "#7a8296", "#262a38")
SLIT = (14, 10, 20)
GLINT = (255, 190, 90)

THIGH, SHIN = 14.0, 14.0
UPPER, FORE = 10.0, 10.0


def leg(cv, hip, target, col, pitch=0.0):
    knee, ankle = ik(hip, target, THIGH, SHIN, -1)
    cv.paint(cv.capsule(hip, knee, 3.0), col)
    cv.paint(cv.capsule(knee, ankle, 2.4), col)
    cv.paint(cv.ellipse(knee, 3.0, 3.0), col)  # the knee's cop
    toe = along(ankle, 90 + pitch, 6.0)
    cv.paint(cv.capsule(add(ankle, -0.5, 0.2), add(toe, 0, 0.8), 1.9), col)


def arm(cv, shoulder, target, col, bend=1):
    elbow, hand = ik(shoulder, target, UPPER, FORE, bend)
    cv.paint(cv.capsule(shoulder, elbow, 2.4), col)
    cv.paint(cv.capsule(elbow, hand, 2.2), col)
    cv.paint(cv.ellipse(elbow, 2.5, 2.5), col)
    cv.paint(cv.ellipse(hand, 2.6, 2.6), col)  # the gauntlet
    return hand


def sword(cv, hand, deg, length=29.0):
    d = (math.sin(math.radians(deg)), math.cos(math.radians(deg)))
    n = (-d[1], d[0])

    def at(t, s):
        return (hand[0] + d[0] * t + n[0] * s, hand[1] + d[1] * t + n[1] * s)

    cv.paint(cv.capsule(at(-4, 0), at(1, 0), 1.2), LEATHER)
    cv.paint(cv.ellipse(at(-5.5, 0), 1.8, 1.8), GOLD)
    cv.paint(cv.poly([at(3, -1.7), at(length - 4, -1.5), at(length, 0), at(length - 4, 1.5), at(3, 1.7)]), BLADE)
    for t in range(5, int(length) - 5, 1):
        cv.dot(*at(t, 0), BLADE[2])  # the fuller
    cv.paint(cv.capsule(at(2.4, -4.4), at(2.4, 4.4), 1.2), GOLD)


def shield(cv, c, tilt=0.0, wide=1.0):
    """A kite shield: round-topped, drawn to a point."""
    ca, sa = math.cos(tilt), math.sin(tilt)

    def R(x, y):
        return (c[0] + x * wide * ca - y * sa, c[1] + x * wide * sa + y * ca)

    outer = [R(x, y) for x, y in ((-7, -9), (-3, -11), (3, -11), (7, -9), (7, -1), (4, 7), (0, 13), (-4, 7), (-7, -1))]
    inner = [R(x, y) for x, y in ((-5.2, -7.6), (-2.4, -9.2), (2.4, -9.2), (5.2, -7.6), (5.2, -1.2), (2.8, 5.6), (0, 10), (-2.8, 5.6), (-5.2, -1.2))]
    cv.paint(cv.poly(outer), STEEL)
    cv.paint(cv.poly(inner), CLOTH)
    cv.paint(cv.capsule(R(0, -8), R(0, 8), 0.9), GOLD, inner_outline=False)
    cv.paint(cv.capsule(R(-4, -3.5), R(4, -3.5), 0.9), GOLD, inner_outline=False)
    cv.paint(cv.ellipse(R(0, -3.5), 2.0, 2.0), STEEL)


def helm(cv, c, tilt=0.0, eye=1.0, plume=0.0):
    ca, sa = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))

    def R(x, y):
        return (c[0] + x * ca - y * sa, c[1] + x * sa + y * ca)

    cv.paint(cv.poly([R(-1, -6), R(-5, -9 + plume * 0.4), R(-11, -7 + plume), R(-13, -2 + plume * 1.6), R(-8, -5 + plume), R(-4, -4)]), CLOTH)
    cv.paint(cv.poly([R(-5.2, -3), R(-3.5, -6), R(0, -7), R(3.5, -6), R(5.6, -3), R(6, 2), R(5, 6), R(-4, 6), R(-5.5, 2)]), STEEL)
    cv.paint(cv.capsule(R(-1, -6), R(2, -6), 0.8), GOLD, inner_outline=False)
    for x in range(0, 7):
        cv.dot(*R(x, -1), SLIT)
    for x in range(2, 6):
        cv.dot(*R(x, 0), SLIT)
    for x, y in ((3, 3), (5, 3), (3, 4.6), (5, 4.6)):
        cv.dot(*R(x, y), SLIT)  # breathing holes
    for y in range(-6, 6):
        cv.dot(*R(1, y if y not in (-1, 0) else -2), STEEL[0])  # the ridge down its face
    if eye > 0.0:
        cv.dot(*R(4, -0.5), GLINT)
        cv.glow_disc(R(4, -0.5), 2.0, GLINT, int(90 * eye))


def draw(cv, p):
    """One pose. Feet and hands are (x from the middle, height above the ground); lean tips the whole upper body, up to lying flat at 90."""
    px, ph, lean = p.get("px", 0.0), p.get("ph", 29.0), p.get("lean", 4.0)
    pelvis = (CX + px, GY - ph)
    a = math.radians(lean)
    up, fwd = (math.sin(a), -math.cos(a)), (math.cos(a), math.sin(a))

    def body(u, v):
        return (pelvis[0] + up[0] * u + fwd[0] * v, pelvis[1] + up[1] * u + fwd[1] * v)

    def place(pt):
        return (CX + pt[0], GY - 1 - pt[1])

    hand, shield_at = p.get("hand", (-9, 26)), p.get("shield_hand", (11, 31))
    behind = p.get("shield_behind", False)

    leg(cv, body(-1, -2), place(p.get("far_foot", (-7, 1))), FAR, p.get("far_pitch", 0.0))
    got = arm(cv, body(16, -2), place(shield_at), FAR, -1)
    if behind and "no_shield" not in p:
        shield(cv, add(got, 1, 0), p.get("shield_tilt", 0.0), 0.8)
    sway = p.get("sway", 0.0)
    cv.paint(cv.poly([body(15, -3), body(14, -7), body(1, -9 - sway), body(-8, -10 - sway * 1.6), body(-5, -5)]), CLOTH, bias=-0.25)  # the short cloak
    leg(cv, body(-1, 2), place(p.get("near_foot", (6, 1))), STEEL, p.get("near_pitch", 0.0))
    cv.paint(cv.capsule(body(1, 0), body(7, 0.5), 4.2), FAR)  # mail at the belly
    cv.paint(cv.poly([body(7, -5), body(15, -6.5), body(18.5, -3), body(18.5, 3), body(14, 6.5), body(8, 5)]), STEEL)  # the breastplate
    cv.paint(cv.poly([body(15, -1), body(15, 5), body(2, 5.5), body(-9, 6 - sway * 0.6), body(-7, 2.5), body(-10, -1 - sway), body(2, -2.5)]), CLOTH)
    cv.paint(cv.capsule(body(14, 2), body(-6, 2.5 - sway * 0.4), 0.8), GOLD, inner_outline=False)
    cv.paint(cv.capsule(body(2.5, -4.6), body(2.5, 5.4), 1.2), LEATHER)
    cv.dot(*body(2.5, 3), GOLD[0])
    helm(cv, body(24.0 + p.get("breathe", 0.0), 1.5 + p.get("head_x", 0.0)), lean * 0.5 + p.get("head_tilt", 0.0), p.get("eye", 1.0), p.get("plume", 0.0))
    if not behind and "no_shield" not in p:
        shield(cv, add(got, 1, 1), p.get("shield_tilt", 0.0), p.get("shield_wide", 0.85))
    shoulder = body(16, 0)
    held = arm(cv, shoulder, place(hand), STEEL, p.get("elbow", 1))
    cv.paint(cv.ellipse(body(16.5, -0.5), 4.4, 3.8), STEEL)  # the pauldron
    cv.paint(cv.capsule(body(14.0, -3.5), body(14.0, 3.0), 0.7), GOLD, inner_outline=False)
    sword(cv, held, p.get("sword", 52.0))
    cv.paint(cv.ellipse(held, 2.2, 2.2), STEEL)


def render(p):
    cv = Canvas()
    if "fallen_shield" in p:
        x, flat = p["fallen_shield"]
        shield(cv, (CX + x, GY - 3 - 7 * (1 - flat)), math.radians(90 * flat), 0.6)
    draw(cv, p)
    cv.finish_outline()
    if p.get("streak"):
        creature.streak(cv, (CX + p["px"] + 9, GY - 36), 38, 160, 62)
    return creature.frame_of(cv, SIZE)


def poses():
    out = {"idle": [], "walk": [], "attack": [], "hit": [], "death": []}
    for k in range(4):
        t = 2 * math.pi * k / 4
        b = math.sin(t)
        out["idle"].append(dict(ph=29.0 + 0.6 * b, breathe=0.4 * b, hand=(-10, 27 + b * 0.8), sword=-42 + 2 * b, shield_hand=(11, 31 + b * 0.8),
                                plume=math.sin(t - 1.3), sway=0.6 * math.sin(t - 1.0), eye=0.8 + 0.2 * b))
    for k in range(8):
        t = 2 * math.pi * k / 8
        s, c = math.sin(t), math.cos(t)
        out["walk"].append(dict(ph=28.2 + 1.3 * abs(c), lean=7, near_foot=(11 * s, 1 + max(0.0, c) * 6), far_foot=(-11 * s, 1 + max(0.0, -c) * 6),
                                near_pitch=-18 * max(0.0, c), far_pitch=-18 * max(0.0, -c), hand=(-9 - 4 * s, 27 + abs(s)), sword=-48 - 7 * s,
                                shield_hand=(11 + 2 * s, 31 + abs(c)), plume=1 + s, sway=2.0 + c))
    out["attack"] = [
        dict(px=-2, ph=28, lean=0, near_foot=(10, 1), far_foot=(-10, 1), hand=(-15, 40), sword=-100, shield_hand=(12, 34), plume=1),
        dict(px=-4, ph=27, lean=-8, near_foot=(11, 1), far_foot=(-11, 1), hand=(-8, 54), elbow=-1, sword=-122, shield_hand=(13, 37), plume=2, head_tilt=-5),
        dict(px=2, ph=28, lean=9, near_foot=(14, 1), far_foot=(-11, 1), hand=(13, 52), elbow=-1, sword=125, shield_hand=(0, 34), shield_behind=True, plume=3, sway=2),
        dict(px=6, ph=23, lean=24, near_foot=(19, 1), far_foot=(-12, 1), hand=(27, 28), sword=64, shield_hand=(-6, 31), shield_behind=True, plume=4, sway=4, streak=True),
        dict(px=4, ph=25, lean=16, near_foot=(16, 1), far_foot=(-11, 1), hand=(20, 21), sword=34, shield_hand=(1, 31), shield_behind=True, plume=2, sway=2),
    ]
    out["hit"] = [
        dict(px=-4, ph=27, lean=-13, near_foot=(6, 1), far_foot=(-12, 1), hand=(-18, 31), sword=-70, shield_hand=(7, 40), head_x=-1.5, head_tilt=-14, eye=0.3, plume=4, sway=-2),
        dict(px=-3, ph=28, lean=-6, near_foot=(7, 1), far_foot=(-10, 1), hand=(-13, 28), sword=-52, shield_hand=(10, 34), head_tilt=-6, eye=0.7, plume=2, sway=-1),
    ]
    out["death"] = [
        dict(px=-3, ph=26, lean=-9, near_foot=(7, 1), far_foot=(-11, 1), hand=(-13, 24), sword=-18, shield_hand=(9, 28), head_tilt=-16, eye=0.6, plume=3),
        # down on one knee, the sword's point in the ground to hold itself up
        dict(px=-4, ph=17, lean=10, near_foot=(8, 1), far_foot=(-17, 2), hand=(12, 29), sword=0, shield_hand=(3, 17), head_tilt=14, eye=0.5, plume=1),
        dict(px=-3, ph=14, lean=34, near_foot=(7, 1), far_foot=(-18, 2), hand=(16, 20), sword=2, shield_hand=(8, 9), no_shield=True, fallen_shield=(-14, 0.2), head_tilt=20, eye=0.3),
        dict(px=-4, ph=10, lean=62, near_foot=(-8, 2), far_foot=(-22, 2), hand=(17, 9), sword=80, shield_hand=(8, 4), no_shield=True, fallen_shield=(-17, 0.6), head_tilt=8, eye=0.2),
        dict(px=-5, ph=7, lean=80, near_foot=(-27, 3), far_foot=(-30, 2), hand=(17, 3), sword=92, shield_hand=(8, 3), no_shield=True, fallen_shield=(-20, 1.0), eye=0.1),
        dict(px=-5, ph=6, lean=88, near_foot=(-31, 2), far_foot=(-29, 2), hand=(16, 2), sword=91, shield_hand=(10, 2), no_shield=True, fallen_shield=(-20, 1.0), eye=0.0),
    ]
    return out


if __name__ == "__main__":
    creature.build("knight", "mobs/knight", SIZE, ANIMATIONS, poses(), render)
