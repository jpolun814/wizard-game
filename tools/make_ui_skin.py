"""Draws the game's UI skin: every piece in art/ui/skins/gothic/ and the theme ui/theme_gothic.tres.

    python -I tools/make_ui_skin.py
    (or: uv run --isolated --with pillow --with numpy python tools/make_ui_skin.py)

B1 — Enchanted Aether & Silver: dark midnight-violet damask velvet with subtle starlight motes,
double-beveled brushed silver frames, pointed corner lancets, glowing cyan-violet inner rim aura,
faceted mana-crystal gems with soft halos, and moonlit aged vellum parchment.

Pieces keep the exact names and dimensions the game already loads (ui/theme_gothic.tres names them).
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageOps

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# B1 palette: Enchanted Aether & Silver
INK = (12, 10, 22, 255)
SILVER_DARK = (84, 92, 122, 255)
SILVER_MID = (164, 174, 206, 255)
SILVER_HI = (236, 244, 255, 255)
AURA = (146, 186, 255)
AURA_HI = (200, 236, 255)

PLATE_TOP = (56, 42, 92)
PLATE_BOT = (24, 18, 46)
BTN_TOP = (74, 54, 118)
BTN_BOT = (34, 24, 66)
FIELD_TOP = (22, 16, 40)
FIELD_BOT = (12, 9, 24)
PARCH_TOP = (204, 198, 218)
PARCH_BOT = (166, 158, 186)
PARCH_EDGE = (56, 48, 86)

GEM_RAMP = [(230, 248, 255), (174, 166, 255), (126, 82, 224), (66, 36, 134)]


def _fbm_noise(h: int, w: int, seed: int, octaves: int = 3, base_scale: int = 12) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    amp = 0.55
    total = 0.0
    for o in range(octaves):
        sc = max(1, base_scale // (2 ** o))
        gh = max(2, h // sc)
        gw = max(2, w // sc)
        g = rng.random((gh, gw), dtype=np.float32) * 2.0 - 1.0
        up = np.asarray(
            Image.fromarray(((g + 1.0) * 127.5).astype(np.uint8)).resize(
                (w, h), Image.Resampling.BICUBIC
            ),
            dtype=np.float32,
        ) / 127.5 - 1.0
        acc += up * amp
        total += amp
        amp *= 0.5
    return acc / max(total, 1e-4)


def _plate_surface(
    w: int, h: int, top_rgb, bot_rgb, seed: int = 10, motes: bool = True, bloom: bool = True
) -> np.ndarray:
    ys = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    xs = np.linspace(0.0, 1.0, w, dtype=np.float32)[None, :]
    top = np.array(top_rgb, dtype=np.float32)
    bot = np.array(bot_rgb, dtype=np.float32)
    base = np.broadcast_to(
        top[None, None, :] * (1.0 - ys[..., None]) + bot[None, None, :] * ys[..., None],
        (h, w, 3),
    ).copy()

    # Subtle woven damask diamond pattern + soft noise.
    pat = np.sin((xs * w + ys * h) * 0.28) * np.sin((xs * w - ys * h) * 0.28)
    noise = _fbm_noise(h, w, seed, octaves=3, base_scale=18)
    base += pat[..., None] * 3.8 + noise[..., None] * 5.2

    if bloom:
        glow = np.exp(-(((xs - 0.5) * 1.8) ** 2 + ((ys - 0.16) * 2.1) ** 2))
        base += glow[..., None] * np.array([22.0, 16.0, 48.0], dtype=np.float32)

    if motes and w >= 80 and h >= 40:
        rng = np.random.default_rng(seed + 41)
        m = rng.random((h, w))
        mote_col = np.array([150.0, 215.0, 255.0], dtype=np.float32)
        base[m > 0.9965] = np.clip(base[m > 0.9965] + mote_col * 0.72, 0, 255)
        faint = (m > 0.992) & (m <= 0.9965)
        base[faint] = np.clip(base[faint] + mote_col * 0.25, 0, 255)

    # Soft inner edge vignette for depth.
    dx = np.minimum(xs, 1.0 - xs)
    dy = np.minimum(ys, 1.0 - ys)
    ed = np.clip(np.minimum(dx * 7.5, dy * 6.5), 0.0, 1.0)
    base *= (0.74 + 0.26 * ed)[..., None]
    return np.clip(base, 0.0, 255.0)


def _parchment_surface(w: int, h: int, seed: int = 60) -> Image.Image:
    ys = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None]
    xs = np.linspace(0.0, 1.0, w, dtype=np.float32)[None, :]
    top = np.array(PARCH_TOP, dtype=np.float32)
    bot = np.array(PARCH_BOT, dtype=np.float32)
    edge = np.array(PARCH_EDGE, dtype=np.float32)
    base = np.broadcast_to(
        top[None, None, :] * (1.0 - ys[..., None]) + bot[None, None, :] * ys[..., None],
        (h, w, 3),
    ).copy()
    stain = _fbm_noise(h, w, seed, octaves=4, base_scale=28) * 12.0
    fiber = _fbm_noise(h, w, seed + 7, octaves=2, base_scale=4) * 3.0
    specks = np.random.default_rng(seed + 13).normal(0, 2.0, (h, w, 1)).astype(np.float32)
    base += stain[..., None] + fiber[..., None] + specks
    dx = np.minimum(xs, 1.0 - xs)
    dy = np.minimum(ys, 1.0 - ys)
    ed = np.clip(
        np.minimum(dx * (w / 42.0), dy * (h / 34.0)) + _fbm_noise(h, w, seed + 19, 2, 16) * 0.2,
        0.0, 1.0,
    )
    mix = (1.0 - ed) ** 2.0
    base = base * (1.0 - mix[..., None] * 0.48) + edge[None, None, :] * (mix[..., None] * 0.48)
    im = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), mode="RGB").convert("RGBA")

    # Subtle celestial compass watermark in center of parchment.
    wm = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    wd = ImageDraw.Draw(wm)
    cx, cy = w // 2, h // 2
    r = min(w, h) // 3
    wmc = AURA + (40,)
    wd.ellipse([cx - r, cy - r, cx + r, cy + r], outline=wmc, width=1)
    wd.ellipse([cx - int(r * 0.72), cy - int(r * 0.72), cx + int(r * 0.72), cy + int(r * 0.72)],
               outline=wmc, width=1)
    for k in range(8):
        ang = k * math.pi / 4
        r0 = r * 0.18 if k % 2 == 0 else r * 0.72
        wd.line(
            [(cx + math.cos(ang) * r0, cy + math.sin(ang) * r0),
             (cx + math.cos(ang) * (r + 10), cy + math.sin(ang) * (r + 10))],
            fill=wmc, width=1,
        )
    im.alpha_composite(wm)
    return im


def _draw_glow_gem(im: Image.Image, cx: int, cy: int, r: int, halo_a: int = 120) -> None:
    if halo_a > 0:
        hr = r * 3 + 3
        halo = Image.new("RGBA", (hr * 2, hr * 2), (0, 0, 0, 0))
        ImageDraw.Draw(halo).ellipse(
            [hr - r * 2, hr - r * 2, hr + r * 2, hr + r * 2], fill=AURA + (halo_a,)
        )
        halo = halo.filter(ImageFilter.GaussianBlur(max(1.5, r * 0.85)))
        im.alpha_composite(halo, (cx - hr, cy - hr))
    d = ImageDraw.Draw(im)
    d.polygon([(cx, cy - r - 1), (cx + r + 1, cy), (cx, cy + r + 1), (cx - r - 1, cy)], fill=INK)
    d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy + r), (cx - r, cy)], fill=GEM_RAMP[2] + (255,))
    d.polygon([(cx, cy - r), (cx + r, cy), (cx, cy)], fill=GEM_RAMP[1] + (255,))
    d.polygon([(cx, cy - r), (cx, cy), (cx - r, cy)], fill=GEM_RAMP[0] + (255,))
    d.polygon([(cx, cy), (cx + r, cy), (cx, cy + r)], fill=GEM_RAMP[3] + (255,))
    tr = max(1, int(r * 0.45))
    d.polygon([(cx, cy - tr), (cx + tr, cy), (cx, cy + tr), (cx - tr, cy)], fill=(252, 246, 255, 255))
    if r >= 4:
        d.point((cx - tr, cy - tr), fill=(255, 255, 255, 255))


def _panel_frame(
    w: int,
    h: int,
    surface,
    radius: int = 10,
    corners: bool = True,
    inner_rule: bool = True,
    aura_alpha: int = 95,
    gem_r: int = 4,
    hover_edge: bool = False,
) -> Image.Image:
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, fill=255)
    body = (
        Image.fromarray(surface.astype(np.uint8), mode="RGB").convert("RGBA")
        if isinstance(surface, np.ndarray)
        else surface
    )
    im.paste(body, (0, 0), mask)

    if aura_alpha > 0:
        aura = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ImageDraw.Draw(aura).rounded_rectangle(
            [2, 2, w - 3, h - 3],
            radius=max(2, radius - 2),
            outline=AURA + (min(220, aura_alpha),),
            width=4 if w >= 120 else 2,
        )
        aura = aura.filter(ImageFilter.GaussianBlur(3.0 if w >= 120 else 1.5))
        im.paste(Image.alpha_composite(im, aura), (0, 0), mask)

    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=radius, outline=INK, width=2)
    if w >= 28 and h >= 24:
        d.rounded_rectangle([2, 2, w - 3, h - 3], radius=max(2, radius - 2), outline=SILVER_DARK, width=2)
        d.line([(radius, 2), (w - radius, 2)], fill=SILVER_HI, width=1)
        d.line([(2, radius), (2, h - radius)], fill=SILVER_HI, width=1)
        d.line([(radius, h - 3), (w - radius, h - 3)], fill=SILVER_DARK, width=1)
        d.rounded_rectangle([4, 4, w - 5, h - 5], radius=max(2, radius - 4), outline=SILVER_MID, width=1)
    else:
        d.rounded_rectangle([1, 1, w - 2, h - 2], radius=max(1, radius - 1), outline=SILVER_MID, width=1)

    if inner_rule and w >= 120 and h >= 80:
        d.rounded_rectangle([9, 9, w - 10, h - 10], radius=max(2, radius - 6), outline=SILVER_DARK, width=1)

    if corners and w >= 90 and h >= 48:
        reach = min(18, h // 3)
        for cx, cy, sx, sy in [(0, 0, 1, 1), (w - 1, 0, -1, 1), (0, h - 1, 1, -1), (w - 1, h - 1, -1, -1)]:
            d.polygon([
                (cx + sx * 2, cy + sy * reach),
                (cx + sx * 2, cy + sy * 2),
                (cx + sx * reach, cy + sy * 2),
                (cx + sx * int(reach * 0.65), cy + sy * int(reach * 0.35)),
                (cx + sx * int(reach * 0.35), cy + sy * int(reach * 0.65)),
            ], fill=SILVER_MID, outline=INK)
            d.line(
                [(cx + sx * 3, cy + sy * (reach - 2)),
                 (cx + sx * 3, cy + sy * 3),
                 (cx + sx * (reach - 2), cy + sy * 3)],
                fill=SILVER_HI, width=1,
            )
            _draw_glow_gem(im, cx + sx * 8, cy + sy * 8, gem_r, halo_a=105)

    if hover_edge:
        pulse = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ImageDraw.Draw(pulse).rounded_rectangle(
            [1, 1, w - 2, h - 2], radius=radius, outline=AURA_HI + (210,), width=2
        )
        pulse = pulse.filter(ImageFilter.GaussianBlur(1.2))
        im.alpha_composite(pulse)
    return im


def button_piece(state: int) -> Image.Image:
    """112 x 32: sleek beveled enchanted button. state 0 normal, 1 hover, 2 pressed."""
    w, h = 112, 32
    lift = {0: 1.0, 1: 1.32, 2: 0.74}[state]
    top = tuple(min(255, int(c * lift)) for c in BTN_TOP)
    bot = tuple(min(255, int(c * lift)) for c in BTN_BOT)
    surf = _plate_surface(w, h, top, bot, seed=31, motes=True, bloom=True)
    im = _panel_frame(
        w, h, surf, radius=7, corners=False, inner_rule=False,
        aura_alpha=185 if state == 1 else (45 if state == 2 else 95),
        hover_edge=(state == 1),
    )
    # Compact side mana crystals keep plenty of breathing room around button labels.
    _draw_glow_gem(im, 10, h // 2, 3, halo_a=150 if state == 1 else 85)
    _draw_glow_gem(im, w - 11, h // 2, 3, halo_a=150 if state == 1 else 85)
    return im


def panel_piece(width: int, height: int, is_parch: bool = False, radius: int = 12,
                inner_rule: bool = True, aura_alpha: int = 100) -> Image.Image:
    if is_parch:
        surf = _parchment_surface(width, height, seed=60)
        return _panel_frame(
            width, height, surf, radius=radius, corners=True, inner_rule=False,
            aura_alpha=58, gem_r=4,
        )
    surf = _plate_surface(width, height, PLATE_TOP, PLATE_BOT, seed=10 + width % 17, motes=True, bloom=True)
    im = _panel_frame(
        width, height, surf, radius=radius, corners=True, inner_rule=inner_rule,
        aura_alpha=aura_alpha, gem_r=4,
    )
    return im


def chant_piece() -> Image.Image:
    """620 x 64: active spell-conduit chant bar with side crystals & glowing energy rails."""
    w, h = 620, 64
    surf = _plate_surface(w, h, PLATE_TOP, PLATE_BOT, seed=120, motes=True, bloom=True)
    im = _panel_frame(w, h, surf, radius=10, corners=True, inner_rule=False, aura_alpha=150, gem_r=4)
    d = ImageDraw.Draw(im)
    d.line([(26, h // 2), (76, h // 2)], fill=AURA + (135,), width=1)
    d.line([(w - 76, h // 2), (w - 26, h // 2)], fill=AURA + (135,), width=1)
    _draw_glow_gem(im, 16, h // 2, 4, halo_a=155)
    _draw_glow_gem(im, w - 17, h // 2, 4, halo_a=155)
    return im


def small_frame(w: int, h: int, top, bot, r: int = 8, aura_a: int = 60) -> Image.Image:
    surf = _plate_surface(w, h, top, bot, seed=55, motes=False, bloom=False)
    return _panel_frame(w, h, surf, radius=r, corners=False, inner_rule=False, aura_alpha=aura_a)


def grabber_piece() -> Image.Image:
    """26 x 26: glowing faceted mana-crystal slider handle."""
    im = Image.new("RGBA", (26, 26), (0, 0, 0, 0))
    _draw_glow_gem(im, 13, 13, 7, halo_a=150)
    return im


def check_piece(on: bool) -> Image.Image:
    """28 x 28: silver-beveled dark rune socket, glowing crystal when ticked."""
    surf = _plate_surface(28, 28, FIELD_TOP, FIELD_BOT, seed=77, motes=False, bloom=False)
    im = _panel_frame(28, 28, surf, radius=7, corners=False, inner_rule=False, aura_alpha=110 if on else 40)
    if on:
        _draw_glow_gem(im, 14, 14, 6, halo_a=145)
    return im


def track_piece() -> Image.Image:
    """16 x 12: dark beveled slider groove."""
    im = Image.new("RGBA", (16, 12), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, 15, 11], radius=5, fill=FIELD_BOT + (255,), outline=SILVER_DARK, width=1)
    return im


def fill_piece() -> Image.Image:
    """8 x 8: glowing violet-aether slider fill."""
    im = Image.new("RGBA", (8, 8), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, 7, 7], radius=3, fill=GEM_RAMP[2] + (255,))
    d.line([(2, 1), (5, 1)], fill=AURA_HI + (220,), width=1)
    return im


def arrow_art(way: int = 1) -> Image.Image:
    """36 x 52: brushed silver beveled arrow with glowing mana crystal in the belly."""
    w, h = 36, 52
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()

    def inside(x, y, shrink=0.0):
        if y < shrink or y > h - 1 - shrink:
            return False
        half = (h - 1) / 2.0
        reach = (w - 1 - 2 * shrink) * (1 - abs(y - half) / half)
        return shrink <= x <= shrink + reach

    for y in range(h):
        for x in range(w):
            if not inside(x, y):
                continue
            edge = any(not inside(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge:
                px[x, y] = INK
            elif not inside(x, y, 1.5):
                px[x, y] = SILVER_HI if y < h / 2 else SILVER_DARK
            else:
                t = y / (h - 1)
                px[x, y] = tuple(int(SILVER_MID[i] * (1 - t) + SILVER_DARK[i] * t) for i in range(3)) + (255,)
    _draw_glow_gem(im, int(w * 0.42), h // 2, 5, halo_a=140)
    if way < 0:
        im = ImageOps.mirror(im)
    return im


# --- writing the theme: the game's theme.tres with these pieces' styles in it ----------------------------

def textured(id_, res_path, margins, content=None, center=True, tile=False):
    left, top, right, bottom = margins
    lines = ['[sub_resource type="StyleBoxTexture" id="%s"]' % id_, 'texture = ExtResource("%s")' % res_path,
             "texture_margin_left = %d.0" % left, "texture_margin_top = %d.0" % top,
             "texture_margin_right = %d.0" % right, "texture_margin_bottom = %d.0" % bottom]
    if content is not None:
        for side, value in zip(("left", "top", "right", "bottom"), content):
            lines.append("content_margin_%s = %d.0" % (side, value))
    if not center:
        lines.append("draw_center = false")
    if tile:
        lines.append("axis_stretch_horizontal = 2")
        lines.append("axis_stretch_vertical = 2")
    return "\n".join(lines) + "\n"


def build(name, pieces, wiring):
    folder = os.path.join(ROOT, "art", "ui", "skins", name)
    os.makedirs(folder, exist_ok=True)
    margins = {}
    for piece, (image, edge) in pieces.items():
        image.save(os.path.join(folder, piece + ".png"))
        margins[piece] = edge
    base = open(os.path.join(ROOT, "ui", "theme.tres"), encoding="utf-8").read()
    ext, subs, assigns = [], [], []
    for piece in pieces:
        ext.append('[ext_resource type="Texture2D" path="res://art/ui/skins/%s/%s.png" id="skin_%s"]'
                   % (name, piece, piece))
    for style_id, spec in wiring["styles"].items():
        subs.append(textured(style_id, "skin_" + spec[0], margins[spec[0]], spec[1],
                             tile=len(spec) > 2 and spec[2]))
    for line in wiring["assign"]:
        assigns.append(line)
    header_end = base.index("\n", base.index("[gd_resource")) + 1
    resource_at = base.index("[resource]")
    out = (base[:header_end] + "\n".join(ext) + "\n" + base[header_end:resource_at]
           + "\n".join(subs) + "\n" + base[resource_at:].rstrip("\n") + "\n" + "\n".join(assigns) + "\n")
    keys = {line.split(" = ")[0] for line in assigns}
    kept = []
    seen_assignments = set()
    for line in reversed(out.split("\n")):
        key = line.split(" = ")[0]
        if key in keys and " = " in line:
            if key in seen_assignments:
                continue
            seen_assignments.add(key)
        kept.append(line)
    out = "\n".join(reversed(kept))
    open(os.path.join(ROOT, "ui", "theme_%s.tres" % name), "w", encoding="utf-8", newline="\n").write(out)
    print("wrote ui/theme_%s.tres and %d pieces in art/ui/skins/%s" % (name, len(pieces), name))


def skin_wiring(button, hint, plate, parchment, chant, field, bar_inset):
    assign = [
        'Choice/styles/normal = SubResource("sk_button")',
        'Choice/styles/hover = SubResource("sk_button_hover")',
        'Choice/styles/pressed = SubResource("sk_button_pressed")',
        'Choice/styles/focus = SubResource("sk_button_hover")',
        'Choice/styles/disabled = SubResource("sk_button")',
        'Back/styles/normal = SubResource("sk_button")',
        'Back/styles/hover = SubResource("sk_button_hover")',
        'Back/styles/pressed = SubResource("sk_button_pressed")',
        'Back/styles/focus = SubResource("sk_button_hover")',
        'Back/styles/disabled = SubResource("sk_button")',
        'Field/styles/normal = SubResource("sk_field")',
        'Field/styles/focus = SubResource("sk_button_hover")',
        'Plate/styles/panel = SubResource("sk_plate")',
        'Parchment/styles/panel = SubResource("sk_parchment")',
        'Chant/styles/panel = SubResource("sk_chant")',
        'Hint/styles/panel = SubResource("sk_hint")',
        'HudBar/styles/frame = SubResource("sk_bar")',
        'HudBar/constants/inset_x = %d' % bar_inset[0],
        'HudBar/constants/inset_y = %d' % bar_inset[1],
        'HSlider/styles/slider = SubResource("sk_track")',
        'HSlider/styles/grabber_area = SubResource("sk_fill")',
        'HSlider/styles/grabber_area_highlight = SubResource("sk_fill")',
        'HSlider/icons/grabber = ExtResource("skin_grabber")',
        'HSlider/icons/grabber_highlight = ExtResource("skin_grabber")',
        'HSlider/icons/grabber_disabled = ExtResource("skin_grabber")',
        'CheckButton/icons/checked = ExtResource("skin_check_on")',
        'CheckButton/icons/unchecked = ExtResource("skin_check_off")',
        'CheckButton/icons/checked_disabled = ExtResource("skin_check_off")',
        'CheckButton/icons/unchecked_disabled = ExtResource("skin_check_off")',
        'CheckButton/icons/checked_mirrored = ExtResource("skin_check_on")',
        'CheckButton/icons/unchecked_mirrored = ExtResource("skin_check_off")',
        'CheckButton/icons/checked_disabled_mirrored = ExtResource("skin_check_off")',
        'CheckButton/icons/unchecked_disabled_mirrored = ExtResource("skin_check_off")',
        'OptionButton/constants/h_separation = 8',
    ]
    return {
        "styles": {
            "sk_button": ("button", button),
            "sk_button_hover": ("button_hover", button),
            "sk_button_pressed": ("button_pressed", button),
            "sk_field": ("field", field),
            "sk_plate": ("panel_plate", plate),
            "sk_parchment": ("parchment", parchment),
            "sk_chant": ("panel_chant", chant),
            "sk_hint": ("panel_hint", hint),
            "sk_bar": ("bar_body", None),
            "sk_track": ("slider_track", None),
            "sk_fill": ("slider_fill", None),
        },
        "assign": assign,
    }


def main():
    pieces = {
        "button": (button_piece(0), (20, 6, 20, 6)),
        "button_hover": (button_piece(1), (20, 6, 20, 6)),
        "button_pressed": (button_piece(2), (20, 6, 20, 6)),
        "field": (small_frame(32, 32, FIELD_TOP, FIELD_BOT, r=8, aura_a=55), (10, 10, 10, 10)),
        "dropdown": (small_frame(32, 32, BTN_BOT, FIELD_BOT, r=8, aura_a=65), (10, 10, 10, 10)),
        "dropdown_hover": (small_frame(32, 32, BTN_TOP, BTN_BOT, r=8, aura_a=150), (10, 10, 10, 10)),
        "bar_body": (small_frame(32, 32, FIELD_TOP, FIELD_BOT, r=12, aura_a=60), (14, 14, 14, 14)),
        "panel_hint": (panel_piece(200, 116, radius=10, inner_rule=False, aura_alpha=95), (22, 22, 22, 22)),
        "panel_plate": (panel_piece(510, 640, radius=12, inner_rule=True, aura_alpha=105), (24, 24, 24, 24)),
        "parchment": (panel_piece(510, 330, is_parch=True, radius=10), (24, 24, 24, 24)),
        "panel_chant": (chant_piece(), (28, 16, 28, 16)),
        "grabber": (grabber_piece(), (0, 0, 0, 0)),
        "check_off": (check_piece(False), (0, 0, 0, 0)),
        "check_on": (check_piece(True), (0, 0, 0, 0)),
        "slider_track": (track_piece(), (5, 5, 5, 5)),
        "slider_fill": (fill_piece(), (3, 3, 3, 3)),
    }
    button = (30, 14, 30, 14)
    wiring = skin_wiring(
        button, (30, 28, 30, 28), (30, 30, 30, 30), (30, 28, 30, 28),
        (22, 10, 22, 10), (16, 6, 16, 6), (14, 6),
    )
    wiring["styles"]["sk_drop"] = ("dropdown", (16, 11, 16, 11))
    wiring["styles"]["sk_drop_hover"] = ("dropdown_hover", (16, 11, 16, 11))
    wiring["assign"] += [
        'OptionButton/styles/normal = SubResource("sk_drop")',
        'OptionButton/styles/hover = SubResource("sk_drop_hover")',
        'OptionButton/styles/pressed = SubResource("sk_drop_hover")',
        'OptionButton/styles/focus = SubResource("sk_drop_hover")',
    ]
    build("gothic", pieces, wiring)
    folder = os.path.join(ROOT, "art", "ui", "skins", "gothic")
    arrow_art(1).save(os.path.join(folder, "page_arrow_right.png"))
    arrow_art(-1).save(os.path.join(folder, "page_arrow_left.png"))


if __name__ == "__main__":
    main()
