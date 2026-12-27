class_name BrainAim
extends RefCounted

## Where what an AI wizard casts will start, and so the way, the distance and the fall from there to
## a point. It asks the game (`SpellCast.start_ahead`) with its own staff, the body turned as the
## cast will turn it, and lets be in the way only those it knows of. A spell that leaves the middle
## of the body is reckoned from there.


static func start(brain: WizardBrain, spell: Spell, point: Vector2) -> Vector2:
	return solve(brain, spell, point)["from"]


## How far from the middle of `who`'s body, and which way, a spell of theirs starts when it goes to
## the side `way` (1 or -1): its reach is measured from there. Nothing for one that leaves the body.
static func lead(spell: Spell, who: Wizard, way: float) -> Vector2:
	return lead_of(spell.leaves, who, way)


## The same, of whatever leaves from there ("body", "mouth" or the gem of what they hold).
static func lead_of(leaves: String, who: Wizard, way: float) -> Vector2:
	if leaves == "body":
		return Vector2.ZERO
	var from := (WizardStance.mouth(who, way) if leaves == "mouth"
		else WizardStance.thrust_tip(who, way) if WizardShow.shifted(who)
		else WizardStance.launch_tip(who, way))
	# (from a wizard's middle whatever form they are in: a bear and a golem cast nothing, so this is
	# of the wizard they change back to, and no form, seen or not, moves it)
	return from - (who.global_position + WizardShow.center_offset())


## The way to point it so that it comes to `point`: for what falls as it flies, as far above the
## point as it will have fallen on getting there.
static func way(brain: WizardBrain, spell: Spell, point: Vector2) -> Vector2:
	return solve(brain, spell, point)["way"]


## How a cast at `point` is made: "from", where it will start; "way", which way to point it; "side",
## the side of the body its stroke has to end on (0: it does not matter); and "holds", whether it
## can be pointed there at all, the cast that way starting where the way was reckoned from. The side
## of the body moves the start, and the pen picks the side (see `SpellCast.turns_to`): the mark's
## side is tried first, then the other.
static func solve(brain: WizardBrain, spell: Spell, point: Vector2) -> Dictionary:
	var wizard := brain.wizard
	if spell.leaves == "body":
		return _solved(brain, spell, wizard.center(), point, 0.0, true)
	var others := _known(brain)
	var across := point - wizard.center()
	if not SpellCast.turns_by_aim(spell.targeting):
		return _solved(brain, spell,
			SpellCast.start_ahead(spell, wizard, across.angle(), others, point), point, 0.0, true)
	var mark := signf(across.x) if across.x != 0.0 else WizardStance.turned(wizard)
	if spell.leaves == "low":
		# (what rolls along the ground takes only the side from the way, seen from the body: a mark may
		# be nearer than where it starts)
		var put := SpellCast.start_ahead(spell, wizard, Vector2(mark, 0.0).angle(), others, point,
			wizard.global_position + Vector2(mark * Wizard.BODY_HEIGHT, 0.0))
		var toward := Vector2(mark * maxf(absf(point.x - put.x), 1.0), point.y - put.y)
		return {"from": put, "way": toward, "side": mark, "holds": true}
	var out := {}
	for side: float in [mark, -mark]:
		var pen := wizard.global_position + Vector2(side * Wizard.BODY_HEIGHT, 0.0)
		var from := SpellCast.start_ahead(spell, wizard, Vector2(side, 0.0).angle(), others, point, pen)
		# (what is thrust out of the staff moves a little with the way it is pointed: asked twice)
		for _pass in 2:
			var toward := _pointed(brain, spell, from, point)
			from = SpellCast.start_ahead(spell, wizard, toward.angle(), others, point, pen)
		var real := SpellCast.start_ahead(spell, wizard,
			_pointed(brain, spell, from, point).angle(), others, point, pen)
		out = _solved(brain, spell, from, point, side, real.distance_to(from) < SpellCast.THRUST)
		if out["holds"]:
			break
	return out


## A stroke for a cast at `point`, moved across where it must be so that it ends on the side of the
## body the cast was reckoned from. (Its shape, and so what it is read as, is the same.)
static func ending_beside(brain: WizardBrain, spell: Spell, point: Vector2,
	stroke: PackedVector2Array) -> PackedVector2Array:
	var wizard := brain.wizard
	var side: float = solve(brain, spell, point)["side"]
	if (side == 0.0 or stroke.is_empty()
			or WizardStance.pen_side(wizard, stroke[stroke.size() - 1]) == side):
		return stroke
	var shift := WizardStance.launch_tip(wizard, side).x - stroke[stroke.size() - 1].x
	return BrainShapes.put(stroke, Vector2(shift, 0.0))


static func _solved(brain: WizardBrain, spell: Spell, from: Vector2, point: Vector2, side: float,
	holding: bool) -> Dictionary:
	return {"from": from, "way": _pointed(brain, spell, from, point), "side": side, "holds": holding}


## From `from` to `point`, over it by as much as what flies will have fallen on the way.
static func _pointed(brain: WizardBrain, spell: Spell, from: Vector2, point: Vector2) -> Vector2:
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
