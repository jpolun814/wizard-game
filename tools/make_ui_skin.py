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

from PIL import Image, ImageDraw, ImageOps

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
PARCHMENT_TOP = (168, 150, 132)  # a dim parchment for the reading panels, a third of the way toward the menu book's page (215, 181, 148)
PARCHMENT_BOTTOM = (128, 114, 104)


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
        image.alpha_composite(gem_art("diamond", 7), (g - 3, 13))  # the diamond gem, centered on the end
    return image


N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))


def inside_round(x, y, w, h, r, k=0):
    """Is pixel (x, y) inside a rounded rectangle of corner radius r, shrunk by k on every side?"""
    if x < k or y < k or x >= w - k or y >= h - k:
        return False
    rr = max(r - k, 0)
    px, py = x + 0.5, y + 0.5
    dx = max(k + rr - px, px - (w - k - rr), 0.0)
    dy = max(k + rr - py, py - (h - k - rr), 0.0)
    return dx * dx + dy * dy <= rr * rr


def rim_pixels(w, h, r, k=0):
    """The pixels on the edge of the rounded shape (inside, with an outside neighbour)."""
    return [(x, y) for y in range(h) for x in range(w)
            if inside_round(x, y, w, h, r, k) and any(not inside_round(x + dx, y + dy, w, h, r, k) for dx, dy in N4)]


def rounded_piece(w, h, r, top, bottom, rule=True):
    """A rounded plate: the violet gradient inside, a silver rim on the edge, and (for big pieces) a dark rule inside it."""
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = image.load()
    for y in range(h):
        for x in range(w):
            if inside_round(x, y, w, h, r):
                px[x, y] = plate_at(y, h, 0.0, top, bottom)
    for x, y in rim_pixels(w, h, r):  # the rim is lit on top and shaded underneath
        px[x, y] = SILVER_LIGHT if y < h / 2 else SILVER
    if rule and w >= 24 and h >= 24:
        for x, y in rim_pixels(w, h, r, 2):
            px[x, y] = SILVER_DARK
    return image


def corner_ornament(image, r, style):
    """Each corner of a panel: `scroll` is a scroll with a gem on the rim, `gem` only the gem, `bead` a row of beads on the rim's arc."""
    w, h = image.size
    d = ImageDraw.Draw(image)
    on_rim = r - r / math.sqrt(2)  # where the rim's arc crosses the corner diagonal
    inward = r * 0.55              # where the scroll's centre sits, further in
    for x0, sx in ((0, 1), (w - 1, -1)):
        for y0, sy in ((0, 1), (h - 1, -1)):
            gx, gy = x0 + sx * on_rim, y0 + sy * on_rim
            if style in ("scroll", "gem"):
                gem = gem_art("diamond", 7)  # the diamond gem, centered on the rim
                image.alpha_composite(gem, (int(round(gx - 3.5)), int(round(gy - 3.5))))
            if style == "scroll":
                cx, cy = x0 + sx * inward, y0 + sy * inward
                start = math.atan2(sy, sx) + math.pi
                spiral(d, cx, cy, 3.4, 1.5, SILVER_LIGHT, start, sx * sy)
            if style == "bead":
                for t in range(1, 6):
                    a = t * (math.pi / 2) / 6
                    bx = x0 + sx * (r - r * math.cos(a))
                    by = y0 + sy * (r - r * math.sin(a))
                    d.point((bx, by), fill=SILVER_SHINE)


def panel_piece(width, height, top, bottom, r=18, style="scroll", scrolls=True):
    """A big plate: rounded corners, the rim, an ornament on each corner and beads along the top and bottom."""
    image = rounded_piece(width, height, r, top, bottom)
    if scrolls:
        corner_ornament(image, r, style)
        d = ImageDraw.Draw(image)
        for x in range(r + 6, width - r - 6, 8):
            d.point((x, 4), fill=SILVER_SHINE)
            d.point((x, height - 5), fill=SILVER_SHINE)
    return image


def small_frame(width, height, fill, r=10):
    """A small rounded box (field, dropdown, bar body): one flat colour with the rim."""
    return rounded_piece(width, height, r, fill, fill, rule=False)


def grabber_piece():
    """26 x 26: a slider's handle, the diamond gem alone (no plate behind it)."""
    return gem_art("diamond", 26)


