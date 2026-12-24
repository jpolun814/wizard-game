class_name FireworkRocket
extends Projectile

## Fireworks: a rocket flies from the staff to where the star was drawn and bursts there into a
## shower of sparks (`FireworkSparks`). Rock in its way bursts it where it meets it. It goes past
## bodies: only the burst harms.

const SPEED := 700.0

var target := Vector2.ZERO
var dice: RandomNumberGenerator
var level_spread := 1.0
var _left := 0.0
var _burst := false


func _begin(origin: Vector2, _aim_angle: float) -> void:
	add_to_group("projectiles")
	add_to_group("shots")
	add_to_group("fires")
	add_to_group("danger")
	aim = (target - origin).normalized() if target != origin else Vector2.UP
	_left = origin.distance_to(target)
	_life = 5.0
	var box := RectangleShape2D.new()
	box.size = Vector2(14, 8)
	_add_shape(box)
	rotation = aim.angle()
	var picture := PixelFx.sprite("rocket", 14.0)
	picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	picture.offset = Vector2(-14.0, 0.0)  # its point leads; its fire streams behind
	add_child(picture)
	_trail = Fx.burst(self, Vector2(-30, 0), Color("#fa922c"), 40, 26.0, 0.55, true)
	PixelFx.wear_ember(_trail)
	_trail.one_shot = false
	_trail.explosiveness = 0.0
	_trail.emitting = true
	Sfx.cue("Fireworks", "launch", origin, -3.0)


func damage() -> int:
	return 0


func velocity() -> Vector2:
	return aim * SPEED


func danger_at(point: Vector2) -> bool:
	return point.distance_to(target) < 90.0


func _act(delta: float) -> void:
	rotation = aim.angle()
	var flown := _flying_time(delta)
	var along := (velocity() + _pulled) * flown
	# (in the open sky it rises as any shot does, and bursts that much higher than it was drawn)
	_lift += _sky_gain(delta)
	var rise := Vector2(0.0, -_lift) * flown
	target += rise
	var step := along + rise
	var query := PhysicsRayQueryParameters2D.create(global_position, global_position + step)
	query.collision_mask = 1
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		global_position = hit["position"] - step.normalized() * 4.0
		_explode()
		return
	global_position += step
	_left -= along.length()
	if _left <= 0.0:
		_explode()


## A Barrier or wind turns it, and it flies on to burst a short way along the new heading.
func reflect(direction: Vector2) -> void:
	aim = direction.normalized()
	_left = 220.0
	_age = 0.0
	Fx.burst(get_parent(), global_position, Color("#d9b8ff"), 8, 120.0, 0.3, true)


func _on_hit(_body: Node2D) -> void:
	pass  # rock is met by the ray above


## Water ends it where it is: no burst.
func quench() -> void:
	_burst = true
	_finish()


func flame_points() -> PackedVector2Array:
	return PackedVector2Array([global_position])


## What this fire is to everything else that cares about fire (FireQueries.fire_points): where it
## burns, how hot, how big, and whether it is a shot.
func fire_profile() -> Array:
	return [{"at": global_position, "heat": 1.0, "size": 0.0, "shot": true}]


func _finish() -> void:
	if not _burst:
		_explode()
		return
	super._finish()


func _explode() -> void:
	if _burst:
		return
	_burst = true
	var sparks := FireworkSparks.new()
	sparks.caster = SpellTargets.still_here(caster)
	sparks.spread = level_spread
	sparks.dice = dice
	sparks.position = global_position
	get_parent().add_child(sparks)
	_finish()

