class_name PlanWays
extends RefCounted

## Small answers about the ways a plan is made of: what a move's cast is, what it throws, what it
## is called, and the view a body had at a moment. None of them keeps anything; they take what they
## need, so they are static.


## The ways a thing that takes it up may be pointed.
static func launch_ways(effect: Dictionary) -> Array[Vector2]:
	var ways: Array[Vector2] = [Vector2.UP]
	if effect["do"] == "throw" and effect.get("way", "") == "stroke":
		for side: float in [1.0, -1.0]:
			for steep: float in MovePlan.THROWS:
				if steep > -90.0:
					ways.append(Vector2.from_angle(deg_to_rad(steep)) * Vector2(side, 1.0))
	# it throws to a side by chance: it reckons on half of what it may, either way, and with the least
	# speed
	if effect.has("aside"):
		ways.clear()
		for side: float in [1.0, -1.0]:
			ways.append(Vector2(side * float(effect["aside"]) * 0.5,
				-float(effect["speed"]) * float(effect["least"])) / float(effect["speed"]))
	return ways

static func id_of(move: Dictionary) -> String:
	return str((move["spell"] as Spell).get_instance_id())

## What a cast is called when it is remembered as one that failed: the spell, about where it was
## cast from, and which way.
static func cast_key(cast: Dictionary) -> String:
	var from := Vector2i((cast["at"] as Vector2) / (MoveMap.TILE * 4.0))
	var way := Vector2i(((cast["way"] as Vector2) * 2.0).round())
	return "%s %d %d %d %d" % [(cast["spell"] as Spell).spell_name, from.x, from.y, way.x, way.y]

static func has_any(some: Array, of: Array) -> bool:
	for one in some:
		if of.has(one):
			return true
	return false

## Where the view was at a moment, from those that were noted (the nearest).
static func view_then(noted: Dictionary, when: float) -> Vector2:
	var best := INF
	var view := Vector2.ZERO
	for at: float in noted:
		if absf(at - when) < best:
			best = absf(at - when)
			view = noted[at]
	return view

## The kind of move a leg is, as recorded (`tools/estimate_moves.py`).
static func move_of(leg: PlanLeg) -> String:
	match leg.kind:
		"walk":
			return "walk"
		"jump", "ride", "undo":
			return leg.kind
	if leg.chancy:
		return "chancy"
	if not leg.holds.is_empty() and leg.holds[0].has("climb"):
		return "climb"
	return "leap" if leg.casts.is_empty() else "fly"


## Whether a ring that mutes casting meets a wizard stood with their feet at a place.
static func muted(feet: Vector2, silences: Array) -> bool:
	if silences.is_empty():
		return false
	var body := SupposedWizard.wizard_at(feet)
	for ring in silences:
		var at: Vector2 = ring if ring is Vector2 else (ring as Sighting).global_position
		if Silence.mutes_from(at, body):
			return true
	return false


## What stamina spent costs a way, in seconds: its price in points over what a second is worth.
static func stamina_seconds(spent: float, price: Callable, per_harm: float) -> float:
	return (float(price.call(spent)) * per_harm if price.is_valid() and spent > 0.0
			else 0.0)

