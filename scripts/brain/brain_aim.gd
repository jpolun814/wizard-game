class_name BrainAim
extends RefCounted

## Where what an AI wizard casts will start, and so the way, the distance and the fall from there to
## a point. It asks the game (`SpellCast.start_of`, by `Spell.leaves`) with its own staff as it is
## turned now, and lets be in the way only those it knows of. A spell that leaves the middle of the
## body is reckoned from there.


static func start(brain: WizardBrain, spell: Spell, point: Vector2) -> Vector2:
	var wizard := brain.wizard
	if spell.leaves == "body":
		return wizard.center()
	var others := _known(brain)
	# (where it starts may turn on the way it is pointed: asked again with the way from there)
	var from := SpellCast.start_ahead(spell, wizard, (point - wizard.center()).angle(), others)
	if spell.leaves == "gem" and spell.targeting != "cone":
		return from  # (the gem is where it is, whichever way the shot goes)
	return SpellCast.start_ahead(spell, wizard, (point - from).angle(), others)


## The way to point it so that it comes to `point`: for what falls as it flies, as far above the
## point as it will have fallen on getting there.
static func way(brain: WizardBrain, spell: Spell, point: Vector2) -> Vector2:
	var from := start(brain, spell, point)
	var does := spell.strikes_at(brain.wizard.ledger.level(spell.spell_name))
	var speed: float = does.get("speed", 0.0)
	var fall: float = does.get("fall", 0.0)
	if fall > 0.0 and speed > 0.0:
		var flight := from.distance_to(point) / speed
		point.y -= 0.5 * fall * flight * flight
	return point - from


## How far it has to go to a rival or a creature (its row of the picture).
static func distance(brain: WizardBrain, spell: Spell, foe: Dictionary) -> float:
	if spell.leaves == "body":
		return foe["dist"]
	return start(brain, spell, foe["center"]).distance_to(foe["center"])


static func _known(brain: WizardBrain) -> Array:
	var out := []
	for foe: Dictionary in brain.picture.foes:
		if foe["seen"]:
			out.append(foe["center"])
	for mob: Dictionary in brain.picture.mobs:
		out.append(mob["center"])
	return out
