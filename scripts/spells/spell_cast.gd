class_name SpellCast
extends RefCounted

## One cast, as it reaches the world: which spell, where it was drawn, which way it points, what the
## stroke measured and who cast it. Every spell's recipe
## (see SpellSpawner) is given one of these.

var arena: Arena
var spell: String
var targeting: String
var origin: Vector2
var aim: float
var info: Dictionary
var caster: Wizard
## what this cast set to work again that was already in the world (it counts as what the cast made)
var kept: Array[Node] = []
## the spell's level for this caster (1 when no ledger says otherwise: see `SpellSpawner.spawn`)
var level := 1


func _init(in_arena: Arena, spell_name: String, how_aimed: String, where: Vector2, angle: float,
	measured: Dictionary, by: Wizard) -> void:
	arena = in_arena
	spell = spell_name
	targeting = how_aimed
	origin = where
	aim = angle
	info = measured
	caster = by


## Where the caster's staff gem was when the cast was made, by the machine that made it: every
## machine starts what comes out of the gem there, not at its own copy of the caster (which is a
## little behind or ahead).
func gem() -> Vector2:
	return info.get("gem", WizardShow.launch_tip(caster))


## Whether it leaves the caster along the stroke (see Spell.DIRECTIONAL).
func is_directional() -> bool:
	return Spell.DIRECTIONAL.has(targeting)


## The line that was drawn, for the spells that follow it.
func line() -> PackedVector2Array:
	return info.get("line", PackedVector2Array())


## The middle of the line that was drawn.
func center() -> Vector2:
	var points := line()
	var out := Vector2.ZERO
	for p in points:
		out += p / points.size()
	return out


## Which way along the ground the stroke points: 1 for right, -1 for left.
func side() -> float:
	return 1.0 if cos(aim) >= 0.0 else -1.0


## Puts what the spell made into the world.
## Adds a node a recipe made for this cast. A node that declares `level` is given the cast's level
## first, so it can read its grown numbers in `_ready` (it is not yet in the tree).
func add(node: Node) -> void:
	if "level" in node:
		node.set("level", level)
	arena.add_child(node)


## A number this spell grows with its level, from its base (see `Spell.grown`).
func grown(key: String, base: float) -> float:
	return SpellData.spells[spell].grown(key, base, level)


## A whole-number count this spell grows with its level (see `Spell.grown_int`).
func grown_int(key: String, base: int) -> int:
	return SpellData.spells[spell].grown_int(key, base, level)
