class_name Vacuum
extends Node2D

## Vacuum: the air is drawn out of someone's lungs, drawn over them. They hold their breath, so they
## cannot chant, and the few seconds of air they
## have run down; when it is gone they suffocate. It lets go when the caster casts anything else or
## is hurt. A glassy bubble closes round the head, and the breath meter shows over it.
## Like every spell it has no side: whoever is under the sign is smothered, the caster too if they
## drew it over themselves.

const REACH := 90.0   # how close to the middle of the sign someone must be to be caught
# seconds it can last at most, in case word of the caster being hurt never comes
const LONGEST := 14.0

var target: Wizard  # set by the arena, which finds who is under the sign
var caster: Wizard
var level := 1  # the spell's level when cast (SpellCast.add sets it)
var _age := 0.0
var _bubble: Sprite2D
## Whoever is closest to a point, if they are near enough to be under the sign. Only wizards
## breathe.
static func nearest_under(tree: SceneTree, point: Vector2) -> Wizard:
	return SpellTargets.nearest_to(SpellTargets.wizards(tree), point, REACH) as Wizard


## Lets go of everyone this wizard has smothered: they have cast something else.
static func release(tree: SceneTree, by: Wizard) -> void:
	for vacuum: Vacuum in tree.get_nodes_in_group("vacuums"):
		if vacuum.caster == by:
			vacuum.queue_free()



func _ready() -> void:
	add_to_group("vacuums")
	var rate := Spell.grown_for("Vacuum", "harm", Lungs.DROWN_RATE, level)
	z_index = 9
	target.lungs.smother(true, rate)
	if caster != null:
		caster.damaged.connect(_on_caster_hurt)
	_bubble = Sprite2D.new()
	_bubble.texture = Fx.tex("circle_01")
	_bubble.scale = Vector2.ONE * (56.0 / Fx.TEX_SIZE)
	_bubble.modulate = Color(0.75, 0.92, 1.0, 0.9)
	add_child(_bubble)
	Sfx.cue("Vacuum", "dark_whoosh", global_position, -8.0)


func _on_caster_hurt(_amount: int) -> void:
	queue_free()


func _physics_process(delta: float) -> void:
	_age += delta
	if not is_instance_valid(target) or target.dead or _age >= LONGEST:
		queue_free()
		return
	global_position = target.center() + Vector2(0.0, -20.0)
	# the bubble draws in and out with the failing breath
	_bubble.scale = Vector2.ONE * ((54.0 + sin(_age * 7.0) * 3.0) / Fx.TEX_SIZE)


func _exit_tree() -> void:
	if is_instance_valid(target) and not _another_holds():
		target.lungs.smother(false)


## Whether another bubble is still on the same head.
func _another_holds() -> bool:
	for vacuum: Vacuum in get_tree().get_nodes_in_group("vacuums"):
		if vacuum != self and vacuum.target == target:
			return true
	return false


## What one who comes in late is told of it (see StandingCasts).
func standing() -> PackedStringArray:
	return PackedStringArray(["_age"])
