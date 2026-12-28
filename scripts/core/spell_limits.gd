class_name SpellLimits
extends RefCounted

## What the place a wizard is in forbids, as a word on screen and a spell not cast (nothing is paid
## for it): the sky (chapter 19), where there is no ground for a
## spell that works on the ground, and no need of the ones that carry a wizard through the air. The
## arena asks before it takes the cost of a cast (Casting.by),
## and a brain asks before it chooses one. Under water (chapter 20) nothing is refused: a fire spell
## is cast, and goes out in steam (`fizzles`).

## Spells that give the wizard another body, which has to fit where they stand.
const FORMS := {"Wild Shape": FormBody.BEAR, "Golem": FormBody.GOLEM}


## Every spell that cannot be used in the sky (its `sky_limit` data field is set).
static func sky_banned() -> Array[String]:
	var out: Array[String] = []
	for spell_name: String in SpellData.spells:
		if SpellData.spells[spell_name].sky_limit != "":
			out.append(spell_name)
	return out


## The word to show when a wizard cannot cast this spell where it is ("No ground", "No need", "Too
## big"), or "" when it can.
static func refusal(wizard: Wizard, spell: String) -> String:
	if FORMS.has(spell) and not FormBody.fits(wizard, FORMS[spell]):
		return FormBody.TOO_BIG
	var data: Spell = SpellData.spells.get(spell)
	if data != null and data.requires == "no_lodestone" and Lodestone.out(wizard):
		return "Still out"
	if wizard.flying and data != null:
		match data.sky_limit:
			"ground":
				return "No ground"
			"air":
				return "No need"
	return ""


## Water puts fire out: a fire spell cast with the caster's head under water, or placed at a spot
## under water, goes out in steam where it starts. `origin` is
## where a spell that is placed is drawn (leave it out for a spell that leaves the caster).
static func fizzles(wizard: Wizard, spell: String, origin := Vector2.INF) -> bool:
	if not SpellData.spells.has(spell) or SpellData.spells[spell].school != "Fire":
		return false
	var tree := wizard.get_tree()
	if in_water(tree, wizard.global_position + Vector2(0.0, -Wizard.BODY_HEIGHT)):
		return true
	return (origin != Vector2.INF and not Spell.DIRECTIONAL.has(SpellData.spells[spell].targeting)
			and in_water(tree, origin))


## True when a point is under the surface of water (lava is not water, and the air in a wreck is not
## under it: see Pond.wet_at).
static func in_water(tree: SceneTree, point: Vector2) -> bool:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		if not pond.lava and pond.wet_at(point):
			return true
	return false
