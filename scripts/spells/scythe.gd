class_name Scythe
extends Node2D

## Scythe: one wide swing of a great blade on its shaft, held at the staff's gem: it comes from
## raised behind the caster, over and down in front. It cuts whoever the blade meets, as it comes to
## them, each once, hard, and drives them back a little.
## A wall or the ground between the caster and a body shelters that body. It is over in an instant.

const HARM := 45
const KNOCK := 260.0
const LIFE := 0.4
# a shaft, left, and a curved blade hooking down at its end, right; it is held by the left end, and
# the blade leads the swing (pixel art made for the game, tools/make_scythe.py)
const BLADE: Texture2D = preload("res://art/fx/scythe.png")
# where its top-left is from the hand: the shaft runs 60 rows down the picture
const HANDLE := Vector2(0.0, -60.0)
const SHAFT := 6.0    # rows: the thinnest of the picture
const SWING := 0.22   # seconds the blade takes to come round
const RAISED := -2.3  # where it starts, raised behind the caster (radians, turned to the right)
const TURN := 2.75    # and how far it turns, forward and down

var caster: Wizard
var facing := 0.0  # the side it was drawn; 0 for one drawn on the caster, who then swings as turned
var level := 1  # the spell's level when cast (SpellCast.add sets it)
# where the handle is held, in the world: said with the cast (SpellCast.start)
var hand := Vector2.INF
var harm := HARM  # grown with the level in _ready
var _age := 0.0
var _cut: Array[int] = []    # whom the blade has cut, each once
var _middle := Vector2.ZERO  # the caster's middle as it was swung: what shelter is judged from
var _picture: Node2D         # the scythe as it is shown, turned about its handle
var _path: ConvexPolygonShape2D  # round all the swing passes through, from the hand
## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self


## The shape of the scythe, turned to the right or (-1) to the left, round its handle.
static func shape(way: float) -> Drawn:
	return Drawn.of([BLADE], HANDLE, way)


## How far round it is, this long into the swing: an even sweep, so the whole arc is seen.
static func angle(seconds: float) -> float:
	return Tween.interpolate_value(RAISED, TURN, clampf(seconds, 0.0, SWING), SWING,
		Tween.TRANS_SINE, Tween.EASE_IN_OUT)


## Where it lies when it has turned this far, held at `hand`.
static func lie(hand: Vector2, way: float, turned: float) -> Transform2D:
	return Transform2D(turned * way, hand)


func _ready() -> void:
	harm = roundi(Spell.grown_for("Scythe", "harm", HARM, level))
	add_to_group("danger")
	if is_instance_valid(caster):
		if facing == 0.0:
			facing = WizardStance.turned(caster)
		_middle = caster.center()
	if not hand.is_finite():  # (one made with no cast to say it: the gem as it is here)
		hand = (WizardStance.launch_tip(caster, facing) if is_instance_valid(caster)
				else global_position)
	global_position = hand
	if not is_instance_valid(caster):
		_middle = hand
	_path = _round_the_swing()
	var blood: Color = SpellData.SCHOOL_COLORS["Blood"]
	_show_swing()
	Fx.burst(get_parent(), hand + Vector2(facing * shape(facing).radius() * 0.7, 0.0), blood, 12,
		180.0, 0.4, true)
	Sfx.cue("Scythe", "swing", global_position)


## Cuts whoever the blade comes to as it turns through one tick, stands in the open to the caster
## and has not been cut, and drives them back.
func _sweep(from: float, to: float) -> void:
	var blade := shape(facing)
	var reach := blade.radius()
	var near: Dictionary = {}  # body -> its hitbox
	for body: Node2D in SpellTargets.all(get_tree()):
		if body == caster or body.get_instance_id() in _cut:
			continue
		var hitbox := Touching.of(body)
		if hand.distance_to(hand.clamp(hitbox.bounds.position, hitbox.bounds.end)) <= reach:
			near[body] = hitbox
	# between two places it is asked, no part of it moves farther than its shaft is thick
	var turn := angle(to) - angle(from)
	var steps := maxi(1, ceili(absf(turn) * reach / SHAFT))
	for k in steps + 1:
		var at := lie(hand, facing, angle(from) + turn * k / steps)
		for body: Node2D in near.keys():
			if not blade.meets(near[body], at) or _sheltered(SpellTargets.center_of(body)):
				continue
			near.erase(body)
			_cut.append(body.get_instance_id())
			_hurt(body)


func _hurt(body: Node2D) -> void:
	SpellTargets.hurt(body, harm, "Blood", false, false, self)
	var push := Vector2(facing * KNOCK, -60.0)
	if body is Mob:  # (not the group: a mob the blow has just beaten has left it)
		body.knock_back(push)
	else:
		body.push(push)


func _sheltered(point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(_middle, point)
	query.collision_mask = 1  # ground and stone
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## One convex shape round every place the blade is in, from the hand. (It turns through less than
## half a circle, so this is close to what it passes through.)
func _round_the_swing() -> ConvexPolygonShape2D:
	var points := PackedVector2Array()
	for k in 33:
		var at := lie(Vector2.ZERO, facing, angle(SWING * k / 32.0))
		for outline in shape(facing).outlines:
			points.append_array(at * outline)
	var out := ConvexPolygonShape2D.new()
	out.set_point_cloud(points)
	return out


## The scythe itself, held by the end of its handle.
func _show_swing() -> void:
	_picture = Node2D.new()
	_picture.scale.x = facing
	# raised behind the caster: a mirror does not turn the swing round by itself, so the angles are
	# mirrored too
	_picture.rotation = angle(0.0) * facing
	_picture.z_index = 6
	add_child(_picture)
	var blade := Sprite2D.new()
	blade.texture = BLADE
	blade.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# it is made of light, not iron: the colors of the art are only its shape
	blade.material = Fx.additive()
	blade.modulate = Color(1.0, 0.4, 0.55, 0.9)
	blade.offset = HANDLE
	blade.centered = false
	_picture.add_child(blade)


## The blade turns on the tick, and cuts as it turns; then it fades.
func _physics_process(delta: float) -> void:
	var was := _age
	_age += delta
	_picture.rotation = angle(_age) * facing
	_picture.modulate.a = 1.0 - clampf((_age - SWING) / 0.15, 0.0, 1.0)
	if was < SWING:
		_sweep(was, _age)
	if _age >= LIFE:
		queue_free()


func danger_at(point: Vector2) -> bool:
	return _age < SWING and SupposedWizard.would_touch(_path, Transform2D(0.0, hand), point)
