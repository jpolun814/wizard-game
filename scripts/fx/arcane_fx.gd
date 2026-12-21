class_name ArcaneFx
extends RefCounted

## Shared procedural arcane flourishes matching MenuHalo (scripts/screens/menu_halo.gd):
## 8-point diamond starburst sparks, counter-rotating dashed arcane rings, and orbiting motes.
## Everything here is deterministic in `phase`/`clock` (no RNG calls).


## Draws an 8-point diamond starburst polygon centered at `center`.
static func draw_star(canvas: CanvasItem, center: Vector2, r_out: float, r_in: float,
		fill: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var ang := -PI * 0.5 + float(i) * PI * 0.25
		var r := r_out if i % 2 == 0 else r_in
		pts.append(center + Vector2(cos(ang) * r, sin(ang) * r))
	canvas.draw_colored_polygon(pts, fill)


## Draws a glowing diamond spark (tinted halo + warm white-gold core).
static func draw_spark(canvas: CanvasItem, center: Vector2, size: float, color: Color,
		alpha := 1.0) -> void:
	if alpha <= 0.04 or size <= 0.2:
		return
	draw_star(canvas, center, size, size * 0.3, Color(color.r, color.g, color.b, alpha * 0.9))
	draw_star(canvas, center, size * 0.52, size * 0.17, Color(1.0, 0.97, 0.88, alpha * 0.95))


## Draws evenly spaced dashed arcs around `center`.
static func draw_orbit_ring(canvas: CanvasItem, center: Vector2, radius: float, phase: float,
		count: int, arc_deg: float, color: Color, width := 1.5, segments := 10) -> void:
	if color.a <= 0.01 or radius <= 1.0:
		return
	var span := deg_to_rad(arc_deg)
	var step := TAU / float(maxi(count, 1))
	for seg in count:
		var ang0 := phase + float(seg) * step
		canvas.draw_arc(center, radius, ang0, ang0 + span, segments, color, width)


## Draws `count` starburst sparks orbiting on an ellipse around `center`.
static func draw_orbit_sparks(canvas: CanvasItem, center: Vector2, rx: float, ry: float,
		phase: float, count: int, color: Color, size := 4.0, alpha := 1.0) -> void:
	if alpha <= 0.02:
		return
	for i in count:
		var ang := phase + float(i) * TAU / float(maxi(count, 1))
		var pulse := 0.72 + 0.28 * sin(phase * 2.1 + float(i) * 1.7)
		var pos := center + Vector2(cos(ang) * rx, sin(ang) * ry)
		draw_spark(canvas, pos, size * (0.8 + 0.3 * pulse), color, alpha * pulse)


## Spawns a short-lived burst of diamond starburst sparks that drift outward and fade.
static func burst_sparks(parent: Node, at: Vector2, color: Color, count := 8, speed := 65.0,
		life := 0.48, spark_size := 4.6, up_bias := -18.0, z := 8) -> void:
	if parent == null:
		return
	var node := _SparkBurst.new()
	node.global_position = at
	node.z_index = z
	node._color = color
	node._life = life
	node._size = spark_size
	for i in count:
		var ang := float(i) * TAU / float(maxi(count, 1)) + 0.23
		var spd := speed * (0.72 + 0.4 * float((i * 3) % 4) / 3.0)
		node._vels.append(Vector2(cos(ang) * spd, sin(ang) * spd * 0.75 + up_bias))
		node._pos.append(Vector2.ZERO)
	parent.add_child(node)


class _SparkBurst extends Node2D:
	var _color := Color.WHITE
	var _life := 0.45
	var _age := 0.0
	var _size := 4.5
	var _pos: Array[Vector2] = []
	var _vels: Array[Vector2] = []

	func _process(delta: float) -> void:
		_age += delta
		if _age >= _life:
			queue_free()
			return
		var drag := 1.0 - minf(delta * 3.2, 0.5)
		for i in _pos.size():
			_pos[i] += _vels[i] * delta
			_vels[i] *= drag
		queue_redraw()

	func _draw() -> void:
		var t := clampf(_age / maxf(_life, 0.01), 0.0, 1.0)
		var alpha := sin(t * PI)
		var sz := _size * (1.0 - t * 0.35)
		for i in _pos.size():
			ArcaneFx.draw_spark(self, _pos[i], sz, _color, alpha)