def check_piece(on):
    """28 x 28: a round check box, a silver ring, with the diamond gem filling it when ticked."""
    image = rounded_piece(28, 28, 14, PLATE_TOP, PLATE_BOTTOM, rule=False)
    if on:
        image.alpha_composite(gem_art("diamond", 22), (3, 3))
    return image


def track_piece():
    """16 x 12: a slider's track, a dark pill with a silver rim."""
    return rounded_piece(16, 12, 5, PLATE_BOTTOM, PLATE_BOTTOM, rule=False)


def fill_piece():
    """8 x 8: the slider's filled part, a violet pill (round, so it fits the rounded track)."""
    return rounded_piece(8, 8, 4, GEM[:3], GEM[:3], rule=False)


GEM_RAMP = [(240, 222, 255), (201, 168, 255), (138, 92, 214), (92, 52, 160), (56, 30, 100)]  # light to dark
SILVER_BODY_TOP = (206, 209, 222, 255)   # a page arrow's silver fill, lit at the top
SILVER_BODY_LOW = (150, 153, 170, 255)   # shaded at the foot
SILVER_RIM = (122, 125, 146, 255)        # the rim round the fill: darker, so it reads against it


def diamond_gem(size: int) -> Image.Image:
    """A violet diamond lozenge cut into facets: a bright table in the middle, four facets lit from the
    top-left, a dark edge and a white sparkle. A gradient alone read as three flat colors at 17 to 26 px."""
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = image.load()
    c = (size - 1) / 2.0
    for y in range(size):
        for x in range(size):
            dx, dy = x - c, y - c
            if abs(dx) + abs(dy) > c:
                continue
            if abs(dx) + abs(dy) > c - 1.0:
                px[x, y] = INK  # the outline
                continue
            if abs(dx) + abs(dy) <= c * 0.42:
                tone = GEM_RAMP[0]  # the table, the brightest
            elif abs(abs(dx) - abs(dy)) < 0.9:
                tone = GEM_RAMP[3]  # the facet edges, a step dark
            elif dx < 0 and dy < 0:
                tone = GEM_RAMP[1]
            elif dx > 0 and dy < 0 or dx < 0:
                tone = GEM_RAMP[2]
            else:
                tone = GEM_RAMP[4]
            px[x, y] = tone + (255,)
    sparkle = int(round(c - c * 0.5))
    px[(sparkle, sparkle)] = (255, 255, 255, 255)
    return image


def gem_art(cut: str, size: int = 11) -> Image.Image:
    """A violet gem in pixels: a faceted outline, a 5-step light ramp top-left to bottom-right, and a white
    sparkle. `cut` picks the outline: 'oval' (a round brilliant), 'diamond' (a lozenge, faceted by
    diamond_gem) or 'octagon' (flat table, set in a silver bezel)."""
    if cut == "diamond":
        return diamond_gem(size)
    bezel = cut == "octagon"
    total = size + (2 if bezel else 0)
    image = Image.new("RGBA", (total, total), (0, 0, 0, 0))
    px = image.load()
    c = (total - 1) / 2.0
    r = (size - 1) / 2.0

    def inside(x, y, rr):
        dx, dy = x - c, y - c
        if cut == "diamond":
            return abs(dx) + abs(dy) <= rr
        if cut == "octagon":
            return max(abs(dx), abs(dy)) <= rr and abs(dx) + abs(dy) <= 1.45 * rr
        return dx * dx + dy * dy <= (rr + 0.4) ** 2

    if bezel:  # the silver setting round the stone
        for y in range(total):
            for x in range(total):
                if inside(x, y, r + 1.6) and not inside(x, y, r - 0.1):
                    px[x, y] = SILVER_RIM
    for y in range(total):
        for x in range(total):
            if not inside(x, y, r):
                continue
            dx, dy = x - c, y - c
            t = (dx + dy + 2 * r) / (4 * r)       # 0 top-left, 1 bottom-right
            tone = GEM_RAMP[min(4, max(0, int((1 - t) * 5)))]
            if cut != "diamond" and (abs(dx) < 0.6 or abs(dy) < 0.6):
                tone = GEM_RAMP[min(4, max(0, GEM_RAMP.index(tone) + 1))]  # a facet line, one step darker
            px[x, y] = tone + (255,)
            if not inside(x + 1, y, r) or not inside(x - 1, y, r) or not inside(x, y + 1, r) or not inside(x, y - 1, r):
                px[x, y] = INK
    spark = (int(round(c - r * 0.45)), int(round(c - r * 0.45)))
    px[spark] = (255, 255, 255, 255)
    return image


