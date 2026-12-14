class_name GreatOak
extends FloraSpell

## Great Oak: a tree grows where the trunk was drawn. Its branches are ledges you can jump onto; its
## trunk is only a picture, so
## anyone can walk through it. Fire, Earthquake and Stonefall bring it down. It creaks and
## leans first, then falls, and everything under it when it lands is crushed: you, and anyone else.

const SIZE := 2.0  # the oak is this many times the size of its picture
# 416 x 468; its trunk's base is a little left of the middle
const TREE := preload("res://art/props/great_oak_big.png")
const HEALTH := 220.0
const BURN_DAMAGE := 75.0  # per second, while it burns
const CREAK_SECONDS := 1.3
const FALL_SECONDS := 0.9
const CRUSH_DAMAGE := 35
const HEIGHT := 234.0 * SIZE
const WIDTH := 44.0 * SIZE  # how wide the falling trunk crushes

## The ledges, as [height above the base, left edge, right edge], each one under a branch of the
## drawing.
static var ledge_list: Array = Motion.of("Great Oak", "floor")["ledges"]
static var grow_seconds := Motion.number("Great Oak", "floor", "after")
# the cast's own (Dice.branch), given by whoever makes it, so that it is the same on every machine
var dice: RandomNumberGenerator
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var crush := CRUSH_DAMAGE  # grown with the level in _ready
var _health := HEALTH
var _state := "growing"  # growing, standing, creaking, falling, fallen
var _t := 0.0
var _lean := 1.0  # which way it falls: 1 to the right, -1 to the left
var _statics: Array[StaticBody2D] = []
var _crushed := {}  # bodies the falling trunk has already hit
var _picture: Node2D
## Whose sounds it makes (see FloraSpell).
func spell_owner() -> String:
	return "Great Oak"




