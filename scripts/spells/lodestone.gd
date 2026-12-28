class_name Lodestone
extends Projectile

## Lodestone: a magnetic rock thrown out about half a screen and pulled back to whoever threw it.
## It passes through bodies and strikes each once on the way out and once on the way back. Rock
## stops it both ways: blocked on the way home it hangs where it is until the way to the caster is
## clear (or they walk up and take it), and after `STUCK` seconds of that it crumbles. A wizard has
## one at a time (see `SpellLimits.refusal`).

const SPEED := 620.0       # pixels a second going out
const HOME := 700.0        # and the most it comes back at
const PULL := 2600.0       # how quickly the magnet turns it for home, pixels a second a second
const REACH := 420.0       # about half a screen
const HARM := 12.0
const STUCK := 10.0        # seconds it waits behind rock before it gives up
const CATCH := 26.0        # this near the caster's middle it is caught
const RADIUS := 7.0         # its picture is 14 px across, and so is its hitbox
const ART := preload("res://art/fx/lodestone.png")

var harm := HARM  # grown with the level in _begin

var _v := Vector2.ZERO
var _returning := false
var _waiting := 0.0
var _flown := 0.0
var _struck := {}                # body -> true, for the leg in hand
var _leg := RefCounted.new()     # what a blow of this leg counts as having come from
var _picture: Sprite2D
var _turned_at := -1.0
var _circle := CircleShape2D.new()  # its hitbox


## Whether a wizard has one out, so that no other can be thrown.
static func out(wizard: Wizard) -> bool:
	for stone: Lodestone in wizard.get_tree().get_nodes_in_group("lodestones"):
		if stone.caster == wizard and not stone.is_queued_for_deletion():
			return true
	return false


func _begin(origin: Vector2, aim_angle: float) -> void:
	harm = grown("damage", HARM)
	aim = Vector2.from_angle(aim_angle)
	_v = aim * SPEED
	_life = 1.0e9  # it ends by being caught, or crumbling
	for group in ["projectiles", "shots", "danger", "lodestones"]:
		add_to_group(group)
	_circle.radius = RADIUS
	_add_shape(_circle)
	_picture = Sprite2D.new()
	_picture.texture = ART
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_picture)
	Sfx.cue("Lodestone", "whoosh", origin, -4.0)


func damage() -> int:
	return roundi(harm)


func velocity() -> Vector2:
	return _v


## Which way it is moving: on the way home that is not the way it was thrown.
func heading() -> Vector2:
	return _v.normalized()


func hit_source() -> Object:
	return _leg


## A Barrier or a wind knocks it off course; the magnet brings it back.
func reflect(direction: Vector2) -> void:
	if _turned_at >= 0.0 and _age - _turned_at < 0.3:
		return
	_turned_at = _age
	_v = direction.normalized() * HOME * 0.8
	_turn_for_home()
	Fx.burst(get_parent(), global_position, Color("#d9b8ff"), 8, 120.0, 0.3, true)
	Sfx.cue("Lodestone", "turned", global_position, -4.0)


func deflected() -> void:
	reflect(-_v if _v != Vector2.ZERO else Vector2.UP)


## On its way home it is its caster's to catch: it does them no harm.
func can_hit(body: Node2D) -> bool:
	return body != caster or (_clear and not _returning)


func danger_at(point: Vector2) -> bool:
	return SupposedWizard.would_touch(_circle, global_transform, point)


func _turn_for_home() -> void:
	if not _returning:
		_returning = true
		_struck.clear()
		_leg = RefCounted.new()


func _act(delta: float) -> void:
	if not is_instance_valid(caster) or (caster as Wizard).dead:
		_crumble()
		return
	# A pull is taken into the stone's own speed, which the magnet then works on: kept apart, as a
	# short-lived shot keeps it, it would only add up, and carry the stone off for good.
	_v += _pulled
	_pulled = Vector2.ZERO
	_v.y -= _sky_gain(delta)  # (into the velocity too, or it could never come back down)
	var home: Vector2 = (caster as Wizard).center()
	if (not _clear and _age >= CLEAR_CHECK_AFTER
			and not Touching.touches(_circle, global_transform, caster)):
		_clear = true
	if _returning and global_position.distance_to(home) <= CATCH:
		Sfx.cue("Lodestone", "catch", global_position, -6.0)
		queue_free()
		return
	if _returning:
		_fly_home(home, delta)
	else:
		_fly_out(delta)
	_picture.rotation = 0.0 if _waiting > 0.0 else _age * 8.0
	_strike()


func _fly_out(delta: float) -> void:
	var step := _v * _flying_time(delta)
	_flown += step.length()
	var hit := _rock_between(global_position, global_position + step)
	if hit != Vector2.INF:
		global_position = hit - step.normalized() * 6.0
		_v = Vector2.ZERO
		_turn_for_home()
		return
	global_position += step
	if _flown >= REACH:
		_turn_for_home()


func _fly_home(home: Vector2, delta: float) -> void:
	var flown := _flying_time(delta)
	_v = _v.move_toward((home - global_position).normalized() * HOME, PULL * flown)
	var step := _v * flown
	var hit := _rock_between(global_position, global_position + step + step.normalized() * 6.0)
	if hit == Vector2.INF:
		global_position += step
		# (the count starts again once nothing stands between it and its caster)
		if _rock_between(global_position, home) == Vector2.INF:
			_waiting = 0.0
		return
	# against rock: it hangs there, pulling, until the way is open or it gives up
	global_position = hit - step.normalized() * 6.0
	_v = Vector2.ZERO
	_waiting += delta
	if _waiting >= STUCK:
		_crumble()


## Where rock lies between two points, or INF when there is none.
func _rock_between(from: Vector2, to: Vector2) -> Vector2:
	var query := PhysicsRayQueryParameters2D.create(from, to)
	query.collision_mask = 1
	var found := get_world_2d().direct_space_state.intersect_ray(query)
	return found["position"] if not found.is_empty() else Vector2.INF


## Every body it is passing through now, once a leg.
func _strike() -> void:
	for body in SpellTargets.all(get_tree()):
		if _struck.has(body) or not can_hit(body):
			continue
		# (it moves about 10 px a tick, less than its own width: asked where it is, it misses no one)
		if not Touching.touches(_circle, global_transform, body):
			continue
		var middle := SpellTargets.center_of(body)
		_struck[body] = true
		if Elements.shield_turns(self, body):
			return
		SpellTargets.hurt(body, damage(), "Earth", true, false, self)
		Fx.burst(get_parent(), middle, Color("#a89270"), 6, 90.0, 0.3, false)
		Sfx.cue("Lodestone", "hit", middle, -5.0)


func _crumble() -> void:
	Fx.burst(get_parent(), global_position, Color("#8a8f9c"), 12, 110.0, 0.5, false)
	Sfx.cue("Lodestone", "crumble", global_position, -6.0)
	queue_free()


func _on_hit(_body: Node2D) -> void:
	pass  # rock is met by the rays above, and bodies by _strike
