"""Draws the brown bear of Wild Shape, our own: thick brown fur, a high hump over the shoulders, small round ears, a pale muzzle and long claws. It stands
and runs on all fours, and rears up on its hind legs to swipe (owner, 2026-11-29). creature.py makes the game's files of it. It wears a wizard's animation
names ("release" is the whole swipe: up, strike, down). Frames are 150 x 112 with the feet on the bottom edge and the body facing right, drawn at their size
in the game; PixelArt.CHARACTERS has the same size.
usage: python bear.py"""
import math

import creature
from creature import Form, add, along, mix, tones
from rig import Canvas, ik, GY, CX

SIZE = (150, 112)
# frames a second and loops. "release" is as long as WildShape.CLAW_COOLDOWN, and its fifth frame, the strike, begins at WildShape.CLAW_DELAY
ANIMATIONS = {"idle": (8, True), "run": (12, True), "jump": (10, False), "fall": (8, True), "release": (12, False), "hit": (12, False), "death": (9, False)}

FUR = tones("#bd8a5c", "#8f6240", "#66422e", "#442b24", "#180d0c")
FAR = tones("#8a6144", "#684631", "#4a3026", "#33211e", "#120a0a")
MUZZLE = tones("#d9b38a", "#b08a66", "#82624a", "#5a4234", "#180d0c")
CLAW = tones("#f6eeda", "#d8ccaa", "#a29478", "#746750", "#2a2216")
EYE = (255, 190, 80)
FANG = (244, 238, 224)
MOUTH = (112, 30, 38)
EAR_IN = (150, 98, 84)

THIGH, SHIN = 15.0, 14.0
UPPER, FORE = 15.5, 15.5


def claws(cv, toe, deg, length=3.2):
    """Long blunt hooks out of the front of a paw: three apart from one another along the ground, or spread like a rake when the paw is off it."""
    if 60.0 <= deg <= 100.0:
        for k in range(3):
            x, y = toe[0] - 3.0 * k, toe[1] + 0.5
            cv.dot(x, y, CLAW[0])
            cv.dot(x + 1, y, CLAW[1])
            cv.dot(x + 1, y + 1, CLAW[2])
        return
    for k in (-1, 0, 1):
        root = along(toe, deg + 34 * k, 1.8)
        Form().add(root, along(root, deg + 34 * k - 25, length), 1.1, 0.35).paint(cv, CLAW, 1.5)


def hind_leg(cv, hip, paw, colors, melt=None):
    """A bear walks on the whole sole (plantigrade): a great haunch, a thick shin dropping nearly straight to the heel, and a long flat foot on the
    ground. paw: the middle of the foot."""
    knee, ankle = ik(hip, add(paw, -3.0, -3.5), THIGH, SHIN, -1)
    leg = Form().add(hip, knee, 11.5, 8.0, k=1).add(knee, ankle, 8.0, 5.8, k=5)
    leg.add(add(paw, -5.0, -0.8), add(paw, 8.0, -0.4), 3.8, 2.8, k=2.5).add(ankle, add(paw, -3.0, -1.0), 5.4, 3.8, k=3)  # the sole, heel and all
    leg.paint(cv, colors, 7.0, line=melt is not None, melt=melt)
    claws(cv, add(paw, 9.0, 0.0), 86, 2.4)


def front_leg(cv, shoulder, target, colors, bend=1, deg=90.0, melt=None, reach=1.0):
    """A heavy post, hardly narrower at the wrist than above it, set on a broad flat paw. reach: stretched out in a strike. deg: where the paw points
    (90: forward along the ground)."""
    elbow, wrist = ik(shoulder, add(target, -1.0, -1.5), UPPER * reach, FORE * reach, bend)
    arm = Form().add(shoulder, elbow, 9.5, 7.2, k=1).add(elbow, wrist, 7.2, 5.4, k=5)
    arm.add(wrist, along(wrist, deg, 5.0), 5.0, 3.4, k=4)
    arm.paint(cv, colors, 6.0, line=melt is not None, melt=melt)
    claws(cv, along(wrist, deg, 7.0), deg - 12, 3.8)


