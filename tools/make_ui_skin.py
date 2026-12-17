"""Draws the game's UI skin: every piece in art/ui/skins/gothic/ and the theme ui/theme_gothic.tres.

    python -I tools/make_ui_skin.py

Our own drawing, from code (no pack pictures): a dark violet plate with a lit top and a shaded bottom,
a silver rim, and silver scrolls with violet gems at the ends. The buttons have convex ends that bulge
outward, and the plate fills the whole convex shape, so the purple follows the curve. The look is the
one the owner approved (2026-12-17); see docs/handoff/... once the family is merged.

Pieces keep the names and sizes the game already loads (ui/theme_gothic.tres names them), so the
styles and the spellbook do not need changes. Nine-patch margins are written into the theme here.
"""
import math
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# The palette: one set for every piece, so the skin reads as one piece of work.
INK = (22, 20, 30, 255)          # the outline and the darkest shadow
SILVER_DARK = (78, 78, 96, 255)  # the shadowed side of a silver edge
SILVER = (150, 152, 172, 255)    # the silver edge
SILVER_LIGHT = (212, 214, 230, 255)  # the lit silver of scrolls and the top edge
SILVER_SHINE = (246, 248, 255, 255)  # the beads
PLATE_TOP = (74, 60, 108)        # the plate, lit at the top
PLATE_BOTTOM = (42, 33, 64)      # the plate, shaded at the bottom
GEM = (138, 92, 214, 255)        # the violet gem
GEM_LIGHT = (201, 168, 255, 255)
PARCHMENT_TOP = (150, 138, 128)  # a dim parchment for the reading panels
PARCHMENT_BOTTOM = (112, 102, 100)


def mix(a, b, t):
    return tuple(int(round(a[i] * (1 - t) + b[i] * t)) for i in range(3))


def plate_at(y, height, lift=0.0, top=PLATE_TOP, bottom=PLATE_BOTTOM):
    """The plate's colour at a row: lit at the top, shaded at the bottom, with a little lift (0..1) for hover."""
    t = y / max(1, height - 1)
    c = mix(top, bottom, t)
    return tuple(min(255, int(v * (1 + 0.15 * lift))) for v in c) + (255,)


def spiral(draw, cx, cy, r0, turns, colour, start, sign):
    """A scroll: a spiral that shrinks from radius r0 to nothing, drawn one pixel wide."""
    steps = int(turns * 48)
    pts = []
    for i in range(steps):
        a = start + sign * i * (turns * 2 * math.pi) / steps
        r = r0 * (1 - i / steps) + 0.6
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    draw.line(pts, fill=colour, width=1)


def convex_inside(x, y, w, h, bow):
    """The button silhouette: a straight middle, and at each end a half-ellipse `bow` px wide bulging out."""
    if bow <= 0:
        return 0 <= x < w and 0 <= y < h
    cy, ry = h / 2, h / 2 - 0.5
    if bow <= x < w - bow and 0 <= y < h:
        return True
    if x < bow:
        return ((x + 0.5 - bow) / bow) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0
    if x >= w - bow:
        return ((w - x - 0.5 - bow) / bow) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0
    return False


