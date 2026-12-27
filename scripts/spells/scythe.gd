class_name Scythe
extends Node2D

## Scythe: one wide swing in front of the caster, a half circle of reach. It cuts whoever is inside
## it, hard, and drives them back a little.
## A wall or the ground between the caster and a body shelters that body. It is over in an instant.

const RADIUS := 170.0
const HARM := 45
const KNOCK := 260.0
const LIFE := 0.4
# a shaft, left, and a curved blade hooking down at its end, right; it is held by the left end, and
# the blade leads the swing (pixel art made for the game, tools/make_scythe.py)
const BLADE: Texture2D = preload("res://art/fx/scythe.png")
const ARC_STEPS := 24  # the straight stretches the half circle is made of

# the half circle of the swing, to the right of its middle; turned about for the left
static var _arc: ConvexPolygonShape2D

var caster: Wizard
var facing := 0.0  # the side it was drawn; 0 for one drawn on the caster, who then swings as turned
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var harm := HARM  # grown with the level in _ready
var _age := 0.0
## This spell is one cast, and so one source of harm: it cannot hit the same wizard again for a
## moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return self




func _ready() -> void:
	harm = roundi(Spell.grown_for("Scythe", "harm", HARM, level))
	add_to_group("danger")
	if is_instance_valid(caster):
		if facing == 0.0:
			facing = WizardStance.turned(caster)
		global_position = caster.center()
	var blood: Color = SpellData.SCHOOL_COLORS["Blood"]
	_show_swing()
	Fx.burst(get_parent(), global_position + Vector2(facing * RADIUS * 0.7, 0.0), blood, 12, 180.0,
		0.4, true)
	Sfx.cue("Scythe", "swing", global_position)
	_swing()


## Hurts whoever stands in the half circle in front and in the open to the caster, and drives them
## back.
func _swing() -> void:
	for body in Touching.touched(get_tree(), _half_circle(), _lie()):
		if body == caster:
			continue
		if _sheltered(SpellTargets.center_of(body)):
			continue
		SpellTargets.hurt(body, harm, "Blood", false, false, self)
		var push := Vector2(facing * KNOCK, -60.0)
		if body is Mob:  # (not the group: a mob the blow has just beaten has left it)
			body.knock_back(push)
		else:
			body.push(push)


static func _half_circle() -> ConvexPolygonShape2D:
	if _arc == null:
		var points := PackedVector2Array()
		for k in ARC_STEPS + 1:
			points.append(Vector2.from_angle(PI * (float(k) / ARC_STEPS - 0.5)) * RADIUS)
		_arc = ConvexPolygonShape2D.new()
		_arc.points = points
	return _arc


## Where the half circle lies: in front of the caster, whichever way that is.
func _lie() -> Transform2D:
	return Transform2D(0.0 if facing > 0.0 else PI, global_position)


func _sheltered(point: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(global_position, point)
	query.collision_mask = 1  # ground and stone
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## The scythe itself, held by the end of its handle and swung from raised behind the caster down and
## forward through the half circle, with a pale
## streak of the blade's path behind it.
func _show_swing() -> void:
	var holder := Node2D.new()
	# the staff's gem is where the scythe's handle is taken up
	holder.position = (WizardStance.launch_tip(caster, facing)
		- global_position) if is_instance_valid(caster) else Vector2(facing * 10.0, -6.0)
	holder.scale.x = facing
	# raised behind the caster: a mirror does not turn the swing round by itself, so the angles are
	# mirrored too
	holder.rotation = -2.3 * facing
	holder.z_index = 6
	add_child(holder)
	var blade := Sprite2D.new()
	blade.texture = BLADE
	blade.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# it is made of light, not iron: the colors of the art are only its shape
	blade.material = Fx.additive()
	blade.modulate = Color(1.0, 0.4, 0.55, 0.9)
	# held by the end of its shaft, which runs 60 rows down the picture
	blade.offset = Vector2(0.0, -60.0)
	blade.centered = false
	holder.add_child(blade)
	var tween := holder.create_tween()
	# an even sweep, so the whole arc is seen
	tween.tween_property(holder, "rotation", 0.45 * facing,
		0.22).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tween.tween_property(holder, "modulate:a", 0.0, 0.15)



func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= LIFE:
		queue_free()


func danger_at(point: Vector2) -> bool:
	return _age < LIFE and Touching.would_touch(_half_circle(), _lie(), point)
