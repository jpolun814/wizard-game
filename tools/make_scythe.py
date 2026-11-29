"""Draws art/fx/scythe.png, the blade of the Scythe spell: a shaft with a curved blade hooking down at its end, at the size the game swings it
(the shaft is along y = 60, held at its left end). Run from the project folder."""
from PIL import Image, ImageDraw

W, H = 176, 128


def bez(p0, p1, p2, p3, n=80):
    out = []
    for i in range(n + 1):
        t = i / n
        a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
        out.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return out


im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d = ImageDraw.Draw(im)
# the shaft, from the hand at the left to the blade, with its grain
d.rectangle([0, 58, 132, 63], fill=(200, 200, 210, 255))
d.line([0, 58, 132, 58], fill=(240, 240, 250, 255))
d.line([0, 63, 132, 63], fill=(140, 140, 156, 255))
for x in range(24, 124, 13):
    d.line([x, 60, x + 7, 60], fill=(170, 170, 184, 255))
for x in range(10, 22, 3):  # a wrapped grip
    d.line([x, 56, x + 2, 65], fill=(150, 150, 165, 255), width=2)
d.rectangle([0, 56, 3, 65], fill=(170, 170, 185, 255))
# the blade: out from the end of the shaft, down and round, curling back to a point
outer = bez((128, 54), (184, 44), (188, 104), (116, 125))
inner = bez((116, 125), (156, 104), (156, 72), (132, 68))
d.polygon(outer + inner, fill=(214, 214, 228, 255))
d.line(outer, fill=(170, 170, 188, 255), width=2)  # the back of the blade
d.line(inner, fill=(255, 255, 255, 255), width=3)  # the ground edge, brightest
d.line(bez((134, 61), (170, 62), (172, 96), (130, 117)), fill=(240, 240, 250, 255), width=1)  # a fuller along it
# a socket where the blade meets the shaft, with its rivets
d.rectangle([124, 52, 135, 69], fill=(170, 170, 185, 255), outline=(120, 120, 136, 255))
for y in (56, 64):
    d.rectangle([128, y, 130, y + 2], fill=(255, 255, 255, 255))
im.save("art/fx/scythe.png")
