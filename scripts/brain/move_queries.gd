class_name MoveQueries
extends RefCounted

## What MoveDo answers from the brain's own knowledge and the ground, without any of its plans:
## whether a place is known and whether it harms, where a wizard can stand, how long a spell takes
## to draw, and what a way costs (the legs of it are given). They are kept apart so that MoveDo
## holds only plans.


## Whether it has seen the place.
static func knows(brain: WizardBrain, point: Vector2) -> bool:
	return (brain.explore.seen.has(brain.explore.square_of(point))
		or brain.wizard.eyes.rect().has_point(point))

## Whether what lies on a tile harms whoever stands there.
static func harms(brain: WizardBrain, tile: Vector2i) -> bool:
	return brain.travel.harms_at(MoveMap.feet(tile) + Vector2(0.0, -10.0))

## The place to stand nearest a point, within reach of it.
static func stand_near(brain: WizardBrain, point: Vector2, within: int) -> Vector2i:
	if not brain.wizard.nav.has_ground():
		return WorldNav.NONE
	var ground := brain.wizard.nav.ground()
	var tile := Vector2i(floori(point.x / MoveMap.TILE), floori((point.y - 4.0) / MoveMap.TILE))
	var best := WorldNav.NONE
	for dx in range(-within, within + 1):
		for dy in range(-within, within + 1):
			var there := tile + Vector2i(dx, dy)
			if (ground.can_stand(there)
					and (best == WorldNav.NONE
					or Vector2(there - tile).length_squared() < Vector2(best - tile).length_squared())):
				best = there
	return best

static func draw_time(brain: WizardBrain, spell: Spell) -> float:
	if spell.spell_name.begins_with(MoveDo.CHANT):
		return brain.chant.typing_time(spell.spell_name.trim_prefix(MoveDo.CHANT)) + BrainChant.STOPPING
	var stroke := BrainStrokes.quickest_stroke(spell.spell_name)
	stroke = stroke * minf(brain.slow, 1.0) if stroke > 0.0 else BrainStrokes.untimed_stroke()
	return stroke + chord(spell)

## The time between the buttons of a chord going down, as measured (the middle of the range
## BrainHand draws it from).
static func chord(spell: Spell) -> float:
	return ((BrainHand.CHORD_GAP_MIN + BrainHand.CHORD_GAP_MAX) * 0.5
			if spell.buttons & (spell.buttons - 1) != 0 else 0.0)

## The seconds the way it has found takes.
static func seconds_of_way(legs: Array[PlanLeg]) -> float:
	var total := 0.0
	for leg in legs:
		total += leg.seconds
	return total

## What the way it has found takes: the stamina its casts cost (what is paid in maximum stamina is
## counted by max_of_way).
static func stamina_of_way(legs: Array[PlanLeg]) -> float:
	var total := 0.0
	for leg in legs:
		total += leg.spent
		for cast: Dictionary in leg.casts:
			if (cast["spell"] as Spell).pays_max():
				total -= PlanSpells.dear_of(cast["spell"], int(cast["level"]))
	return maxf(total, 0.0)

## The maximum stamina the way's casts take.
static func max_of_way(legs: Array[PlanLeg]) -> float:
	var total := 0.0
	for leg in legs:
		for cast: Dictionary in leg.casts:
			if (cast["spell"] as Spell).pays_max():
				total += PlanSpells.dear_of(cast["spell"], int(cast["level"]))
	return total


## The spells the wizard holds, as the planner may use them: its own spells and the chants it knows.
static func spells_held(brain: WizardBrain) -> Array[Spell]:
	var spells: Array[Spell] = []
	if WizardShow.shifted(brain.wizard):
		return spells  # (it holds them, and cannot draw them)
	for spell: Spell in SpellData.spells.values():
		if not spell.parts.is_empty() and brain.wizard.ledger.knows_spell(spell.spell_name):
			spells.append(spell)
	for id: String in RitualInput.RITUALS:
		if RitualInput.RITUALS[id].has("parts") and brain.wizard.ledger.knows_chant(id):
			spells.append(MoveWorld.said(brain.wizard, id))
	return spells

## Whether it holds any spell that moves it, or makes or unmakes what is in its way: whether a way
## by its spells is worth a thought.
static func can_go_by_spells(brain: WizardBrain) -> bool:
	if brain.wizard.nav == null:  # a room with no map of ways: there is nothing to work a way out over
		return false
	# (the whole kit is built, not just its spells: building it notes the rings it knows of as seen
	# (BrainNotice.known), and the AI's memory depends on that, so this must not be cut down)
	for spell: Spell in MoveWorld.kit(brain.go)["spells"]:
		for part: Dictionary in spell.parts_at(brain.wizard.ledger.level(spell.spell_name)):
			for one: Dictionary in part["does"]:
				if ((one["do"] in MoveDo.GOES_BY and part["where"] != "target")
						or (one["do"] == "state" and part["where"] == "self"
						and BodyStates.TABLE[one["state"]].has("proof"))):
					return true
	return false


## Whether any of these areas lies on the way it is going.
static func crossed_by(brain: WizardBrain, boxes: Array) -> bool:
	var points: Array[Vector2] = []
	for leg in brain.go.way_ahead():
		points.append(MoveMap.feet(leg.to))
	for k in brain.route.remaining() + 1:
		var tile: Vector2i = brain.route.ahead(k)
		if tile != WorldNav.NONE:
			points.append(MoveMap.feet(tile))
	var from := brain.wizard.global_position
	for to in points:
		for box: Rect2 in boxes:
			var wide := box.grow(FormBody.half_width(FormBody.of(brain.wizard)))
			var corners := PackedVector2Array([wide.position, Vector2(wide.end.x, wide.position.y), wide.end,
				Vector2(wide.position.x, wide.end.y)])
			if (wide.has_point(to)
					or range(4).any(func(k: int) -> bool: return Geometry2D.segment_intersects_segment(from, to,
					corners[k], corners[(k + 1) % 4]) != null)):
				return true
		from = to
	return false
