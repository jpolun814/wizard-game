class_name SpellEffect
extends Area2D

## A spell's effect in the world. Each kind of effect has its own script that extends this one:
## Projectile, Firewall,
## Icicle, Blizzard, PushZone, Gust, StoneWall and SparkStrike. This base holds what they share: who
## cast it, how
## long it lasts, and hurting what stands inside it (see SpellTargets).

var spell := ""
var caster: Node  # who cast it; a few shots pass their caster by at first (see Projectile)
# the spell's level when cast: set before `setup` (see `SpellCast.level`)
var level := 1
# what a cast made of several nodes hits as, set by the recipe that makes them; none for a cast that
# is one node
var cast_source: Object
# per target, the fraction of a hit still owed: kept for the effect's life (see WholeHits)
var owed := {}
var _age := 0.0
var _life := 1.0
var _tick := 0.0


## A number this effect grows with the spell's level (see `Spell.grown`). Read it in `_begin`, after
## `setup` has named the spell.
func grown(key: String, base: float) -> float:
	# (an effect made with no spell's name, such as a storm's bolt, has nothing to grow: its base)
	if not SpellData.spells.has(spell):
		return base
	return SpellData.spells[spell].grown(key, base, level)


## Places the effect where it was cast, facing the way it was drawn, and starts it.
func setup(spell_name: String, origin: Vector2, aim_angle: float) -> void:
	spell = spell_name
	global_position = origin
	collision_mask = 7  # terrain, enemies and the player
	_begin(origin, aim_angle)


## Starts the effect: each kind sets its life, its shape and its look here.
func _begin(_origin: Vector2, _aim_angle: float) -> void:
	pass


func _physics_process(delta: float) -> void:
	_age += delta
	queue_redraw()
	_act(delta)
	if _age >= _life and not is_queued_for_deletion():
		_finish()


## What the effect does each physics frame.
func _act(_delta: float) -> void:
	pass


## Ends the effect now, as when something puts it out: each kind ends in its own way.
func end() -> void:
	_finish()


## How the effect ends when its life is up.
func _finish() -> void:
	queue_free()


## How much of its life the effect has left, from 1 when cast down to 0.
func _fade() -> float:
	return clampf(1.0 - _age / _life, 0.0, 1.0)


func _add_shape(shape: Shape2D, at := Vector2.ZERO) -> void:
	var holder := CollisionShape2D.new()
	holder.shape = shape
	holder.position = at
	add_child(holder)


## One blow to everything standing in it.
func _damage_overlapping(amount: float) -> void:
	for body in get_overlapping_bodies():
		_blow(body, amount)


## Harm that goes on, asked every tick: it bites each body as it gets in and again each `every`
## seconds it stays. The count is the cast's (`HarmClock.due_from`), and only a body it can harm
## is counted or owed anything.
func _harm_overlapping(amount: float, every: float) -> void:
	for body in get_overlapping_bodies():
		if SpellTargets.affects(body) and HarmClock.due_from(hit_source(), body, every):
			_blow(body, amount)


func _blow(body: Node2D, amount: float) -> void:
	var whole := WholeHits.take(owed, body, amount)
	if whole > 0:
		SpellTargets.hurt(body, whole, _school(), false, false, self)


## The school this spell belongs to, which decides what enemies resist or are weak to.
func _school() -> String:
	return SpellData.spells[spell].school if SpellData.spells.has(spell) else "Fire"


## One cast is one source of harm, however many nodes it is made of: it cannot hit the same wizard
## again for a moment, and another spell can (see Wizard.take_damage).
func hit_source() -> Object:
	return cast_source if cast_source != null else self


## True when a point is in this spell's harm. The AI wizards use it to step out of danger.
func danger_at(_point: Vector2) -> bool:
	return false
