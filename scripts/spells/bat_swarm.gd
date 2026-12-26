class_name BatSwarm
extends Node2D

## Bat Swarm: a swarm of bats that flies straight the way it was cast until it meets a wall or the
## edge of the map. It passes through everyone and bites whoever is inside it. Only rock stops it:
## it is no shot, so a Barrier cannot turn it (but a wearer's Barrier keeps its bites off them),
## wind does not move it and light and fire do not scatter it.

const SPEED := 170.0
const HALF := Vector2(46.0, 24.0)  # the swarm's box, to each side of its middle: its hitbox
const BITE := 4.0
const EVERY := 0.5
const COUNT := 9
const ART := preload("res://art/fx/bat.png")
const ART_FRAMES := 4
const FLAP := 12.0

var caster: Wizard
var level := 1
var aim := 0.0
var _v := Vector2.ZERO
var _age := 0.0
var _clear := false
var _bitten := {}         # body -> the age it may be bitten again
var _bats: Array = []     # {offset, phase, flap}
var _bite := BITE
var _box := RectangleShape2D.new()


func _ready() -> void:
	_bite = Spell.grown_for("Bat Swarm", "damage", BITE * 2.0, level) * EVERY
	_v = Vector2.from_angle(aim) * SPEED
	_box.size = HALF * 2.0
	add_to_group("danger")
	add_to_group("lasting")
	z_index = 5
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for k in COUNT:
		_bats.append({
			"offset": Vector2(Dice.looks.randf_range(-HALF.x, HALF.x),
				Dice.looks.randf_range(-HALF.y, HALF.y)),
			"phase": Dice.looks.randf() * TAU,
			"flap": Dice.looks.randi() % ART_FRAMES,
		})
	Sfx.cue("Bat Swarm", "release", global_position, -3.0)


func _physics_process(delta: float) -> void:
	_age += delta
	var step := _v * delta
	if _hits_rock(step):
		_scatter()
		return
	position += step
	var arena := get_parent() as Arena
	if arena != null and arena.gen != null:
		if (global_position.x < arena.gen.left_edge() or global_position.x > arena.gen.right_edge()
				or absf(global_position.y) > 100000.0):
			_scatter()
			return
	if _age > 120.0:  # out in the open sky there is no edge to meet
		queue_free()
		return
	_gnaw()
	queue_redraw()


func _hits_rock(step: Vector2) -> bool:
	var lead := _v.normalized() * HALF.x * 0.6
	var query := PhysicsRayQueryParameters2D.create(global_position, global_position + lead + step)
	query.collision_mask = 1
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _gnaw() -> void:
	if not _clear and is_instance_valid(caster) and not Touching.touches(_box, global_transform,
			caster):
		_clear = true
	for body in Touching.touched(get_tree(), _box, global_transform):
		if body == caster and not _clear:
			continue
		if body.is_in_group("wizards") and WizardStatus.has_shield(body as Wizard):
			continue
		if _age < float(_bitten.get(body, 0.0)):
			continue
		_bitten[body] = _age + EVERY
		SpellTargets.hurt(body, roundi(_bite), "Shadow", false, false, self)
		Sfx.cue("Bat Swarm", "bite", SpellTargets.center_of(body), -8.0)


## One cast is one source of harm (see Wizard.take_damage).
func hit_source() -> Object:
	return self


func danger_at(point: Vector2) -> bool:
	# (where it is, and where it will be in half a second)
	return (Touching.would_touch(_box, global_transform, point)
		or Touching.would_touch(_box, global_transform.translated(_v * 0.5), point))


func _scatter() -> void:
	Fx.burst(get_parent(), global_position, Color(0.3, 0.2, 0.4), 14, 120.0, 0.5, false)
	queue_free()


func end() -> void:
	_scatter()


func _draw() -> void:
	var size := Vector2(ART.get_width() / float(ART_FRAMES), ART.get_height())
	var flip := -1.0 if _v.x < 0.0 else 1.0
	for bat in _bats:
		var frame := int(_age * FLAP + bat["flap"]) % ART_FRAMES
		var at: Vector2 = bat["offset"] + Vector2(sin(_age * 5.0 + bat["phase"]) * 4.0,
			sin(_age * 7.0 + bat["phase"]) * 6.0)
		at = at.round()
		draw_set_transform(at, 0.0, Vector2(flip, 1.0))
		draw_texture_rect_region(ART, Rect2(-size * 0.5, size), Rect2(frame * size.x, 0, size.x, size.y))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_clear", "_v"])