def rim_convex(image, w, h, bow):
    """Silver along the outline of the convex shape (any pixel with an outside neighbour)."""
    out = image.load()
    for y in range(h):
        for x in range(w):
            if not convex_inside(x, y, w, h, bow):
                continue
            if any(not convex_inside(x + dx, y + dy, w, h, bow) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                out[x, y] = SILVER_LIGHT if y == 0 else (SILVER_DARK if y == h - 1 else SILVER)


def button_piece(state):
    """112 x 32: the convex-ended button. state 0 normal, 1 hover (lit), 2 pressed (sunk)."""
    w, h, bow = 112, 32, 22
    lift = {0: 0.0, 1: 0.6, 2: -0.25}[state]
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = image.load()
    for y in range(h):
        for x in range(w):
            if convex_inside(x, y, w, h, bow):
                # the plate's own surface runs to the ends, so the purple follows the curve
                lum = plate_at(y - (0 if state != 2 else 1), h, max(lift, 0.0), PLATE_TOP, PLATE_BOTTOM)
                px[x, y] = lum if state != 2 else tuple(int(v * 0.8) for v in lum[:3]) + (255,)
    rim_convex(image, w, h, bow)
    d = ImageDraw.Draw(image)
    for x in range(bow + 4, w - bow - 4, 6):  # beads along the top and bottom rails
        d.point((x, 2), fill=SILVER_SHINE)
        d.point((x, h - 3), fill=SILVER_SHINE)
    for side in (0, 1):
        def mirror(x):
            return x if side == 0 else w - 1 - x
        spiral(d, mirror(9), 8, 3.8, 1.6, SILVER_LIGHT, math.pi * 0.5, 1 if side == 0 else -1)
        spiral(d, mirror(9), 24, 3.8, 1.6, SILVER_LIGHT, -math.pi * 0.5, -1 if side == 0 else 1)
        g = mirror(3)
        d.ellipse((g - 3, 13, g + 3, 19), fill=GEM, outline=INK)
        image.putpixel((g - 1 if side == 0 else g + 1, 14), GEM_LIGHT)
    return image


def panel_piece(width, height, top, bottom, rim=SILVER, corner=16, scrolls=True):
    """A rectangle with rounded corners, a silver rim and two scrolls at the top corners."""
    image = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    px = image.load()
    for y in range(height):
        for x in range(width):
            cx = min(x, width - 1 - x)
            cy = min(y, height - 1 - y)
            if cx < corner and cy < corner and math.hypot(corner - cx - 0.5, corner - cy - 0.5) > corner:
                continue
            px[x, y] = plate_at(y, height, 0.0, top, bottom)
    d = ImageDraw.Draw(image)
    d.rectangle((0, 0, width - 1, height - 1), outline=INK)
    d.rectangle((1, 1, width - 2, height - 2), outline=rim)   # the silver rim
    d.rectangle((2, 2, width - 3, height - 3), outline=SILVER_DARK)  # a second, dark rule inside it
    if scrolls and width >= 64:
        # a scroll at each corner, curling in toward the middle, with a violet gem where the rules meet
        for x0, sign_x in ((corner, 1), (width - corner - 1, -1)):
            for y0, sign_y in ((corner, 1), (height - corner - 1, -1)):
                spiral(d, x0, y0, 4.2, 1.6, SILVER_LIGHT, math.pi * 0.5 if sign_y > 0 else -math.pi * 0.5, sign_x * sign_y)
                d.point((x0 + sign_x * 3, y0 + sign_y * 3), fill=GEM)
        for x in range(corner + 8, width - corner - 8, 8):  # beads along the top and bottom rules
            d.point((x, 1), fill=SILVER_SHINE)
            d.point((x, height - 2), fill=SILVER_SHINE)
    return image


def small_frame(width, height, fill, top_light=SILVER_LIGHT):
    """A small silver-rimmed box (field, dropdown, bar body)."""
    image = Image.new("RGBA", (width, height), fill + (255,))
    d = ImageDraw.Draw(image)
    d.rectangle((0, 0, width - 1, height - 1), outline=INK)
    d.rectangle((1, 1, width - 2, height - 2), outline=SILVER)
    d.line((2, 1, width - 3, 1), fill=top_light)
    return image


def grabber_piece():
    """8 x 22: a slider's handle, a silver bar with a violet centre."""
    image = Image.new("RGBA", (8, 22), (0, 0, 0, 0))
    d = ImageDraw.Draw(image)
    d.rectangle((0, 0, 7, 21), fill=SILVER_DARK)
    d.rectangle((1, 1, 6, 20), fill=SILVER)
    d.line((2, 2, 5, 2), fill=SILVER_LIGHT)
    d.rectangle((2, 9, 5, 12), fill=GEM)
    d.point((3, 10), fill=GEM_LIGHT)
    d.rectangle((0, 0, 7, 21), outline=INK)
    return image


def check_piece(on):
    """28 x 28: a checkbox, a silver frame with a violet gem when ticked."""
    image = Image.new("RGBA", (28, 28), (0, 0, 0, 0))
    d = ImageDraw.Draw(image)
    d.rectangle((0, 0, 27, 27), fill=INK)
    d.rectangle((1, 1, 26, 26), outline=SILVER)
    d.rectangle((2, 2, 25, 25), fill=PLATE_BOTTOM + (255,))
    if on:
        d.ellipse((8, 8, 19, 19), fill=GEM, outline=INK)
        d.point((11, 10), fill=GEM_LIGHT)
    return image


def track_piece():
    """16 x 12: a slider's track, a dark groove with a silver rim."""
    image = Image.new("RGBA", (16, 12), INK)
    d = ImageDraw.Draw(image)
    d.rectangle((1, 1, 14, 10), outline=SILVER)
    d.rectangle((2, 2, 13, 9), fill=PLATE_BOTTOM + (255,))
    return image


def fill_piece():
    """3 x 3: the slider's filled part, violet."""
    return Image.new("RGBA", (3, 3), GEM)


# --- writing the theme: the game's theme.tres with these pieces' styles in it ----------------------------

def textured(id_, res_path, margins, content=None, center=True, tile=False):
    left, top, right, bottom = margins
    lines = ['[sub_resource type="StyleBoxTexture" id="%s"]' % id_, 'texture = ExtResource("%s")' % res_path,
             "texture_margin_left = %d.0" % left, "texture_margin_top = %d.0" % top, "texture_margin_right = %d.0" % right, "texture_margin_bottom = %d.0" % bottom]
    if content is not None:
        for side, value in zip(("left", "top", "right", "bottom"), content):
            lines.append("content_margin_%s = %d.0" % (side, value))
    if not center:
        lines.append("draw_center = false")
    if tile:  # the border repeats along an edge, as the artist drew it, and is not stretched out of shape
        lines.append("axis_stretch_horizontal = 2")
        lines.append("axis_stretch_vertical = 2")
    return "\n".join(lines) + "\n"


def build(name, pieces, wiring):
    """`pieces` is {piece name: (image, (left, top, right, bottom) margins in the image's own pixels)}."""
    folder = os.path.join(ROOT, "art", "ui", "skins", name)
    os.makedirs(folder, exist_ok=True)
    margins = {}
    for piece, (image, edge) in pieces.items():
        image.save(os.path.join(folder, piece + ".png"))
        margins[piece] = edge
    base = open(os.path.join(ROOT, "ui", "theme.tres"), encoding="utf-8").read()
    ext, subs, assigns = [], [], []
    for k, piece in enumerate(pieces):
        ext.append('[ext_resource type="Texture2D" path="res://art/ui/skins/%s/%s.png" id="skin_%s"]' % (name, piece, piece))
    for style_id, spec in wiring["styles"].items():
        subs.append(textured(style_id, "skin_" + spec[0], margins[spec[0]], spec[1], tile=len(spec) > 2 and spec[2]))
    for line in wiring["assign"]:
        assigns.append(line)
    # the texture styles go in before [resource], the textures after the header, the assignments at its end (a later line wins, so they replace the flat ones)
    header_end = base.index("\n", base.index("[gd_resource")) + 1
    resource_at = base.index("[resource]")
    out = base[:header_end] + "\n".join(ext) + "\n" + base[header_end:resource_at] + "\n".join(subs) + "\n" + base[resource_at:].rstrip("\n") + "\n" + "\n".join(assigns) + "\n"
    # a replaced assignment must not appear twice: drop the base's line for every key assigned here
    keys = {line.split(" = ")[0] for line in assigns}
    kept = []
    seen_assignments = set()
    for line in reversed(out.split("\n")):  # (the last one is kept)
        key = line.split(" = ")[0]
        if key in keys and " = " in line:
            if key in seen_assignments:
                continue
            seen_assignments.add(key)
        kept.append(line)
    out = "\n".join(reversed(kept))
    open(os.path.join(ROOT, "ui", "theme_%s.tres" % name), "w", encoding="utf-8", newline="\n").write(out)
    print("wrote ui/theme_%s.tres and %d pieces in art/ui/skins/%s" % (name, len(pieces), name))


def skin_wiring(button, hint, plate, parchment, chant, field, bar_inset, crown=False, button_text=None):
    """The wiring every skin shares (styles named sk_*, pieces named as in the dictionaries above)."""
    assign = [
        'Choice/styles/normal = SubResource("sk_button")', 'Choice/styles/hover = SubResource("sk_button_hover")', 'Choice/styles/pressed = SubResource("sk_button_pressed")',
        'Choice/styles/focus = SubResource("sk_button_hover")', 'Choice/styles/disabled = SubResource("sk_button")',
        'Back/styles/normal = SubResource("sk_button")', 'Back/styles/hover = SubResource("sk_button_hover")', 'Back/styles/pressed = SubResource("sk_button_pressed")',
        'Back/styles/focus = SubResource("sk_button_hover")', 'Back/styles/disabled = SubResource("sk_button")',
        'Field/styles/normal = SubResource("sk_field")', 'Field/styles/focus = SubResource("sk_button_hover")',
        'Plate/styles/panel = SubResource("sk_plate")', 'Parchment/styles/panel = SubResource("sk_parchment")',
        'Chant/styles/panel = SubResource("sk_chant")', 'Hint/styles/panel = SubResource("sk_hint")',
        'HudBar/styles/frame = SubResource("sk_bar")', 'HudBar/constants/inset_x = %d' % (bar_inset[0] if isinstance(bar_inset, tuple) else bar_inset), 'HudBar/constants/inset_y = %d' % (bar_inset[1] if isinstance(bar_inset, tuple) else bar_inset),
        'HSlider/styles/slider = SubResource("sk_track")', 'HSlider/styles/grabber_area = SubResource("sk_fill")', 'HSlider/styles/grabber_area_highlight = SubResource("sk_fill")',
        'HSlider/icons/grabber = ExtResource("skin_grabber")', 'HSlider/icons/grabber_highlight = ExtResource("skin_grabber")', 'HSlider/icons/grabber_disabled = ExtResource("skin_grabber")',
        'CheckButton/icons/checked = ExtResource("skin_check_on")', 'CheckButton/icons/unchecked = ExtResource("skin_check_off")',
        'CheckButton/icons/checked_disabled = ExtResource("skin_check_off")', 'CheckButton/icons/unchecked_disabled = ExtResource("skin_check_off")',
        'CheckButton/icons/checked_mirrored = ExtResource("skin_check_on")', 'CheckButton/icons/unchecked_mirrored = ExtResource("skin_check_off")',
        'CheckButton/icons/checked_disabled_mirrored = ExtResource("skin_check_off")', 'CheckButton/icons/unchecked_disabled_mirrored = ExtResource("skin_check_off")',
        'OptionButton/styles/normal = SubResource("sk_button")', 'OptionButton/styles/hover = SubResource("sk_button_hover")', 'OptionButton/styles/pressed = SubResource("sk_button_pressed")',
        'OptionButton/styles/focus = SubResource("sk_button_hover")', 'OptionButton/constants/h_separation = 8',
    ]
    if button_text:  # a light button needs dark lettering: (resting, hovered, pressed) as "r, g, b"
        for kind in ("Choice", "Back", "OptionButton"):
            for key, rgb in zip(("font_color", "font_focus_color", "font_hover_color", "font_pressed_color"), (button_text[0], button_text[1], button_text[1], button_text[2])):
                assign.append("%s/colors/%s = Color(%s, 1)" % (kind, key, rgb))
    if crown:
        assign += ['HudBar/constants/crown_sink = %d' % crown, 'HudBar/icons/crown = ExtResource("skin_bar_crown")']
    return {
        "styles": {
            "sk_button": ("button", button), "sk_button_hover": ("button_hover", button), "sk_button_pressed": ("button_pressed", button),
            "sk_field": ("field", field), "sk_plate": ("panel_plate", plate), "sk_parchment": ("parchment", parchment),
            "sk_chant": ("panel_chant", chant), "sk_hint": ("panel_hint", hint), "sk_bar": ("bar_body", None),
            "sk_track": ("slider_track", None), "sk_fill": ("slider_fill", None),
        },
        "assign": assign,
    }


def main():
    pieces = {
        "button": (button_piece(0), (22, 4, 22, 4)),
        "button_hover": (button_piece(1), (22, 4, 22, 4)),
        "button_pressed": (button_piece(2), (22, 4, 22, 4)),
        "field": (small_frame(32, 32, (14, 10, 22)), (8, 8, 8, 8)),
        "dropdown": (small_frame(32, 32, PLATE_BOTTOM), (8, 8, 8, 8)),
        "dropdown_hover": (small_frame(32, 32, PLATE_TOP), (8, 8, 8, 8)),
        "bar_body": (small_frame(32, 32, (16, 12, 26)), (8, 8, 8, 8)),
        "panel_hint": (panel_piece(200, 116, PLATE_TOP, PLATE_BOTTOM, corner=10), (14, 14, 14, 14)),
        "panel_plate": (panel_piece(510, 640, PLATE_TOP, PLATE_BOTTOM), (14, 14, 14, 14)),
        "parchment": (panel_piece(510, 330, PARCHMENT_TOP, PARCHMENT_BOTTOM, corner=12), (14, 14, 14, 14)),
        "panel_chant": (panel_piece(620, 64, PLATE_TOP, PLATE_BOTTOM, corner=8, scrolls=False), (8, 8, 8, 8)),
        "grabber": (grabber_piece(), (0, 0, 0, 0)),
        "check_off": (check_piece(False), (0, 0, 0, 0)),
        "check_on": (check_piece(True), (0, 0, 0, 0)),
        "slider_track": (track_piece(), (4, 4, 4, 4)),
        "slider_fill": (fill_piece(), (1, 1, 1, 1)),
    }
    button = (34, 14, 34, 14)
    wiring = skin_wiring(button, (30, 28, 30, 28), (30, 30, 30, 30), (30, 28, 30, 28), (14, 8, 14, 8), (16, 6, 16, 6), 6)
    wiring["styles"]["sk_drop"] = ("dropdown", (16, 11, 16, 11))
    wiring["styles"]["sk_drop_hover"] = ("dropdown_hover", (16, 11, 16, 11))
    wiring["assign"] = [a for a in wiring["assign"] if not a.startswith("OptionButton/styles/")] + [
        'OptionButton/styles/normal = SubResource("sk_drop")', 'OptionButton/styles/hover = SubResource("sk_drop_hover")',
        'OptionButton/styles/pressed = SubResource("sk_drop_hover")', 'OptionButton/styles/focus = SubResource("sk_drop_hover")']
    build("gothic", pieces, wiring)


if __name__ == "__main__":
    main()
