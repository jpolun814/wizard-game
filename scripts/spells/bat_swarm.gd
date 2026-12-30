class_name BatSwarm
extends Node2D

## Bat Swarm: a swarm of bats that flies straight the way it was cast until it meets a wall or the
## edge of the map. It passes through everyone and bites whoever is inside it. Only rock stops it:
## it is no shot, so a Barrier cannot turn it (but a wearer's Barrier keeps its bites off them),
## wind does not move it and light and fire do not scatter it.

const SPEED := 170.0
# how far to each side of the swarm's middle a bat has its place
const HALF := Vector2(46.0, 24.0)
const WOBBLE := Vector2(4.0, 6.0)  # and how far it beats about that place
const BITE := 4.0
const EVERY := 0.5
const COUNT := 9
const ART := preload("res://art/fx/bat.png")
const ART_FRAMES := 4
const FLAP := 12.0

# a bat's shape: the hull round its picture, all its beats together, facing right and left (made
# when first asked for)
static var _hulls: Array[ConvexPolygonShape2D] = []

var caster: Wizard
var level := 1
var aim := 0.0
var _v := Vector2.ZERO
var _age := 0.0
var _clear := false
var _bitten := {}         # body -> the age it may be bitten again
var _bats: Array = []     # {offset, phase, flap}
var _bite := BITE


func _ready() -> void:
	_bite = Spell.grown_for("Bat Swarm", "damage", BITE * 2.0, level) * EVERY
	_v = Vector2.from_angle(aim) * SPEED
	add_to_group("danger")
	add_to_group("lasting")
	z_index = 5
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# (where each bat flies is where it bites, so it is thrown from the cast's own dice and every
	# machine of a match has the same swarm)
	var dice := Dice.at(self).branch()
	for k in COUNT:
		_bats.append({
			"offset": Vector2(dice.randf_range(-HALF.x, HALF.x), dice.randf_range(-HALF.y, HALF.y)),
			"phase": dice.randf() * TAU,
			"flap": dice.randi() % ART_FRAMES,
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
	var reach := _reach()
	if not _clear and is_instance_valid(caster) and not Touching.of(caster).meets_box(reach):
		_clear = true
	var bats := _shapes()
	for body: Node2D in SpellTargets.all(get_tree()):
		var hitbox := Touching.of(body)
		if (body == caster and not _clear) or not hitbox.meets_box(reach) or not bats.meets_any(hitbox):
			continue
		if body.is_in_group("wizards") and WizardStatus.has_shield(body as Wizard):
			continue
		if _age < float(_bitten.get(body, 0.0)):
			continue
		_bitten[body] = _age + EVERY
		SpellTargets.hurt(body, roundi(_bite), "Shadow", false, false, self)
		if (SpellTargets.decides() and SpellTargets.affects(body)
				and Hemorrhage.on(get_tree(), body) == null):
			var wound := Hemorrhage.new()
			wound.name = "Hemorrhage_bat_%s_%d" % [body.name, int(_age * 100.0)]
			wound.target = body
			wound.level = level
			wound.set_multiplayer_authority(body.get_multiplayer_authority())
			wound.position = SpellTargets.center_of(body)
			wound.delay_first_tick()
			get_parent().add_child(wound)
		Sfx.cue("Bat Swarm", "bite", SpellTargets.center_of(body), -8.0)


## One cast is one source of harm (see Wizard.take_damage).
func hit_source() -> Object:
	return self


func danger_at(point: Vector2) -> bool:
	# (where it is, and where it will be in half a second)
	return (SupposedWizard.would_touch_box(_reach(), point)
		or SupposedWizard.would_touch_box(Rect2(_reach().position + _v * 0.5, _reach().size), point))


## Everywhere a bat of the swarm can be, in the world.
func _reach() -> Rect2:
	var half := HALF + WOBBLE + _size() * 0.5
	return Rect2(global_position - half, half * 2.0)


## Every bat's shape where it is drawn now.
func _shapes() -> Pieces:
	var out := Pieces.new()
	var hull := BatSwarm.shape(_v.x < 0.0)
	for k in _bats.size():
		out.add(hull, Transform2D(0.0, global_position + _bat_at(k) - _size() * 0.5))
	return out


## Where bat `k` is from the swarm's middle: the middle of its picture.
func _bat_at(k: int) -> Vector2:
	var bat: Dictionary = _bats[k]
	return (bat["offset"] + Vector2(sin(_age * 5.0 + bat["phase"]) * WOBBLE.x,
		sin(_age * 7.0 + bat["phase"]) * WOBBLE.y)).round()


static func _size() -> Vector2:
	return Vector2(ART.get_width() / ART_FRAMES, ART.get_height())


## A bat's shape, from the top-left corner of its picture.
static func shape(left: bool) -> ConvexPolygonShape2D:
	if _hulls.is_empty():
		var image := ART.get_image()
		var size := Vector2i(_size())
		var frames: Array[Rect2i] = []
		for f in ART_FRAMES:
			frames.append(Rect2i(Vector2i(f * size.x, 0), size))
		for mirrored: bool in [false, true]:
			_hulls.append(Drawn.hull(image, frames, mirrored))
	return _hulls[int(left)]


func _scatter() -> void:
	Fx.burst(get_parent(), global_position, Color(0.3, 0.2, 0.4), 14, 120.0, 0.5, false)
	queue_free()


func end() -> void:
	_scatter()


func _draw() -> void:
	var size := _size()
	var flip := -1.0 if _v.x < 0.0 else 1.0
	for k in _bats.size():
		var frame := int(_age * FLAP + _bats[k]["flap"]) % ART_FRAMES
		draw_set_transform(_bat_at(k), 0.0, Vector2(flip, 1.0))
		draw_texture_rect_region(ART, Rect2(-size * 0.5, size), Rect2(frame * size.x, 0, size.x, size.y))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age", "_clear", "_v"])
