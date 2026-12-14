class_name HuntersMark
extends Node

## Hunter's Mark: the scent of the nearest other wizard. An arrow at the edge of the screen points
## to them (see EdgeArrows, which looks for
## everything in the "hunts" group) while the scent lasts, and follows whoever is nearest as they
## move. Only the one who cast it sees it.

const SECONDS := 20.0

var level := 1  # the spell's level when cast (SpellCast.add sets it)
var seconds := SECONDS  # grown with the level in _ready
var caster: Wizard
var target: Wizard  # whoever is nearest now
var _age := 0.0


## The nearest living wizard to a point, other than the one given, or null when nobody else is left.
static func nearest_other(tree: SceneTree, point: Vector2, not_this: Wizard) -> Wizard:
	# a faded wizard is found only by the one who hexed it
	var in_sight := (SpellTargets.wizards(tree).filter(func(wizard: Wizard) -> bool:
			return wizard != not_this and WizardStatus.is_seen_by(wizard, not_this)))
	return SpellTargets.nearest_to(in_sight, point) as Wizard


## What the arrow shows and no more: who it points at and the way to them (a unit vector). An AI
## wizard that has caught the scent is given this, as a person is given the arrow; it is never given
## where they stand. Empty when nobody is left to point at.
static func arrow(tree: SceneTree, caster: Wizard) -> Dictionary:
	var other := nearest_other(tree, caster.center(), caster)
	if other == null:
		return {}
	var way := other.center() - caster.center()
	return {"wizard": other, "way": way.normalized() if way.length() > 0.0 else Vector2.RIGHT}


func _ready() -> void:
	seconds = Spell.grown_for("Hunter's Mark", "seconds", SECONDS, level)
	add_to_group("hunts")
	_follow()


func _process(delta: float) -> void:
	_age += delta
	_follow()
	if _age >= seconds or not is_instance_valid(caster) or caster.dead:
		queue_free()


func _follow() -> void:
	target = nearest_other(get_tree(), caster.center(), caster) if is_instance_valid(caster) else null
