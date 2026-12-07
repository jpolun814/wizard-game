class_name SkyGoals
extends BrainGoals

## Errands in the sky, where there is no map of ways: the pages it has seen (rising past it), the
## rivals it knows of, and sky it has not looked at, scored as
## errands on the ground are.

var _target := Vector2.INF
var _look := Vector2.INF        # the stretch of sky it is going to look at


func next_point() -> Vector2:
	return _target


func tick() -> void:
	if brain.clock >= _next or brain.travel.goal_lost():
		choose()
	if brain.goal == "page" and is_instance_valid(brain.travel.goal_page):
		_target = brain.travel.goal_page.global_position + Vector2(0.0, -PagePickup.FLOAT)


func choose() -> void:
	_next = brain.clock + EVERY
	brain.explore.note_sights(0.0)
	scored = []
	var here := wizard.global_position
	for pickup: PagePickup in brain.notice.known(&"pages"):
		if (not pickup.gives(wizard.ledger) or (pickup is Mirage and brain.wise_to_mirages)
				or not brain.seen_pages.has(pickup.get_instance_id())):
			continue
		var value := 0.0
		for school: String in pickup.schools():
			value += school_value(school)
		if pickup.schools().is_empty():
			value = _chant_value()
		scored.append({"kind": "page", "page": pickup,
			"rate": _score(value - _risk(pickup.global_position),
			here.distance_to(pickup.global_position) / Wizard.FLY_SPEED, pickup.get_instance_id())})
	for foe: Dictionary in brain.picture.foes:
		var value := fight_value(foe)
		scored.append({"kind": "foe", "at": foe["center"], "foe": (foe["w"] as Wizard).get_instance_id(),
			"rate": _score(value, here.distance_to(foe["feet"]) / Wizard.FLY_SPEED,
			"foe %d" % (foe["w"] as Wizard).get_instance_id())})
	scored.append({"kind": "explore", "rate": explore_rate()})
	var best: Dictionary = scored[0]
	for option: Dictionary in scored:
		if option["rate"] > best["rate"]:
			best = option
	rate = maxf(best["rate"], 0.0)
	brain.goal = best["kind"]
	match best["kind"]:
		"page":
			brain.travel.goal_page = best["page"]
			_target = best["page"].global_position
		"foe":
			_target = best["at"]
		"explore":
			if _look == Vector2.INF or brain.explore.explored.has(brain.explore.square_of(_look)):
				_look = _explore_point()
			_target = _look


## The nearest sky it has not looked at, next to sky it has (frontier-based exploration, as on the
## ground).
func _explore_point() -> Vector2:
	var here := wizard.global_position
	var box := wizard.fly_box
	for round in 2:
		var best := Vector2.INF
		for square in brain.explore.frontier():
			var spot := (Vector2(square) + Vector2(0.5,
				0.5)) * Vector2(BrainExplore.SQUARE) * WizardRoute.TILE
			if box.size != Vector2.ZERO:
				spot = spot.clamp(box.position, box.end)
			if (not brain.explore.explored.has(brain.explore.square_of(spot))
					and here.distance_squared_to(spot) < here.distance_squared_to(best)):
				best = spot
		if best != Vector2.INF:
			return best
		brain.explore.look_afresh()
	return here
