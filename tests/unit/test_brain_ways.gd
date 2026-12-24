extends "res://tests/support/brain_test.gd"

## The ways an AI wizard works out by its spells, and how it goes them.


## A way already worked out, of these legs, to a tile it asks for.
func _worked_out(legs: Array[PlanLeg]) -> Vector2i:
	var from := Vector2i(2, 4)
	var plan := MovePlan.new(_flat(), from, legs[-1].to, {"stamina": 100.0, "most": 100.0})
	var here := PlanPlace.new()
	for leg in legs:
		var place := PlanPlace.new()
		place.leg = leg
		place.parent = here
		here = place
	plan._end = here
	plan.found = true
	plan.finished = true
	_brain.go._planner.plans[legs[-1].to] = {"plan": plan, "from": from,
		"book": _me.ledger.version}
	return legs[-1].to


func _leg(to: int, spent: float, hangs := false) -> PlanLeg:
	var leg := PlanLeg.new()
	leg.kind = "fly"
	leg.to = Vector2i(to, 4)
	leg.spent = spent
	leg.hangs = hangs
	return leg


## Level ground, 48 tiles of it, to stand on at row 4.
func _flat() -> MoveMap:
	var cells := TileGrid.new()
	cells.size = Vector2i(48, 8)
	cells.data = PackedByteArray()
	cells.data.resize(48 * 8)
	for x in 48:
		cells.data[5 * 48 + x] = 1
	return MoveMap.new(cells, 7)


## On the ground it waits for its stamina between casts, so a way that costs more in all than it
## has in hand is still a way (#320).
func test_a_way_dearer_than_its_stamina_is_kept_when_it_can_wait_on_the_ground() -> void:
	_me.stamina = 50.0
	var to := _worked_out([_leg(8, 30.0), _leg(14, 30.0)])
	assert_true(_brain.go.has_thought(to), "two casts of 30 with 50 in hand")
	assert_true(_brain.go._planner.plans.has(to), "it was thrown away")
	_me.max_stamina = 40.0
	_me.stamina = 40.0
	assert_true(_brain.go.has_thought(to), "it can hold enough for each")


func test_a_way_it_could_not_pay_for_is_thought_out_again() -> void:
	_me.stamina = 50.0
	var to := _worked_out([_leg(8, 30.0, true), _leg(14, 30.0)])
	assert_false(_brain.go.has_thought(to), "nothing can be waited for in the air")
	_me.stamina = 60.0
	to = _worked_out([_leg(8, 30.0, true), _leg(14, 30.0)])
	assert_true(_brain.go.has_thought(to), "it has enough for both")
	_me.max_stamina = 25.0
	_me.stamina = 25.0
	to = _worked_out([_leg(8, 30.0)])
	assert_false(_brain.go.has_thought(to), "it can never hold that much")


## It begins a leap with the strength for the stroke it is to draw up there, not only for the leap.
func test_it_waits_for_all_that_a_flight_takes_before_it_begins() -> void:
	_me.stamina = 10.0
	var gust: Spell = SpellData.spells["Gust"]
	var leg := _leg(8, 25.0)
	leg.holds.assign([{"dir": 1.0, "from": 0.0, "leap": true}])
	leg.casts.assign([{"spell": gust, "level": 1, "way": Vector2.RIGHT, "far": 200.0,
		"at": _me.global_position, "when": 0.3}])
	_brain.go._legs.assign([leg])
	_brain.go._stage = "settle"
	_brain.go._settle_cast(leg)
	assert_eq(_brain.go._stage, "settle", "it leapt with 10 for what takes 25")
	_me.stamina = 30.0
	_brain.go._settle_cast(leg)
	assert_eq(_brain.go._stage, "go")


## A launch that leaned over and missed says nothing of the next one: that leans at its own height
## (#328).
func test_a_new_launch_does_not_lean_from_the_ground() -> void:
	var leg := _leg(8, 0.0)
	leg.holds.assign([{"dir": 1.0, "from": 0.5, "rise": 200.0}])
	_brain.go._legs.assign([leg])
	_brain.go._lean_from = 0  # (the one before leaned, and was given up in the air)
	_brain.go.stop()
	_brain.go._legs.assign([leg])
	_brain.go._begin_leg(leg)
	_brain.go._from_y = _me.global_position.y
	assert_false(_brain.go._leans(leg.holds[0]))


## Mud, as a Mudslide leaves it: it does no harm, slows whoever wades in it and holds their feet.
class Mud extends RefCounted:
	var box: Rect2

	func _init(tiles: Rect2i) -> void:
		box = Rect2(Vector2(tiles.position) * MoveMap.TILE, Vector2(tiles.size) * MoveMap.TILE)

	func peril_box() -> Rect2:
		return box

	func peril_at(point: Vector2) -> Dictionary:
		return ({"harm": 0.0, "pace": BodyStates.pace("mired"), "jump": BodyStates.jumps("mired")}
			if box.has_point(point) else {})

	func undone_by() -> Array:
		return []


## A way worked out from a tile to the other side of a pit, by a spell that carries.
func _over_a_pit(map: MoveMap, perils: Array) -> MovePlan:
	var plan := MovePlan.new(map, Vector2i(10, 19), Vector2i(24, 19), {"perils": perils,
		"spells": [SpellData.spells["Shadow Step"]], "stamina": 200.0, "most": 200.0, "second": 1.0,
		"draw": func(_s: Spell) -> float: return 0.3})
	assert_true(plan.work() and plan.found, "there is a way over")
	return plan


## A floor with a pit in it too wide to leap.
func _pit() -> MoveMap:
	var cells := TileGrid.new()
	cells.size = Vector2i(60, 30)
	cells.data = PackedByteArray()
	cells.data.resize(60 * 30)
	for x in 60:
		if x < 12 or x > 22:
			for y in range(20, 30):
				cells.data[y * 60 + x] = 1
	return MoveMap.new(cells, 29)


## The places flights worked out from a tile come to, by a leap.
func _leaps_from(plan: MovePlan, tile: Vector2i) -> Array:
	return plan._best.values().filter(func(place: PlanPlace) -> bool:
		return (place.leg != null and place.parent.tile == tile and place.parent.body == null
			and MoveWorld.leaps(place.leg)))


## Nobody leaps out of what holds the feet, with a spell in hand or without (#326).
func test_no_way_begins_with_a_leap_out_of_mud() -> void:
	var from := Vector2i(10, 19)
	assert_gt(_leaps_from(_over_a_pit(_pit(), []), from).size(), 0, "from dry ground it leaps")
	var plan := _over_a_pit(_pit(), [Mud.new(Rect2i(0, 15, 12, 6))])
	assert_eq(_leaps_from(plan, from).size(), 0, "leaps out of the mud")


## What was worked out in mud is of no use once the mud has gone, and the other way about: the map
## keeps it for every wizard.
func test_flights_worked_out_in_mud_are_not_used_on_dry_ground() -> void:
	var mud := Mud.new(Rect2i(0, 15, 12, 6))
	for first: Array in [[mud], []]:
		var then: Array = [] if first.size() > 0 else [mud]
		var map := _pit()
		_over_a_pit(map, first)
		var used := _over_a_pit(map, then)
		var fresh := _over_a_pit(_pit(), then)
		assert_almost_eq(used.cost(), fresh.cost(), 0.001, "mud first" if first else "dry first")
		assert_eq(used._best.size(), fresh._best.size())