def arrow_art(gem_cut: str, way: int = 1) -> Image.Image:
    """A page arrow in pixels, pointing right (way 1) or left (way -1): a silver fill shaded top to foot, a
    darker rim, an ink outline, two scrolls curling from the base corners, and the gem in the belly. Drawn
    at the size the stats screen shows it, 36 x 52."""
    w, h = 36, 52
    image = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = image.load()

    def inside(x, y, shrink=0.0):
        if y < shrink or y > h - 1 - shrink:
            return False
        half = (h - 1) / 2.0
        reach = (w - 1 - 2 * shrink) * (1 - abs(y - half) / half)
        return x >= shrink and x <= shrink + reach

    for y in range(h):
        for x in range(w):
            if not inside(x, y):
                continue
            edge = any(not inside(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
            if edge:
                px[x, y] = INK
            elif not inside(x, y, 1.0):
                px[x, y] = SILVER_RIM
            else:
                t = y / (h - 1)
                px[x, y] = tuple(int(SILVER_BODY_TOP[i] * (1 - t) + SILVER_BODY_LOW[i] * t) for i in range(3)) + (255,)
    d = ImageDraw.Draw(image)
    for side in (1, -1):  # a scroll at each base corner, curling into the arrow
        spiral(d, 4, (h - 1) / 2 + side * 16, 3.2, 1.4, SILVER_BODY_TOP, math.pi * 0.5, side)
    gem = gem_art(gem_cut)
    image.alpha_composite(gem, (int(w * 0.45 - gem.width / 2), int(h / 2 - gem.height / 2)))
    if way < 0:
        image = ImageOps.mirror(image)
    return image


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
        "field": (small_frame(32, 32, (14, 10, 22), r=10), (11, 11, 11, 11)),
        "dropdown": (small_frame(32, 32, PLATE_BOTTOM, r=10), (11, 11, 11, 11)),
        "dropdown_hover": (small_frame(32, 32, PLATE_TOP, r=10), (11, 11, 11, 11)),
        "bar_body": (small_frame(32, 32, (16, 12, 26), r=14), (15, 15, 15, 15)),
        "panel_hint": (panel_piece(200, 116, PLATE_TOP, PLATE_BOTTOM, r=14), (16, 16, 16, 16)),
        "panel_plate": (panel_piece(510, 640, PLATE_TOP, PLATE_BOTTOM), (20, 20, 20, 20)),
        "parchment": (panel_piece(510, 330, PARCHMENT_TOP, PARCHMENT_BOTTOM), (20, 20, 20, 20)),
        "panel_chant": (panel_piece(620, 64, PLATE_TOP, PLATE_BOTTOM, r=16, scrolls=False), (18, 18, 18, 18)),
        "grabber": (grabber_piece(), (0, 0, 0, 0)),
        "check_off": (check_piece(False), (0, 0, 0, 0)),
        "check_on": (check_piece(True), (0, 0, 0, 0)),
        "slider_track": (track_piece(), (5, 5, 5, 5)),
        "slider_fill": (fill_piece(), (3, 3, 3, 3)),
    }
    button = (34, 14, 34, 14)
    wiring = skin_wiring(button, (30, 28, 30, 28), (30, 30, 30, 30), (30, 28, 30, 28), (14, 8, 14, 8), (16, 6, 16, 6), (14, 6))
    wiring["styles"]["sk_drop"] = ("dropdown", (16, 11, 16, 11))
    wiring["styles"]["sk_drop_hover"] = ("dropdown_hover", (16, 11, 16, 11))
    wiring["assign"] = [a for a in wiring["assign"] if not a.startswith("OptionButton/styles/")] + [
        'OptionButton/styles/normal = SubResource("sk_drop")', 'OptionButton/styles/hover = SubResource("sk_drop_hover")',
        'OptionButton/styles/pressed = SubResource("sk_drop_hover")', 'OptionButton/styles/focus = SubResource("sk_drop_hover")']
    build("gothic", pieces, wiring)
    # the stats screen's page arrows: pictures of their own, not theme pieces
    folder = os.path.join(ROOT, "art", "ui", "skins", "gothic")
    arrow_art("diamond", 1).save(os.path.join(folder, "page_arrow_right.png"))
    arrow_art("diamond", -1).save(os.path.join(folder, "page_arrow_left.png"))


if __name__ == "__main__":
    main()
