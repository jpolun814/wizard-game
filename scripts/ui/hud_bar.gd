class_name HudBar
extends Control

## A square bar in a dark iron frame, with its name and value written inside it. When the value
## drops, a pale chunk shows
## how much was lost and then drains away, so you can see how hard a hit was.

@export var fill := Color.WHITE
@export var title := ""
# 0 to 1: a pale white veil over the fill, for a bar that cannot go down (unlimited stamina)
var sheen := 0.0

var _rest_x := 0.0  # where the bar sits when it is still
# 1 just after something could not be paid for (a spell with too little stamina): the bar flares
# red, then calms
var _alarm := 0.0
var _value := 1.0
var _max := 1.0
# the most the bar could ever show: what a hit takes off the most is drawn as a dark gap at its end
var _cap := 1.0
var _chip := 1.0  # the share shown by the draining chunk
var _clock := 0.0


func set_value(value: float, maximum: float, cap := -1.0) -> void:
	_value = value
	_max = maximum
	_cap = cap if cap > 0.0 else maximum


func _ready() -> void:
	_rest_x = position.x


## The bar flares red and shakes: what was asked of it could not be paid.
func alarm() -> void:
	_alarm = 1.0


func _process(delta: float) -> void:
	_clock += delta
	_alarm = move_toward(_alarm, 0.0, delta * 0.9)
	# it shakes as it flares, and settles
	position.x = _rest_x + (sin(Time.get_ticks_msec() * 0.06) * 7.0 * _alarm if _alarm > 0.0 else 0.0)
	var share := clampf(_value / _cap, 0.0, 1.0)
	_chip = share if share > _chip else move_toward(_chip, share, delta * 0.6)
	queue_redraw()


## The fill, a lighter line along its top, and the chunk just lost draining away behind it.
func _draw() -> void:
	var share := clampf(_value / _cap, 0.0, 1.0)
	var inner := Rect2(Vector2(4, 4), size - Vector2(8, 8))
	# a theme with a frame of its own (a skin): its art, and the room it leaves inside
	if has_theme_stylebox("frame", "HudBar"):
		draw_style_box(get_theme_stylebox("frame", "HudBar"), Rect2(Vector2.ZERO, size))
		var inset := Vector2(get_theme_constant("inset_x", "HudBar"),
			get_theme_constant("inset_y", "HudBar"))
		inner = Rect2(inset, size - inset * 2.0)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#0b0710"))
		draw_rect(Rect2(Vector2.ZERO, size), Color("#5c4a3c"), false, 2.0)
		draw_rect(Rect2(Vector2(2, 2), size - Vector2(4, 4)), Color("#1b1220"), false, 1.0)
	var most := clampf(_max / _cap, 0.0, 1.0)
	if most < 1.0:  # what hits have taken off the most: a dull red gap at the end
		var from := roundf(inner.size.x * most)
		draw_rect(Rect2(inner.position + Vector2(from, 0), Vector2(inner.size.x - from, inner.size.y)),
			Color(0.45, 0.06, 0.1, 0.6))
	if _chip > share:
		draw_rect(Rect2(inner.position, Vector2(roundf(inner.size.x * _chip), inner.size.y)),
			Color(0.95, 0.85, 0.75, 0.7))
	if share > 0.0:
		var fill_rect := Rect2(inner.position, Vector2(roundf(inner.size.x * share), inner.size.y))
		_draw_fill(fill_rect, inner)
		if sheen > 0.0:
			draw_rect(fill_rect, Color(1.0, 1.0, 1.0, 0.4 * sheen))
	if _alarm > 0.0:
		var pulse := 0.5 + 0.5 * sin(_alarm * 26.0)  # it blinks while it fades
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.1, 0.08, 0.5 * _alarm * pulse))
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.25, 0.2, _alarm), false, 4.0)
	if has_theme_icon("crown", "HudBar"):  # (an ornament standing on the frame's top edge)
		var crown := get_theme_icon("crown", "HudBar")
		draw_texture(crown,
			Vector2(roundf((size.x - crown.get_width()) * 0.5),
			-crown.get_height() + float(get_theme_constant("crown_sink", "HudBar"))))
	var font: Font = Lettering.PIXEL
	if title != "":
		var text := "%s  %d / %d" % [title, roundi(_value), roundi(_max)]
		var font_size := maxi(12, int(inner.size.y * 0.72))
		var baseline := inner.position.y + (inner.size.y + font.get_ascent(font_size)
			- font.get_descent(font_size)) * 0.5
		var at := Vector2(inner.position.x + 8.0, baseline)
		draw_string(font, at + Vector2(1.0, 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			Color(0.02, 0.01, 0.04, 0.92))
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5,
			Color(0.02, 0.01, 0.04, 0.98))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color("#fff6e6"))


