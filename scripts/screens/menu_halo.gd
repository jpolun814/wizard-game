class_name MenuHalo
extends Control

## The living glow under a hovered spellbook inscription: a breathing school-colored aura,
## a tapered enchanted-ink underline that sweeps outward as the choice kindles, and a soft
## glint traveling along the line.

var color := Menu.GLOW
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
	var mid_y := size.y * 0.5
	var center := Vector2(size.x * 0.48, mid_y)
	var rx := maxf(size.x * 0.58, 24.0)
	var ry := maxf(size.y * 0.62, 16.0)

	# Layered soft elliptical aura under the sign and word.
	for i in 4:
		var t := float(i + 1) / 4.0
		var ring_r := Vector2(rx * (0.45 + 0.55 * t), ry * (0.55 + 0.65 * t))
		var alpha := a * (0.13 * (1.0 - t * 0.62))
		_draw_oval(center, ring_r, Color(color, alpha))

	# Sweeping tapered enchanted-ink underline beneath the inscription.
	var sweep := ease(intensity, 0.4)
	var line_y := size.y - 3.0
	var half_span := size.x * 0.5 * sweep
	var cx := size.x * 0.48
	var left := maxf(0.0, cx - half_span)
	var right := minf(size.x, cx + half_span)
	if right - left > 4.0:
		draw_line(Vector2(left, line_y), Vector2(right, line_y), Color(color, a * 0.38), 5.0)
		draw_line(Vector2(left, line_y), Vector2(right, line_y), Color(color, a * 0.85), 2.0)
		draw_line(Vector2(left + 4.0, line_y), Vector2(right - 4.0, line_y),
			Color(1.0, 0.96, 0.84, a * 0.65), 1.0)
		# Traveling glint spark sweeping softly back and forth along the underline.
		var u := 0.5 + 0.46 * sin(_clock * 2.1)
		var glint := Vector2(lerpf(left, right, u), line_y)
		draw_circle(glint, 4.5, Color(color, a * 0.45))
		draw_circle(glint, 2.0, Color(1.0, 0.97, 0.88, a * 0.95))


func _draw_oval(center: Vector2, radii: Vector2, fill: Color) -> void:
	var pts := PackedVector2Array()
	var steps := 24
	for i in steps:
		var ang := TAU * float(i) / float(steps)
		pts.append(center + Vector2(cos(ang) * radii.x, sin(ang) * radii.y))
	draw_colored_polygon(pts, fill)
