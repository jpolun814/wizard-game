class_name BookAura
extends Node2D

## What shows the book is no ordinary book: a violet glow that breathes behind it and violet smoke
## curling up off its top. Its origin is the
## middle of the book. The lectern wears it, and so does the book the winner carries.

var _clock := 0.0
var _glow: Node2D
var _rings: Node2D


func _ready() -> void:
	var height := Lectern.book_height()
	_glow = Node2D.new()
	_glow.material = Fx.additive()
	_glow.draw.connect(func() -> void:
		var breathe := 1.0 + 0.12 * sin(_clock * 2.2)
		Fx.draw_glow(_glow, Vector2.ZERO, 78.0 * breathe, Color(0.6, 0.22, 1.0, 0.6))
		Fx.draw_glow(_glow, Vector2.ZERO, 44.0 * breathe, Color(0.75, 0.45, 1.0, 0.45)))
	add_child(_glow)
	# Counter-rotating arcane rings and spiraling starburst motes drawn into the tome.
	_rings = Node2D.new()
	_rings.z_index = 3
	_rings.draw.connect(_draw_arcane)
	add_child(_rings)
	var smoke := CPUParticles2D.new()
	smoke.amount = 22
	smoke.lifetime = 2.2
	smoke.position = Vector2(0.0, -height * 0.5)
	smoke.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	smoke.emission_rect_extents = Vector2(15.0, 2.0)
	smoke.direction = Vector2.UP
	smoke.spread = 30.0
	smoke.initial_velocity_min = 8.0
	smoke.initial_velocity_max = 20.0
	smoke.gravity = Vector2(0.0, -6.0)
	smoke.angle_min = -180.0
	smoke.angle_max = 180.0
	smoke.angular_velocity_min = -30.0
	smoke.angular_velocity_max = 30.0
	smoke.texture = Fx.tex("smoke_04")
	smoke.scale_amount_min = 22.0 / Fx.TEX_SIZE
	smoke.scale_amount_max = 40.0 / Fx.TEX_SIZE
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.5))
	smoke.scale_amount_curve = grow
	smoke.color_ramp = Fx.fade_ramp(Color(0.7, 0.35, 1.0, 0.9))
	smoke.material = Fx.additive()  # it glows, as magic does
	smoke.z_index = 2
	add_child(smoke)


func _draw_arcane() -> void:
	var pulse := 0.8 + 0.2 * sin(_clock * 2.2)
	var violet := Color(0.76, 0.44, 1.0)
	var gold := Color(1.0, 0.88, 0.5)
	# Soft horizontal arcane veil leaking across the base of the tome onto the stone stand.
	var half_h := Lectern.book_height() * 0.5
	for band in 2:
		var phase := fposmod(_clock * 0.42 + float(band) * 0.5, 1.0)
		var w := 18.0 + phase * 30.0
		var y := half_h - phase * 6.0
		var ba := sin(phase * PI) * 0.52 * pulse
		_rings.draw_line(Vector2(-w, y), Vector2(w, y), Color(gold.r, gold.g, gold.b, ba), 1.3)
		_rings.draw_line(Vector2(-w * 0.72, y + 1.5), Vector2(w * 0.72, y + 1.5),
			Color(violet.r, violet.g, violet.b, ba * 0.75), 1.6)
	# Sinuous vertical ley-threads rising softly off the spine and pages into the smoke.
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var base_x := side * (11.0 + float(i / 2) * 10.0)
		var sway_off := float(i) * 1.45
		var pts := PackedVector2Array()
		for s in 9:
			var t := float(s) / 8.0
			var x := base_x + sin(_clock * 2.1 + sway_off + t * 4.2) * (3.5 + t * 6.5)
			var y := half_h - 4.0 - t * 52.0
			pts.append(Vector2(x, y))
		var col := violet.lerp(gold, 0.35 if i % 2 == 0 else 0.75)
		_rings.draw_polyline(pts, Color(col.r, col.g, col.b, 0.36 * pulse), 1.8)
		_rings.draw_polyline(pts, Color(1.0, 0.96, 0.86, 0.22 * pulse), 0.9)
	# Floating geometric glyphs rising slowly from the pages and dissolving into gold dust.
	for i in 5:
		var life := fposmod(_clock * 0.26 + float(i) / 5.0, 1.0)
		var gx := sin(float(i) * 2.4 + _clock * 0.7) * (20.0 + float(i % 2) * 10.0)
		var gy := half_h - 10.0 - life * 58.0
		var ga := sin(life * PI) * 0.92 * pulse
		if ga <= 0.08:
			continue
		var gc := gold if i % 2 == 0 else violet.lightened(0.28)
		_draw_glyph(_rings, Vector2(gx, gy), i % 3, 4.6 + 1.4 * ga,
			Color(gc.r, gc.g, gc.b, ga), _clock * (0.6 if i % 2 == 0 else -0.5) + float(i))


func _draw_glyph(canvas: CanvasItem, at: Vector2, kind: int, r: float, col: Color,
		rot: float) -> void:
	var c := cos(rot)
	var s := sin(rot)
	var rot_pt := func(p: Vector2) -> Vector2:
		return at + Vector2(p.x * c - p.y * s, p.x * s + p.y * c)
	if kind == 0:
		# Hollow arcane diamond rune with a bright center pinpoint.
		var pts := PackedVector2Array([
			rot_pt.call(Vector2(0, -r)),
			rot_pt.call(Vector2(r * 0.7, 0)),
			rot_pt.call(Vector2(0, r)),
			rot_pt.call(Vector2(-r * 0.7, 0)),
			rot_pt.call(Vector2(0, -r)),
		])
		canvas.draw_polyline(pts, col, 1.3)
		canvas.draw_circle(at, 1.2, Color(1.0, 0.97, 0.88, col.a))
	elif kind == 1:
		# Crossed ward rune.
		canvas.draw_line(rot_pt.call(Vector2(0, -r)), rot_pt.call(Vector2(0, r)), col, 1.2)
		canvas.draw_line(rot_pt.call(Vector2(-r * 0.65, -r * 0.25)),
			rot_pt.call(Vector2(r * 0.65, -r * 0.25)), col, 1.2)
		canvas.draw_line(rot_pt.call(Vector2(-r * 0.45, r * 0.35)),
			rot_pt.call(Vector2(r * 0.45, r * 0.35)), col, 1.0)
	else:
		# Tiny chevron / open-book sigil.
		var pts := PackedVector2Array([
			rot_pt.call(Vector2(-r * 0.85, r * 0.35)),
			rot_pt.call(Vector2(0, -r * 0.55)),
			rot_pt.call(Vector2(r * 0.85, r * 0.35)),
		])
		canvas.draw_polyline(pts, col, 1.3)
		canvas.draw_circle(rot_pt.call(Vector2(0, r * 0.35)), 1.1, Color(1.0, 0.97, 0.88, col.a))


func _process(delta: float) -> void:
	_clock += delta
	_glow.queue_redraw()
	_rings.queue_redraw()
