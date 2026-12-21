class_name MenuInk
extends Control

## The spell stroke being drawn on the home screen: glowing multi-layered pixel ink with trailing
## diamond starburst sparks drifting softly behind the pen point as you draw.

var cell := Spellbook.CELL   # screen pixels to one pixel of the book's art, as for `MenuSign`

var _points := PackedVector2Array()
var _fade := 0.0
var _letting_go := false
var _flare := 0.0
var _sparks: Array[Dictionary] = []  # [{"pos", "vel", "life", "max_life", "size"}]
var _spark_idx := 0


func set_stroke(points: PackedVector2Array) -> void:
	if points.size() > _points.size() and points.size() >= 2:
		var tip := points[points.size() - 1]
		var prev := points[points.size() - 2]
		var dir := (tip - prev).normalized()
		if _sparks.size() < 28:
			_spark_idx += 1
			var side := Vector2(-dir.y, dir.x) * (1.0 if _spark_idx % 2 == 0 else -1.0)
			_sparks.append({
				"pos": tip + side * 3.0,
				"vel": (side * 22.0 + Vector2(0.0, -24.0) - dir * 10.0),
				"life": 0.0,
				"max_life": 0.45 + 0.15 * float(_spark_idx % 3),
				"size": 3.8 + 1.2 * float(_spark_idx % 2),
			})
	_points = points.duplicate()
	_fade = 1.0
	_letting_go = false
	queue_redraw()


func let_go() -> void:
	_letting_go = true


func flare() -> void:
	_flare = 1.0


func _process(delta: float) -> void:
	var dirty := false
	if _letting_go and _fade > 0.0:
		_fade = maxf(_fade - delta * (2.0 if _flare > 0.0 else 1.2), 0.0)
		dirty = true
	if _flare > 0.0:
		_flare = maxf(_flare - delta * 2.0, 0.0)
		dirty = true
	if not _sparks.is_empty():
		var kept: Array[Dictionary] = []
		for spark: Dictionary in _sparks:
			var life: float = spark["life"] + delta
			if life < float(spark["max_life"]):
				spark["life"] = life
				spark["pos"] = spark["pos"] + spark["vel"] * delta
				spark["vel"] = spark["vel"] * (1.0 - minf(delta * 2.2, 0.5))
				kept.append(spark)
		_sparks = kept
		dirty = true
	if dirty:
		queue_redraw()


func _draw() -> void:
	var aether := Color(0.57, 0.73, 1.0)
	if _points.size() >= 2 and _fade > 0.0:
		var core := PixelInk.along(_points, cell)
		var inner := PixelInk.bleed(core)
		var outer := PixelInk.bleed(inner)
		var halo_col := Menu.GLOW.lerp(aether, 0.32 * (1.0 - _flare))
		PixelInk.fill(self, outer, cell, Color(halo_col, 0.3 * _fade), inner)
		PixelInk.fill(self, inner, cell, Color(halo_col, 0.68 * _fade), core)
		PixelInk.fill(self, core, cell, Color(1.0, 0.96, 0.8, _fade))
	for spark: Dictionary in _sparks:
		var t: float = spark["life"] / maxf(float(spark["max_life"]), 0.01)
		var sa := sin(t * PI)
		var sz: float = float(spark["size"]) * (1.0 - t * 0.35)
		var pos: Vector2 = spark["pos"]
		_draw_star(pos, sz, sz * 0.3, Color(aether.lerp(Menu.GLOW, 0.5), sa * 0.88))
		_draw_star(pos, sz * 0.55, sz * 0.18, Color(1.0, 0.98, 0.9, sa))


func _draw_star(center: Vector2, r_out: float, r_in: float, fill: Color) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var ang := -PI * 0.5 + float(i) * PI * 0.25
		var r := r_out if i % 2 == 0 else r_in
		pts.append(center + Vector2(cos(ang) * r, sin(ang) * r))
	draw_colored_polygon(pts, fill)
