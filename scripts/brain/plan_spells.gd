class_name PlanSpells
extends RefCounted

## The spells the plan can use, read once from the spells the wizard holds: each kind of move they
## give, what it costs and how long it takes to draw. Filled only by `learn`; read by MovePlan and
## by the cost helpers of MoveQueries. Nothing reassigns these arrays, so they may be shared.

var carries: Array[Dictionary] = []  # the spells that carry the caster
var launches: Array[Dictionary] = []  # the spells that throw the caster up
var stands: Array[Dictionary] = []  # the spells that leave something to stand on and leap from
var rides: Array[Dictionary] = []  # the spells that take it along the top of water
var climbs: Array[Dictionary] = []  # the spells that climb
# the spells that reach somewhere, and the stuff they are made of
var touches: Array[Dictionary] = []
var states: Array[Dictionary] = []  # the spells that leave a state on the body


## What the spells held do to a body, as their data says it.
## `levels` gives each spell's level in the book that casts it (a spell not in it is at level
## 1): what it does, and what it costs, is read at that level (`Spell.parts_at`, `Spell.cost_at`).
func learn(spells: Array, draw: Callable, keep: float, most: float, pace: float,
	levels: Dictionary = {}) -> void:
	for spell: Spell in spells:
		var level := int(levels.get(spell.spell_name, 1))
		var dear := dear_of(spell, level)
		if dear + keep > most:
			continue
		var base := {"spell": spell, "cost": dear, "draw": draw.call(spell), "level": level}
		for part: Dictionary in spell.parts_at(level):
			var lasts: float = part.get("for", INF)
			if not spell.made_of.is_empty() and part["where"] in ["shot", "ray", "spray", "place"]:
				var reach: float = part.get("reach", part.get("long", MovePlan.SIGHT))
				touches.append({"spell": spell, "cost": dear, "draw": base["draw"], "level": level,
					"where": part["where"],
					"reach": reach, "made_of": spell.made_of})
			for one: Dictionary in part["does"]:
				var effect := part.duplicate()
				effect.erase("does")
				effect.merge(one, true)
				var move := base.duplicate()
				move["effect"] = effect
				match String(one["do"]):
					"carry":
						if part["where"] == "self":
							move["ways"] = strokes_read(spell)
							carries.append(move)
					"drive":
						if part["where"] == "self" and one.get("way", "") == "up":
							launches.append(move)
						# (a level drive goes over water or dry ground alike)
						elif part["where"] == "self" and one.get("way", "") == "level":
							rides.append({"spell": spell, "cost": dear, "draw": base["draw"], "level": level,
								"speed": float(one["speed"]), "lasts": lasts, "laid": false,
								"floats": floats(spell, level), "steep": float(one.get("steep", INF)),
								"reads": float(one.get("reads", 0.0)),
								"gentle": float(one.get("gentle", INF)), "drain": float(one.get("drain", 0.0))})
					"solid":
						# a slab from the ground, as the stroke leans: walked up like a ramp
						if spell.targeting == "raised":
							var long: float = one["most"]
							stands.append({"spell": spell, "cost": dear_of_long(spell, long, level),
								"draw": base["draw"], "level": level,
								"after": 0.6, "long": long, "half": float(one["thick"]) * 0.5})
					"floor":
						for ledge: Array in one.get("ledges", []):
							if float(ledge[0]) <= MovePlan.STEP_UP and part.get("needs", "") == "ground":
								stands.append({"spell": spell, "cost": dear, "draw": base["draw"], "level": level,
									"after": float(part.get("after", 0.0)) + 0.2, "ledge": ledge})
						if part["where"] == "place" and part.get("needs", "") == "water":
							rides.append({"spell": spell, "cost": dear, "draw": base["draw"], "level": level,
								"speed": pace,
								"lasts": lasts, "laid": true, "wide": float(one.get("wide", 0.0)), "floats": true,
								"after": float(part.get("after", 0.0))})
					"lift":
						launches.append(move)
					"throw":
						if part["where"] == "place" and part.get("shape", "") != "along" and one.get("way",
							"") in ["up", "stroke"]:
							launches.append(move)  # (what throws ahead of the caster is no way for it to go anywhere)
					"climb":
						climbs.append(move)
					"state":
						if part["where"] == "self" and moves_better(one["state"]):
							move["state"] = one["state"]
							move["lasts"] = lasts
							states.append(move)

## Whether a spell carries a floor over water along with whoever casts it.
static func floats(spell: Spell, level := 1) -> bool:
	for part: Dictionary in spell.parts_at(level):
		for one: Dictionary in part["does"]:
			if one["do"] == "floor" and part["where"] == "with" and one.get("over", "") == "water":
				return true
	return false

## The price of a spell drawn so long.
static func dear_of_long(spell: Spell, long: float, level := 1) -> float:
	return spell.cost_at({"line": PackedVector2Array([Vector2.ZERO, Vector2(long, 0.0)]),
		"length": long, "reach": long}, level)

## The price of a spell drawn at its ordinary size.
static func dear_of(spell: Spell, level := 1) -> float:
	return spell.cost_at({"radius": spell.size_unit, "length": SpellData.step_max,
		"line": PackedVector2Array([Vector2.ZERO, Vector2(spell.size_unit, 0.0)])}, level)

static func moves_better(state: String) -> bool:
	var does: Dictionary = BodyStates.TABLE.get(state, {})
	return does.get("pace", 1.0) > 1.0 or does.has("fall") or does.has("air_jump") or does.has("proof")

## The ways a stroke may be drawn so that it is still read as this spell.
static func strokes_read(spell: Spell) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var options: Dictionary = SpellData.bindings()[spell.buttons]
	for side: float in [1.0, -1.0]:
		for steep: float in MovePlan.STEEPS:
			var way := Vector2.from_angle(deg_to_rad(steep)) * Vector2(side, 1.0)
			if spell.gesture != "flick" or StrokeReader.straight_means(options, way, Vector2.ZERO,
				Vector2.ZERO) == "flick":
				out.append(way)
	return out