def head(cv, c, tilt=0.0, jaw=0.0, eye=1.0, ears=0.0, neck_from=None):
    ca, sa = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))

    def R(x, y):
        return (c[0] + x * ca - y * sa, c[1] + x * sa + y * ca)

    def ear(at, colors):
        Form().add(at, at, 4.2).paint(cv, colors, 3.0, line=True)
        for x, y in ((0, 0), (0, 1), (1, 0), (1, 1)):
            cv.dot(at[0] + x - 0.5, at[1] + y - 0.5, EAR_IN)

    ear(R(1.0 - ears, -9.5 + ears), FAR)
    Form().add(R(2, 5), R(11, 6.5 + jaw), 3.6, 2.2).paint(cv, FAR, 3.0)  # the lower jaw
    if jaw > 0.6:
        mouth = Form().add(R(4, 4.6 + jaw * 0.3), R(12, 4.6 + jaw * 0.6), 0.6 + jaw * 0.4, 0.5 + jaw * 0.4)
        cv.px[mouth.d <= 0] = (*MOUTH, 255)
    skull = Form()
    if neck_from is not None:
        skull.add(neck_from, R(-3, 0), 13.0, 8.5, k=1)
    skull.add(R(-2, 0), R(1, 0), 10.0, 9.0, k=5).add(R(-4, 4), R(0, 6), 6.0, 4.0, k=4)  # a broad round head with full cheeks
    skull.paint(cv, FUR, 8.0)
    Form().add(R(6, 1.5), R(13, 2.0), 4.6, 3.0, k=2).paint(cv, MUZZLE, 4.0)
    ear(R(-6.0 - ears, -8.0 + ears), FUR)
    for x, y in ((14, 0), (15, 0), (14, 1), (15, 1), (16, 0), (13, 0)):  # the nose
        cv.dot(*R(x, y), (30, 18, 20))
    cv.dot(*R(14, 0), (92, 70, 70))
    for x in (3, 4, 5, 6):  # the brow
        cv.dot(*R(x, -4), FUR[4])
    if jaw > 0.6:
        for x in (7, 11):
            cv.dot(*R(x, 4.8), FANG)
        cv.dot(*R(10, 4.8 + jaw), FANG)
    else:
        for x in range(8, 14):
            cv.dot(*R(x, 4.2), MUZZLE[4])
    if eye > 0.0:
        cv.dot(*R(4, -2.5), EYE)
        cv.dot(*R(5, -2.5), (40, 20, 14))
    else:
        cv.dot(*R(4, -2.5), FUR[4])
        cv.dot(*R(5, -2.5), FUR[4])


def draw(cv, p):
    """One pose, given as (x from the middle, height above the ground) for the hips, chest, head, paws and front paws."""
    def place(pt):
        return (CX + pt[0], GY - 1 - pt[1])

    hip, chest, skull_at = place(p["hip"]), place(p["chest"]), place(p["head"])
    near_paw, far_paw = place(p["near_paw"]), place(p["far_paw"])
    near_hand, far_hand = place(p["near_hand"]), place(p["far_hand"])
    along_back = ((chest[0] - hip[0]), (chest[1] - hip[1]))
    length = math.hypot(*along_back) or 1.0
    ux, uy = along_back[0] / length, along_back[1] / length
    nx, ny = uy, -ux  # out of the back

    def spine(t, out):
        return (hip[0] + (chest[0] - hip[0]) * t + nx * out, hip[1] + (chest[1] - hip[1]) * t + ny * out)

    hind_leg(cv, add(hip, 4, 1), far_paw, FAR)
    front_leg(cv, add(chest, 5, 2), far_hand, FAR, p.get("far_elbow", 1), p.get("far_claws", 90.0))
    body = Form()
    body.add(hip, spine(0.5, -1.0), 15.5, 15.0, k=1).add(spine(0.5, -1.0), chest, 15.0, 16.5, k=8)
    body.add(spine(0.72, 6.0), spine(0.98, 6.5), 9.0, 12.5, k=8)  # the hump over its shoulders
    body.add(add(hip, -ux * 12.0 + nx * 6.0, -uy * 12.0 + ny * 6.0), add(hip, -ux * 18.0 + nx * 4.0, -uy * 18.0 + ny * 4.0), 3.4, 2.0, k=4)  # the stub of a tail
    for t, out, up, back in ((0.2, 13.0, 3.5, 5.0), (0.45, 13.0, 3.5, 6.0), (0.7, 17.0, 3.5, 6.0), (0.95, 17.5, 3.5, 6.0)):  # shag along the back
        root = spine(t, out)
        body.add(root, (root[0] + nx * up - ux * back, root[1] + ny * up - uy * back), 2.8, 0.2, k=3)
    body.paint(cv, FUR, 14.0)
    head(cv, skull_at, p.get("head_tilt", 0.0), p.get("jaw", 0.0), p.get("eye", 1.0), p.get("ears", 0.0), neck_from=mix(chest, skull_at, 0.2))
    hind_leg(cv, add(hip, -1, 1), near_paw, FUR, melt=(add(hip, -1, 1), 13.0))
    front_leg(cv, add(chest, -2, 3), near_hand, FUR, p.get("elbow", 1), p.get("claws", 90.0), melt=(add(chest, -2, 3), 11.0), reach=p.get("reach", 1.0))


