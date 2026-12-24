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
