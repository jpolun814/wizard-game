class_name MenuHalo
extends Control

## Hover magic on a spellbook choice (#3 — Arcane Ring & Charge Sparks): counter-rotating dashed
## arcane rings centered on the sign, a ley-line extending beneath the inscription, and diamond
## starburst sparks spiraling inward as if charging the spell.

var color := Menu.GLOW
var sign_center := Vector2(16.0, 20.0)  # center of the small sign in halo-local coords
var intensity := 0.0
var _target := 0.0
var _clock := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true


func set_lit(lit: bool) -> void:
	_target = 1.0 if lit else 0.0
	if lit and intensity < 0.01:
		_clock = 0.0


func _process(delta: float) -> void:
	var rate := 4.2 if _target > intensity else 2.8
	var prev := intensity
	intensity = move_toward(intensity, _target, delta * rate)
	if intensity > 0.005:
		_clock += delta
		queue_redraw()
	elif prev > 0.0:
		queue_redraw()


func _draw() -> void:
	if intensity <= 0.005:
		return
	var pulse := 0.86 + 0.14 * sin(_clock * 4.2)
	var a := intensity * pulse
	var phase := _clock * 2.6

	# Soft halo behind the rotating ring so it reads crisply on the parchment.
	var outer_r := 18.0 + 3.5 * (1.0 - intensity)
	var inner_r := 12.5
	draw_circle(sign_center, outer_r + 5.0, Color(color, a * 0.14))
	draw_circle(sign_center, inner_r + 2.0, Color(color, a * 0.18))

	# Outer counter-rotating dashed arcane circle (8 arcs, clockwise).
	var ring_col := Color(color, a * 0.88)
	var arc_span := deg_to_rad(26.0)
	for seg in 8:
		var ang0 := phase + float(seg) * TAU / 8.0
		draw_arc(sign_center, outer_r, ang0, ang0 + arc_span, 10, ring_col, 2.0)

	# Inner counter-rotating sigil ring (4 fine warm-gold arcs, counter-clockwise).
	var inner_col := Color(1.0, 0.96, 0.82, a * 0.78)
	var inner_span := deg_to_rad(44.0)
	for seg in 4:
		var ang0 := -phase * 1.5 + float(seg) * TAU / 4.0
		draw_arc(sign_center, inner_r, ang0, ang0 + inner_span, 12, inner_col, 1.2)

	# Ley-line extending smoothly from the outer ring beneath the inscription.
	var line_y := sign_center.y + 16.0
	var line_start := sign_center.x + outer_r
	var line_end := line_start + maxf(0.0, size.x - line_start - 4.0) * sqrt(intensity)
	if line_end > line_start + 2.0:
		draw_line(Vector2(line_start, line_y), Vector2(line_end, line_y), Color(color, a * 0.34), 3.0)
		draw_line(Vector2(line_start, line_y), Vector2(line_end, line_y), Color(color, a * 0.72), 1.2)

	# Eight diamond starburst sparks spiraling gently inward toward the sign.
	for i in 8:
		var life := fposmod(_clock * 0.85 + float(i) / 8.0, 1.0)
		var dist := (1.0 - life) * 58.0 + 14.0
		var ang := phase + float(i) * 0.9
		var pos := sign_center + Vector2(cos(ang) * dist * 1.8, sin(ang) * dist * 0.55)
		var pa := sin(life * PI) * a
		if pa > 0.08:
			_draw_star(pos, 4.2, 1.3, Color(color, pa * 0.92))
			_draw_star(pos, 2.2, 0.7, Color(1.0, 0.97, 0.88, pa * 0.95))


func _draw_star(center: Vector2, r_out: float, r_in: float, fill: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := -PI * 0.5 + float(i) * PI * 0.25
		var r := r_out if i % 2 == 0 else r_in
		pts.append(center + Vector2(cos(a) * r, sin(a) * r))
	draw_colored_polygon(pts, fill)
