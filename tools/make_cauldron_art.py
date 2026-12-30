"""Draws the dark-gothic iron Cauldron and its animated bubbling brew overlay at 1x pixel scale.
Never edit the output PNGs by hand: change this file and run it, then run Godot --import.

    python tools/make_cauldron_art.py
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw

ART = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "props")


def blank(w, h):
    return Image.new("RGBA", (w, h))


def outlined(im, color):
    """A dark line on every clear pixel that touches the picture."""
    px = np.array(im)
    solid = px[..., 3] > 0
    near = np.zeros_like(solid)
    near[1:, :] |= solid[:-1, :]
    near[:-1, :] |= solid[1:, :]
    near[:, 1:] |= solid[:, :-1]
    near[:, :-1] |= solid[:, 1:]
    px[near & ~solid] = (*color, 255)
    return Image.fromarray(px)


def make_cauldron():
    """48 x 44: heavy riveted gothic cast-iron cauldron with side handles, rolled rim, and clawed feet.
    Feet rest on row 42-43 so placing the sprite with offset (0, -22) stands cleanly on the floor."""
    w, h = 48, 44
    im = blank(w, h)
    d = ImageDraw.Draw(im)

    iron_dark = (22, 20, 30, 255)
    iron_mid = (42, 40, 56, 255)
    iron_hi = (72, 70, 94, 255)
    iron_spec = (114, 114, 142, 255)
    rim_dark = (30, 28, 42, 255)
    rim_hi = (94, 92, 118, 255)
    mouth = (10, 8, 16, 255)
    rust = (68, 42, 38, 255)

    # Clawed iron feet standing on the ground
    for foot_pts in (
        [(13, 35), (17, 35), (15, 42), (10, 42), (9, 40), (12, 39)],
        [(31, 35), (35, 35), (36, 39), (39, 40), (38, 42), (33, 42)],
        [(22, 37), (26, 37), (26, 41), (22, 41)],
    ):
        d.polygon(foot_pts, fill=iron_dark)
    d.line([(12, 36), (11, 41)], fill=iron_mid)
    d.line([(33, 36), (34, 41)], fill=iron_mid)
    d.point((23, 38), fill=iron_mid)

    # Side loop handles
    for side in (-1, 1):
        cx = 24 + side * 19
        d.arc([cx - 4, 16, cx + 4, 26], start=90 if side < 0 else -90,
              end=270 if side < 0 else 90, fill=iron_mid, width=2)
        d.point((cx + side * 2, 17), fill=iron_hi)
        # Iron ring mount
        d.rectangle([24 + side * 15 - 1, 16, 24 + side * 15 + 1, 20], fill=iron_hi)

    # Main spherical belly with pixel shading
    cx, cy, rx, ry = 24.0, 26.0, 17.0, 13.0
    for y in range(13, 40):
        for x in range(6, 43):
            nx = (x - cx) / rx
            ny = (y - cy) / ry
            r2 = nx * nx + ny * ny
            if r2 <= 1.0:
                # Top-left directional lighting on curved iron
                shade = -0.45 * nx - 0.55 * ny + 0.15
                if r2 > 0.84:
                    c = iron_dark
                elif shade > 0.42:
                    c = iron_spec
                elif shade > 0.18:
                    c = iron_hi
                elif shade > -0.15:
                    c = iron_mid
                else:
                    c = iron_dark
                # Subtle speckling of warm rust near the bottom curve
                if ny > 0.58 and ((x * 7 + y * 13) % 17 == 0) and c == iron_dark:
                    c = rust
                im.putpixel((x, y), c)

    # Gothic raised iron collar / rivet band around upper belly
    d.line([(9, 20), (39, 20)], fill=iron_dark)
    d.line([(9, 19), (39, 19)], fill=iron_mid)
    for rx_pos in (11, 16, 21, 27, 32, 37):
        d.point((rx_pos, 19), fill=iron_spec)
        d.point((rx_pos, 20), fill=iron_dark)

    # Specular curved highlight on the left cheek
    d.line([(12, 23), (11, 26), (12, 30)], fill=iron_spec)
    d.line([(14, 22), (13, 25)], fill=iron_hi)

    # Rolled gothic lip / rim
    d.ellipse([6, 8, 42, 17], fill=rim_dark)
    d.ellipse([7, 7, 41, 15], fill=rim_hi)
    d.ellipse([9, 8, 39, 14], fill=iron_dark)
    # Dark interior hollow where the brew sits
    d.ellipse([10, 9, 38, 14], fill=mouth)
    # Highlight along the front rim edge
    d.arc([7, 7, 41, 15], start=195, end=345, fill=iron_spec)

    # Subtle gothic pointed emblem / rune mark embossed on belly center
    d.line([(24, 24), (24, 33)], fill=iron_hi)
    d.line([(20, 28), (24, 24), (28, 28)], fill=iron_mid)
    d.line([(21, 31), (24, 33), (27, 31)], fill=iron_dark)

    im = outlined(im, (10, 8, 14))
    os.makedirs(ART, exist_ok=True)
    im.save(os.path.join(ART, "cauldron.png"))


def make_cauldron_brew():
    """4 frames of 28 x 6 side by side: bright grayscale bubbling liquid surface that sits inside
    the cauldron mouth and is modulated in-game to the school's color (or cold ash)."""
    fw, fh, frames = 28, 6, 4
    strip = blank(fw * frames, fh)
    bubbles = [
        [(6, 3, 2), (15, 2, 1), (21, 4, 1)],
        [(7, 2, 2), (13, 3, 2), (22, 3, 1)],
        [(10, 3, 1), (14, 2, 2), (19, 3, 2)],
        [(5, 3, 1), (17, 3, 2), (23, 2, 1)],
    ]
    for f in range(frames):
        im = blank(fw, fh)
        d = ImageDraw.Draw(im)
        # Base glowing pool ellipse
        d.ellipse([0, 1, fw - 1, fh - 1], fill=(175, 175, 175, 235))
        d.ellipse([3, 1, fw - 4, fh - 2], fill=(220, 220, 220, 245))
        # Animated highlight ripples and bubbles
        for bx, by, br in bubbles[f]:
            d.ellipse([bx - br, by - br, bx + br, by + br], fill=(255, 255, 255, 255))
            d.point((bx, max(0, by - br)), fill=(255, 255, 255, 255))
        # Gentle top crest
        wave_x = 8 + f * 4
        d.line([(wave_x, 0), (wave_x + 2, 0)], fill=(240, 240, 240, 210))
        strip.paste(im, (f * fw, 0))
    os.makedirs(ART, exist_ok=True)
    strip.save(os.path.join(ART, "cauldron_brew.png"))


if __name__ == "__main__":
    make_cauldron()
    make_cauldron_brew()
    print("Wrote cauldron.png and cauldron_brew.png to", ART)
