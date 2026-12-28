class_name Hazard
extends Area2D

## A patch of burning ground, left where a volcano's lava lands. It burns whoever stands in it for a
## few seconds.
## Whoever stands in it burns, whoever lit it.

const FIRE_TICK := 0.5
const FIRE_DAMAGE := 2

var width := 24.0
var _age := 0.0
var _life := 3.0
var _flames: Node2D
var _shape: Pieces  # of its flames, made when first asked for, and where the patch lay then
var _shape_at := Vector2.ZERO


## Places a patch centered on the point it is given, standing on the ground there. Where a patch
## already burns, it burns on instead of a second
## being lit over it: every patch is a light and a fire to draw, and a volcano throws a great many.
static func place(parent: Node, at: Vector2, patch_width: float, life: float) -> Hazard:
	for other: Hazard in parent.get_tree().get_nodes_in_group("fires").filter(func(n: Node) -> bool:
		return n is Hazard):
		if (absf(other.global_position.x - at.x) < patch_width * 0.75
				and absf(other.global_position.y - at.y) < 24.0 and not other.is_queued_for_deletion()):
			other._age = 0.0
			other._life = life
			return other
	var hazard := lay(at, patch_width, life)
	# lava lands inside a physics callback, where a new area cannot be added yet
	parent.add_child.call_deferred(hazard)
	return hazard


## A patch of its own, still to be added to the world.
static func lay(at: Vector2, patch_width: float, life: float) -> Hazard:
	var hazard := Hazard.new()
	hazard.width = patch_width
	hazard._life = life
	hazard.global_position = at
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(patch_width, 14.0)
	shape.shape = rect
	shape.position = Vector2(0, -7)
	hazard.add_child(shape)
	hazard.collision_mask = 6  # the player and enemies
	return hazard


func _ready() -> void:
	add_to_group("danger")
	add_to_group("fires")
	add_to_group("patches")
	# a ragged fire over the patch (the box is in world space)
	_flames = Flames.lay(self,
		Rect2(global_position + Vector2(-width * 0.5, -6.0), Vector2(width, 12.0)),
		int(global_position.x), 18.0, 1.3)
	# (the area that finds bodies holds all of the flames as drawn)
	var drawn := flame_shape().bounds
	var holder: CollisionShape2D = get_child(0)
	var rect := RectangleShape2D.new()
	rect.size = drawn.size
	holder.shape = rect
	holder.position = drawn.get_center() - global_position


func _physics_process(delta: float) -> void:
	_age += delta
	queue_redraw()
	for body in get_overlapping_bodies():
		if (SpellTargets.affects(body) and flame_shape().meets_any(Touching.of(body))
				and HarmClock.due(body, &"embers", FIRE_TICK)):
			SpellTargets.hurt(body, FIRE_DAMAGE, "Fire", false, true, null, false)
	_flames.modulate.a = clampf((_life - _age) / 0.5, 0.0, 1.0)
	if _age >= _life:
		queue_free()


func flame_shape() -> Pieces:
	if _shape == null or _shape_at != global_position:
		_shape = Flames.shape(_flames)
		_shape_at = global_position
	return _shape


## Put out by water or cold.
func quench() -> void:
	queue_free()


func danger_at(point: Vector2) -> bool:
	return flame_shape().would_touch(point)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_life", "width"])


## Scorched ground with a glow of embers under the flames.
func _draw() -> void:
	var fade := clampf((_life - _age) / 0.8, 0.0, 1.0)
	# a charred patch from the particle pack, flattened onto the ground
	var scorch := Fx.tex("scorch_02")
	var across := width * 1.1
	draw_texture_rect(scorch,
		Rect2(Vector2(-across * 0.5, -1.0 - across * 0.09), Vector2(across, across * 0.18)), false,
		Color(0.1, 0.05, 0.03, 0.7 * fade))
	Fx.draw_glow(self, Vector2(0, -3), width * 0.45, Color(1.0, 0.4, 0.1, 0.45 * fade))


## What this fire is to everything else that cares about fire (FireQueries.fire_points): where it
## burns, how hot, how big, and whether it is a shot.
func fire_profile() -> Array:
	return [{"at": global_position, "heat": 1.0, "size": width * 0.5, "shot": false}]