# on all fours, standing: what the other poses start from
STAND = dict(hip=(-23, 33), chest=(12, 37), head=(34, 36), near_paw=(-21, 3), far_paw=(-31, 3), near_hand=(10, 4), far_hand=(20, 4))
# up on the hind legs
REARED = dict(hip=(-9, 34), chest=(0, 64), head=(11, 85), near_paw=(-6, 3), far_paw=(-18, 3), near_hand=(23, 55), far_hand=(27, 62))


def pose(base, **changes):
    return dict(base, **changes)


def poses():
    out = {name: [] for name in ANIMATIONS}
    for k in range(8):
        b = math.sin(2 * math.pi * k / 8)
        out["idle"].append(pose(STAND, hip=(-23, 33 + 0.4 * b), chest=(12, 37 + 1.1 * b), head=(34, 36 + 1.4 * math.sin(2 * math.pi * k / 8 - 0.9)),
                                jaw=1.0 * max(0.0, b)))
    for k in range(8):  # a heavy bound: the front pair reaches as the back pair gathers
        t = 2 * math.pi * k / 8
        s, c = math.sin(t), math.cos(t)
        out["run"].append(dict(hip=(-23 + 2 * s, 33 + 3 * c), chest=(12, 36 - 3 * c), head=(34, 35 - 3.5 * c),
                               near_paw=(-20 + 12 * s, 3 + max(0.0, c) * 9), far_paw=(-26 + 12 * math.sin(t - 0.6), 3 + max(0.0, math.cos(t - 0.6)) * 9),
                               near_hand=(11 - 13 * s, 4 + max(0.0, -c) * 10), far_hand=(18 - 13 * math.sin(t - 0.6), 4 + max(0.0, -math.cos(t - 0.6)) * 10),
                               jaw=1.2, ears=1.5))
    out["jump"] = [
        pose(STAND, hip=(-23, 26), chest=(12, 30), head=(34, 30), ears=2),
        pose(STAND, hip=(-23, 23), chest=(12, 27), head=(35, 27), ears=2.5),
        pose(STAND, hip=(-22, 34), chest=(9, 48), head=(28, 57), near_paw=(-32, 5), far_paw=(-39, 8), near_hand=(30, 33), far_hand=(37, 38), jaw=2),
        pose(STAND, hip=(-22, 42), chest=(12, 52), head=(33, 58), near_paw=(-28, 20), far_paw=(-36, 22), near_hand=(32, 36), far_hand=(40, 40), jaw=2),
        pose(STAND, hip=(-22, 46), chest=(13, 50), head=(35, 52), near_paw=(-24, 23), far_paw=(-33, 25), near_hand=(30, 28), far_hand=(38, 31)),
        pose(STAND, hip=(-22, 47), chest=(13, 47), head=(36, 46), near_paw=(-21, 22), far_paw=(-31, 24), near_hand=(26, 22), far_hand=(35, 25)),
    ]
    out["fall"] = [
        pose(STAND, hip=(-23, 45), chest=(11, 40), head=(34, 36), near_paw=(-27, 18), far_paw=(-35, 20), near_hand=(26, 13), far_hand=(35, 16), jaw=1.5, claws=70),
        pose(STAND, hip=(-23, 45), chest=(11, 39), head=(34, 35), near_paw=(-26, 16), far_paw=(-34, 18), near_hand=(25, 11), far_hand=(34, 14), jaw=1.5, claws=70),
        pose(STAND, hip=(-23, 39), chest=(12, 37), head=(34, 35), near_paw=(-25, 8), far_paw=(-33, 10), near_hand=(18, 6), far_hand=(28, 8), claws=75),
    ]
    out["release"] = [  # 1/12 s each: up, the paw drawn high behind, then one great swoop down through the middle to the ground
        pose(STAND, hip=(-20, 29), chest=(8, 46), head=(27, 54), near_paw=(-17, 3), far_paw=(-28, 3), near_hand=(24, 24), far_hand=(31, 28)),  # pushing up
        pose(REARED, hip=(-13, 33), chest=(0, 59), head=(16, 77), near_paw=(-10, 3), far_paw=(-22, 3), jaw=1.5),
        pose(REARED, near_hand=(-27, 70), elbow=-1, claws=-80, jaw=3),  # the paw drawn back
        pose(REARED, hip=(-10, 34), chest=(-4, 65), head=(5, 87), near_hand=(-22, 97), elbow=-1, claws=-135, jaw=4, ears=1.5),
        pose(REARED, hip=(-9, 32), chest=(8, 57), head=(17, 79), near_hand=(48, 50), reach=1.3, claws=90, far_hand=(14, 46), jaw=4, ears=2, swoop=(208, 88, 1.0)),
        pose(REARED, hip=(-13, 28), chest=(9, 44), head=(28, 60), near_hand=(42, 8), reach=1.3, claws=45, far_hand=(12, 36), jaw=3, ears=2.5, swoop=(196, 24, 1.0)),
        pose(STAND, hip=(-19, 29), chest=(11, 39), head=(32, 46), near_paw=(-18, 3), far_paw=(-29, 3), near_hand=(22, 5), far_hand=(30, 16), claws=40, jaw=1.5,
             swoop=(85, 22, 0.45)),  # coming down
        pose(STAND, hip=(-23, 31), chest=(12, 33), head=(34, 32)),  # the front paws take the weight
    ]
    out["hit"] = [
        pose(STAND, hip=(-27, 30), chest=(5, 40), head=(22, 49), near_hand=(15, 12), far_hand=(23, 15), head_tilt=-22, jaw=4, eye=0.0, ears=3),
        pose(STAND, hip=(-25, 31), chest=(8, 38), head=(29, 43), head_tilt=-9, jaw=2, ears=1.5),
    ]
    out["death"] = [
        pose(STAND, hip=(-23, 26), chest=(12, 27), head=(35, 24), near_hand=(26, 4), far_hand=(33, 5), head_tilt=18, jaw=3, eye=0.0, ears=2),
        dict(hip=(-24, 18), chest=(11, 18), head=(36, 13), near_paw=(-35, 3), far_paw=(-44, 3), near_hand=(30, 3), far_hand=(36, 3), head_tilt=16, jaw=2,
             eye=0.0, ears=3, claws=90, far_claws=90),
        dict(hip=(-25, 15), chest=(10, 14), head=(37, 9), near_paw=(-46, 2), far_paw=(-38, 2), near_hand=(34, 2), far_hand=(28, 2), head_tilt=10, jaw=1,
             eye=0.0, ears=3, claws=90, far_claws=90),
    ]
    return out


