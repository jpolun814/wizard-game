class_name WasBrainGates
extends RefCounted

## What is left of the old brain's gate handling now that nothing has gates (issue #94): the walk
## back from a place it would look from, cover from a sentinel, and which spell strikes brambles or
## a creature.

const WALK_BACK_MOST := 300  # tiles looked over for a walk back from where it would go to look
# the spells that strike down brambles, a creature or a giant, as the spell data said when this copy
# was made
const CLEARS := {"brambles": ["Fire Breath", "Firewall", "Ignite"],
	"creature": ["Fire Breath", "Frostbolt", "Ignite", "Spark", "Stonefall"],
	"giant": ["Faint"]}

var brain: WasWizardBrain
var wizard: Wizard


func _init(owner: WasWizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## The spells that can do a job, in the order to try them: the cheapest first (`WasSpellFacts.cheapest_first`), or as they are listed for a seat that has `nb_ways` off.
func _ordered(names: Array) -> Array:
	return names if WasBrainProfile.off("nb_ways") else WasSpellFacts.cheapest_first(names)


## Whether there is a walk from one tile back to another.
func walks_back(from: Vector2i, to: Vector2i) -> bool:
	var ground := wizard.nav.ground()
	var open: Array[Vector2i] = [from]
	var met := {from: true}
	while not open.is_empty() and met.size() < WALK_BACK_MOST:
		var at: Vector2i = open.pop_front()
		if at == to:
			return true
		for next in ground.steps(at):
			if not met.has(next):
				met[next] = true
				open.append(next)
	return false


## Draws what keeps a sentinel from hitting it: smoke over the statue, or a Barrier, or a Decoy. The name of the spell, or "" when it can do none.
func cover(post: Node2D, many := false) -> String:
	var names: Array = _ordered(_covering())
	if many:  # (a screen over one shooter does nothing against the rest: a shield goes with the wizard)
		var shields := names.filter(func(n: String) -> bool: return SpellData.spells[n].covers == "shield")
		names = shields + names.filter(func(n: String) -> bool: return not shields.has(n))
	for spell_name: String in names:
		var spell: Spell = SpellData.spells[spell_name]
		if not brain.knows(spell_name) or wizard.stamina < spell.cost:
			continue
		var around: Vector2 = wizard.center()
		var shape := GestureTemplates.preview_points(spell.gesture)
		match spell.covers:
			"screen":
				brain.hand.begin_cast(spell_name, WasBrainStrokes.offset(shape, post.center() + Vector2(0, -25.0), 0.9), WasWizardBrain.QUICK_DRAW)
			"shield":
				brain.hand.begin_cast(spell_name, WasBrainStrokes.offset(shape, around, 0.8), WasWizardBrain.QUICK_DRAW)
			"lure":
				brain.hand.begin_cast(spell_name, WasBrainStrokes.offset(shape, around + Vector2(-40.0 * signf(post.center().x - around.x), 0.0), 0.7), WasWizardBrain.QUICK_DRAW)
		return spell_name
	return ""


## The spell it will strike this kind of creature with: one it knows and can pay for, or "".
func clearing_spell(kind: String) -> String:
	for spell_name: String in _ordered(CLEARS[kind]):
		if brain.knows(spell_name) and wizard.stamina >= SpellData.spells[spell_name].cost:
			return spell_name
	return ""


## The spells that keep a watcher's shots off.
func _covering() -> Array:
	return SpellData.spells.keys().filter(
		func(n: String) -> bool: return SpellData.spells[n].covers != "")