func _ready() -> void:
	crush = roundi(Spell.grown_for("Great Oak", "crush", CRUSH_DAMAGE, level))
	add_to_group("oaks")
	burn_seconds = 3.0
	add_to_group("breakables")
	add_to_group("danger")
	global_position = SpellTargets.surface_over(get_world_2d(), global_position)
	_picture = Node2D.new()
	_picture.z_index = -1
	add_child(_picture)
	var trunk := Sprite2D.new()
	# it grows in the colors of the world it is cast in
	var themed := (
		"res://art/props/great_oak_big_%s.png" % ArenaGen.of(self).biome_name_at(global_position.x)
	)
	trunk.texture = load(themed) if ResourceLoader.exists(themed) else TREE
	trunk.position = Vector2(12.0 * SIZE, -HEIGHT * 0.5)
	_picture.add_child(trunk)
	scale = Vector2(1.0, 0.05)
	var grow := create_tween()
	grow.tween_property(self, "scale:y", 1.0,
		grow_seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	grow.tween_callback(_stand)
	Sfx.cue("Great Oak", "rustle", global_position)  # a rustle of leaves
	Sfx.cue("Great Oak", "rumble", global_position, -4.0)
	Fx.debris(get_parent(), global_position, Color("#7a6a3a"), 12, 220.0)
	GameCamera.shake_scene(get_tree(), 0.3)


## The top of each ledge, as a rectangle in the world, once the tree has grown: where a wizard can
## stand.
func ledge_tops() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if _state != "standing":
		return out
	for ledge in ledge_list:
		out.append(Rect2(global_position.x + ledge[1], global_position.y - ledge[0], ledge[2] - ledge[1],
			10.0))
	return out


## The tree has grown: now its ledges are solid.
func _stand() -> void:
	_state = "standing"
	var ledges := StaticBody2D.new()
	ledges.collision_layer = 16  # a one-way platform: jump up through it, land on top
	ledges.collision_mask = 0
	for ledge in ledge_list:
		var plank := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(ledge[2] - ledge[1], 10.0)
		plank.shape = rect
		plank.position = Vector2((ledge[1] + ledge[2]) * 0.5, -ledge[0] + 5.0)
		plank.one_way_collision = true
		plank.one_way_collision_margin = 6.0
		ledges.add_child(plank)
	add_child(ledges)
	_statics.append(ledges)


func _physics_process(delta: float) -> void:
	_t += delta
	match _state:
		"standing":
			if is_burning():
				_health -= BURN_DAMAGE * delta
				if _health <= 0.0:
					_topple(1.0 if dice.randf() < 0.5 else -1.0)
			_burn(delta,
				Rect2(global_position + Vector2(-60.0 * SIZE, -HEIGHT), Vector2(150.0 * SIZE, HEIGHT)))
		"creaking":
			var sway := sin(_t * 18.0) * 0.015 + _lean * 0.07 * (_t / CREAK_SECONDS)
			rotation = sway
			if fmod(_t, 0.35) < delta:
				Sfx.cue("Great Oak", "rocks", global_position, -8.0)
				Fx.debris(get_parent(), global_position + Vector2(0, -4), Color("#7a6a3a"), 3, 90.0)
			if _t >= CREAK_SECONDS:
				_state = "falling"
				_t = 0.0
		"falling":
			var progress := clampf(_t / FALL_SECONDS, 0.0, 1.0)
			rotation = _lean * lerpf(0.07, PI * 0.5, progress * progress)
			_crush()
			if progress >= 1.0:
				_land()
		"fallen":
			modulate.a = clampf((4.0 - _t) / 1.0, 0.0, 1.0)
			if _t >= 4.0:
				queue_free()


## A blow near the tree (a quake, a falling boulder) wears it down. True when the blow reached it.
func take_blow_near(point: Vector2, damage: float) -> bool:
	if (_state != "standing" or absf(point.x - global_position.x) > 48.0 * SIZE
			or point.y < global_position.y - HEIGHT or point.y > global_position.y + 24.0):
		return false
	_health -= damage
	Fx.debris(get_parent(), point, Color("#7a6a3a"), 6, 140.0)
	Sfx.cue("Great Oak", "rocks", global_position, -4.0)
	if _health <= 0.0:
		_topple(signf(global_position.x - point.x) if point.x != global_position.x else 1.0)
	return true


## The tree is done for. It leans and creaks first, which is the warning, and then it falls away
## from the blow.
func _topple(lean: float) -> void:
	if _state == "creaking" or _state == "falling" or _state == "fallen":
		return
	_lean = lean
	_state = "creaking"
	_t = 0.0
	for body in _statics:
		body.queue_free()
	_statics.clear()


## The falling trunk crushes whoever it passes through, each once.
func _crush() -> void:
	for body in SpellTargets.all(get_tree()):
		if _crushed.has(body):
			continue
		var local := to_local(SpellTargets.center_of(body))
		if local.y <= 20.0 and local.y >= -HEIGHT and absf(local.x) <= WIDTH:
			_crushed[body] = true
			SpellTargets.hurt(body, crush, "Flora", false, false, self)
			if body is Mob:
				# (asked of the kind of thing it is: an enemy the fall just killed has left its group)
				body.knock_back(Vector2(_lean * 360.0, -120.0))
			else:
				body.push(Vector2(_lean * 360.0, 0.0))


func _land() -> void:
	_state = "fallen"
	_t = 0.0
	rotation = _lean * PI * 0.5
	remove_from_group("danger")
	GameCamera.shake_scene(get_tree(), 0.6)
	Sfx.cue("Great Oak", "rumble", global_position)
	Fx.debris(get_parent(), global_position + Vector2(_lean * HEIGHT * 0.9, -6), Color("#7a6a3a"), 18,
		260.0)
	Fx.smoke(get_parent(), global_position + Vector2(_lean * HEIGHT * 0.9, -6),
		Color(0.45, 0.4, 0.3, 0.5), 6, 34.0, 40.0)


## Burning down means falling, not vanishing: a tree that has burned through topples.
func _burned_down() -> void:
	_topple(1.0 if dice.randf() < 0.5 else -1.0)


## The fall's path is dangerous from the moment it starts to creak.
func danger_at(point: Vector2) -> bool:
	if _state == "creaking" or _state == "falling":
		var reach := _lean * (point.x - global_position.x)
		return (reach > -WIDTH and reach < HEIGHT and point.y > global_position.y - HEIGHT
				and point.y < global_position.y + 10.0)
	return false


## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self