def swoop(cv, c, radius, from_deg, to_deg, strength):
    """The air torn by the whole swing: a broad crescent, thin where it began and widest just behind the claws, with their three lines through it."""
    for i in range(181):
        t = i / 180
        deg = from_deg + (to_deg - from_deg) * t
        width = 22.0 * strength * min(t ** 1.3 * 1.25, 1.0, (1.0 - t) * 9.0 + 0.2)
        for k in range(int(width * 2) + 1):
            inward = k / 2.0
            x, y = (int(round(v)) for v in along(c, deg, radius - inward))
            if not (0 <= x < cv.px.shape[1] and 0 <= y < cv.px.shape[0]) or cv.px[y, x, 3] != 0:
                continue
            claw_line = min(inward, abs(inward - width * 0.5), abs(inward - width)) < 1.0
            shade = (250, 248, 255) if claw_line else (176, 170, 205)
            cv.px[y, x] = (*shade, int((245 if claw_line else 135) * (0.25 + 0.75 * t) * (0.5 + 0.5 * strength)))


def render(p):
    cv = Canvas()
    draw(cv, p)
    cv.finish_outline()
    if "swoop" in p:
        swoop(cv, (CX + 8, GY - 54), 56.0, *p["swoop"])
    return creature.frame_of(cv, SIZE)


if __name__ == "__main__":
    creature.build("bear", "chars/bear", SIZE, ANIMATIONS, poses(), render)
