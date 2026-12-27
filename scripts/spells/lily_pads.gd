class_name LilyPads
extends FloraSpell

## Lily Pads: a pad drawn as a ring, then a level line across: a row of floating leaves appears
## along that line, but only on water: each leaf settles on the
## surface of the pool below the line (owner, 2026-11-16: they should never hang in the air or lie
## over a dry pit). Each one holds your weight, so you can walk
## across water on them. After 8 seconds they sink. Fire burns them, and a flood washes them away.

const SINK_SECONDS := 1.0
# how far below the drawn line a pool's surface can be for the leaf to settle on it
const PAD_FLOAT_REACH := 320.0
const LEAF := preload("res://art/props/lily_pad.png")  # drawn by tools/wizard_parts/props.py

const ABOVE := 10.0    # how far over the water the box of the pads reaches

# the spell's level when cast (SpellCast.add sets it)
var level := 1
var seconds := 0.0
var pad_width := 0.0
# the drawn line, in world points; set before the pads enter the tree
var line := PackedVector2Array()
var _age := 0.0
var _sinking := -1.0  # counts up once the pads have begun to sink
var _pads: Array[Node2D] = []
var _statics: Array[StaticBody2D] = []
var _box := Rect2()


## Whose sounds it makes (see FloraSpell).
func spell_owner() -> String:
	return "Lily Pads"


func _ready() -> void:
	seconds = Motion.number_level("Lily Pads", "floor", "for", level)
	pad_width = Motion.number_level("Lily Pads", "floor", "wide", level)
	add_to_group("lily_pads")
	var span := GestureTemplates.bounds(line)
	var count := clampi(roundi(span.size.x / (pad_width + 8.0)), 2, 8)
	var low := -INF
	var high := INF
	for i in count:
		var x := span.position.x + (i + 0.5) * span.size.x / count
		var y := _line_height_at(x)
		var water := PondQueries.surface_below(get_tree(), x, y, PAD_FLOAT_REACH)
		if water == INF:
			continue  # there is no water under this part of the line: no leaf grows there
		# a leaf floats on the water as it is now, not at the height it was drawn
		y = (water if water < INF else y) - 2.0
		low = maxf(low, y)
		high = minf(high, y)
		var pad := Node2D.new()
		pad.position = Vector2(x, y)
		var leaf := Sprite2D.new()
		leaf.texture = LEAF
		leaf.offset = Vector2(0, 6.0)
		leaf.z_index = 1
		pad.add_child(leaf)
		var platform := StaticBody2D.new()
		platform.collision_layer = 16  # a one-way platform
		platform.collision_mask = 0
		var shape := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(pad_width, 8.0)
		shape.shape = rect
		shape.position = Vector2(0, 4.0)
		shape.one_way_collision = true
		shape.one_way_collision_margin = 6.0
		platform.add_child(shape)
		pad.add_child(platform)
		pad.scale = Vector2(0.05, 0.05)
		add_child(pad)
		var grow := pad.create_tween()
		grow.tween_interval(i * 0.06)
		grow.tween_property(pad, "scale", Vector2.ONE,
			0.25).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		_pads.append(pad)
		_statics.append(platform)
	if _pads.is_empty():
		FloatText.spawn(get_parent(), Vector2(span.get_center().x, span.position.y - 30.0), "No water",
			Color("#cfe8ff"), 1.0)
		queue_free()
		return
	_box = Rect2(span.position.x - 10.0, high - ABOVE, span.size.x + 20.0,
		low - high + ABOVE + 24.0)
	Sfx.cue("Lily Pads", "wind", Vector2(span.get_center().x, high), -6.0)


## Whether a body stands on these leaves (fire would burn what it stands on).
func carries(body: Node2D) -> bool:
	return not _pads.is_empty() and _sinking < 0.0 and _box.grow(6.0).has_point(body.global_position)


## The height of the drawn line at an x position, averaged over the points near it.
func _line_height_at(x: float) -> float:
	var sum := 0.0
	var count := 0
	for p in line:
		if absf(p.x - x) < pad_width * 0.6:
			sum += p.y
			count += 1
	return sum / count if count > 0 else line[0].y


func _physics_process(delta: float) -> void:
	_age += delta
	if _sinking >= 0.0:
		_sinking += delta
		for pad in _pads:
			pad.position.y += 22.0 * delta
			pad.modulate.a = clampf(1.0 - _sinking / SINK_SECONDS, 0.0, 1.0)
		if _sinking >= SINK_SECONDS:
			queue_free()
		return
	_burn(delta, _box)
	if _age >= seconds - 1.5:
		for pad in _pads:
			pad.modulate.a = 0.6 + 0.4 * sin(_age * 16.0)  # the leaves flicker before they go
	if _age >= seconds:
		sink()


## The pads float: their flames stand on the leaves, at the water's surface.
func _flame_area(box: Rect2) -> Rect2:
	return Rect2(box.position.x, box.position.y, box.size.x, ABOVE)


## Each flame stands on the leaf nearest to it, its own foot a pixel clear of the water (the leaf
## lies in the surface, and a flame in the water goes out).
func _stand_flames(fire: Node2D, _area: Rect2) -> void:
	for flame in Flames.tongues(fire):
		var leaf := _pads[0]
		for pad in _pads:
			if absf(pad.position.x - flame.position.x) < absf(leaf.position.x - flame.position.x):
				leaf = pad
		flame.position.x = clampf(flame.position.x, leaf.position.x - pad_width * 0.5,
			leaf.position.x + pad_width * 0.5)
		flame.position.y += leaf.position.y + 1.0 - Drawn.of_sprite(flame).foot(flame.transform)


## The pads go under: they stop being solid at once, and drift down out of sight. A flood does this
## too.
func sink() -> void:
	if _sinking >= 0.0:
		return
	_sinking = 0.0
	_drop_platforms()


## Nothing stands on them from now on.
func _drop_platforms() -> void:
	for platform in _statics:
		platform.queue_free()
	_statics.clear()


func _burned_down() -> void:
	_drop_platforms()
	queue_free()


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return super() + PackedStringArray(["_age", "_sinking"])


func show_standing(said: Dictionary) -> void:
	super(said)
	if _sinking >= 0.0:
		_drop_platforms()
