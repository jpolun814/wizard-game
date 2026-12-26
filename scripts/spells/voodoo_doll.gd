class_name VoodooDoll
extends Node2D

## Voodoo Doll: a doll of one wizard or creature, held in the caster's hand. While it is held the
## caster's punch goes into the doll and lands on the one it is of, wherever they are. A punch is a
## real hit. It has no time limit: it ends when the caster casts another spell, when either of them
## dies, or with the world. A wizard it is of sees an arrow to the caster and a doll in their
## bubbles.

const PICK_REACH := 70.0
const ART := preload("res://art/fx/voodoo_doll.png")

var caster: Wizard
var target: Node2D
var _picture: Sprite2D
var _jolt := 0.0


## The body a doll drawn here would be of: the nearest wizard or creature the caster can see.
static func pick(tree: SceneTree, by: Wizard, origin: Vector2) -> Node2D:
	var can: Array = SpellTargets.all(tree).filter(func(body: Node2D) -> bool:
		if body == by or SpellTargets.sight_blocked(tree, by.center(),
				SpellTargets.center_of(body), by):
			return false
		return not (body is Wizard) or WizardStatus.is_seen_by(body as Wizard, by))
	return SpellTargets.nearest_to(can, origin, PICK_REACH)


## The one a cast was said to be of: a wizard by its name, or else the creature standing where the
## caster's machine saw it.
static func named(arena: Arena, wizard_name: String, at: Vector2) -> Node2D:
	if wizard_name != "":
		return arena.get_node_or_null(NodePath(wizard_name)) as Node2D
	if at == Vector2.INF:
		return null
	var creatures := arena.get_tree().get_nodes_in_group("mobs")
	return SpellTargets.nearest_to(creatures, at, PICK_REACH)


## The doll this wizard holds, if any.
static func held_by(tree: SceneTree, wizard: Wizard) -> VoodooDoll:
	for doll: VoodooDoll in tree.get_nodes_in_group("stand_ins"):
		if doll.caster == wizard and doll.is_live():
			return doll
	return null


## Whether anyone holds a doll of this body.
static func of(tree: SceneTree, body: Node) -> Array[VoodooDoll]:
	var out: Array[VoodooDoll] = []
	for doll: VoodooDoll in tree.get_nodes_in_group("stand_ins"):
		if doll.target == body and doll.is_live():
			out.append(doll)
	return out


## The caster lets go of their doll: they have cast something else.
static func release(tree: SceneTree, wizard: Wizard) -> void:
	for doll: VoodooDoll in tree.get_nodes_in_group("stand_ins"):
		if doll.caster == wizard:
			doll.queue_free()


func _ready() -> void:
	add_to_group("stand_ins")
	add_to_group("held_up")
	add_to_group("lasting")
	z_index = 4
	_picture = Sprite2D.new()
	_picture.texture = ART
	_picture.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_picture)
	var pointer := Pointer.new()
	pointer.target = caster
	add_child(pointer)
	if is_instance_valid(target) and target.is_in_group("player"):
		pointer.add_to_group("dolls_of_me")
	Sfx.cue("Voodoo Doll", "bind", caster.center(), -3.0)
	if is_instance_valid(target):
		Fx.burst(get_parent(), SpellTargets.center_of(target), SpellData.SCHOOL_COLORS["Blood"], 14,
			90.0, 0.5, true)


func is_live() -> bool:
	return (not is_queued_for_deletion() and SpellTargets.affects(caster)
			and SpellTargets.affects(target))


## Whose spell it is: what casting another would end.
func holder() -> Wizard:
	return caster


func ends_on_move() -> bool:
	return false


## The body punches go to instead of whoever is in front.
func punched() -> Node2D:
	return target


## A punch has gone into it.
func jolt() -> void:
	_jolt = 0.18
	Sfx.cue("Voodoo Doll", "stab", global_position, -5.0)


func end() -> void:
	queue_free()


func _process(delta: float) -> void:
	if not is_live():
		queue_free()
		return
	_jolt = maxf(_jolt - delta, 0.0)
	var side := caster.facing if caster.facing != 0.0 else 1.0
	global_position = caster.center() + Vector2(side * 15.0, 4.0)
	_picture.flip_h = side < 0.0
	_picture.offset = Vector2(shake_offset(), 0.0)
	visible = caster.visible and not caster.golem.on


## A shake that lasts as long as the last punch is felt.
func shake_offset() -> float:
	return 0.0 if _jolt <= 0.0 else (2.0 if int(_jolt * 60.0) % 2 == 0 else -2.0)


## What the arrow at the edge of the screen points to (see EdgeArrows): the one holding a doll of
## the wizard of the person at this machine.
class Pointer extends Node:
	var target: Node2D


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray([])