## The fill as alchemical potion liquid: shaded bands, subtle rising bubbles, faint tenth ticks,
## a gentle lantern-flicker when low, and a curved meniscus highlight at the leading edge.
func _draw_fill(rect: Rect2, inner: Rect2) -> void:
	var share := clampf(_value / _cap, 0.0, 1.0)
	var base := fill
	var bright_fill := base.get_luminance() > 0.58
	if share <= 0.25 and _alarm <= 0.0:
		var flick := 0.78 + 0.22 * sin(_clock * 9.0)
		base = Color(fill.r * flick, fill.g * flick, fill.b * flick, fill.a)
	var hi_band := base.lightened(0.22 if bright_fill else 0.55)
	var mid_hi := base.lightened(0.08 if bright_fill else 0.22)
	var bands := [[0.0, 0.14, hi_band], [0.14, 0.36, mid_hi],
		[0.36, 0.64, base], [0.64, 0.85, base.darkened(0.22)], [0.85, 1.0, base.darkened(0.45)]]
	for band: Array in bands:
		var top := roundf(rect.size.y * band[0])
		var bottom := roundf(rect.size.y * band[1])
		draw_rect(Rect2(rect.position + Vector2(0.0, top), Vector2(rect.size.x, maxf(1.0, bottom - top))),
			band[2])
	var tick := Color(0.0, 0.0, 0.0, 0.16 if bright_fill else 0.12)
	for k in range(1, 10):
		var x := roundf(inner.position.x + inner.size.x * k / 10.0)
		if x < rect.position.x + rect.size.x - 1.0:
			draw_rect(Rect2(Vector2(x, rect.position.y), Vector2(1.0, rect.size.y)), tick)
	# Slow rising potion bubbles inside the filled liquid.
	if rect.size.x > 18.0 and rect.size.y > 8.0:
		var bubble_rgb := Color(0.22, 0.32, 0.45) if bright_fill else Color(1.0, 0.96, 0.98)
		for i in 8:
			var bx_u := fmod(float(i) * 0.37 + 0.11, 0.92) + 0.04
			var bx := rect.position.x + rect.size.x * bx_u
			var life := fposmod(_clock * 0.55 + float(i) * 0.29, 1.0)
			var by := rect.position.y + rect.size.y - 2.0 - life * (rect.size.y - 4.0)
			var br := 1.2 if i % 2 == 0 else 2.0
			var ba := 0.58 * sin(life * PI)
			if ba > 0.08:
				draw_arc(Vector2(bx, by), br, 0.0, TAU, 8, Color(bubble_rgb, ba), 1.0)
	# Curved glowing meniscus highlight at the fill edge.
	if rect.size.x > 4.0:
		var edge := Vector2(rect.position.x + rect.size.x - 2.0, rect.position.y + rect.size.y * 0.5)
		draw_arc(edge, rect.size.y * 0.42, -PI * 0.42, PI * 0.42, 8,
			Color(base.lightened(0.8), 0.9), 2.0)
