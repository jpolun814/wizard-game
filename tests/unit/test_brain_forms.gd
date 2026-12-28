extends "res://tests/support/form_test.gd"

## The AI's sums take its own bear and golem for the bodies they are (#455) when it judges whether
## it is clear of harm.

## A thing in the way, as the planner is told of one.
class Peril extends Node2D:
	var box: Rect2

	func _init(where: Rect2) -> void:
		box = where

	func peril_box() -> Rect2:
		return box

	func peril_at(point: Vector2) -> Dictionary:
		return {"harm": 10.0, "pace": 1.0} if box.has_point(point) else {}

	func undone_by() -> Array:
		return []


func after_each() -> void:
	for group: String in ["danger", "perils"]:
		for node: Node in _lab.get_tree().get_nodes_in_group(group):
			if node is Hazard:
				node.free()
	super.after_each()


## Embers on the ground so far to a side of it, so much over the floor, and looked at.
func _embers(off: float, up := 0.0) -> void:
	Hazard.place(_lab, _me.global_position + Vector2(off, -up), 20.0, 60.0)
	await wait_physics_frames(2)
	_me.eyes.snap()
	_brain.notice.look()


func _harm_at_its_feet() -> float:
	_brain.notice._forget()
	return _brain.threat.hazard_at(_me.global_position)


func test_a_bear_and_a_golem_are_not_clear_of_what_their_side_is_in() -> void:
	for side: float in [-1.0, 1.0]:
		await _embers(side * 40.0)
		assert_eq(_harm_at_its_feet(), 0.0, "a wizard is clear of it")
		for form: String in ["bear", "golem"]:
			_take(_me, form)
			assert_gt(_harm_at_its_feet(), 0.0, "%s, side %d" % [form, side])
			_me.get(form).call("end")
		for node: Node in _lab.get_tree().get_nodes_in_group("danger"):
			if node is Hazard:
				node.free()
		_brain.notice._forget()


func test_and_are_clear_of_what_they_do_not_reach() -> void:
	await _embers(85.0)
	for form: String in ["bear", "golem"]:
		_take(_me, form)
		assert_eq(_harm_at_its_feet(), 0.0, form)
		_me.get(form).call("end")


func test_a_golem_is_not_clear_of_what_is_over_a_wizards_head() -> void:
	await _embers(0.0, 92.0)
	assert_eq(_harm_at_its_feet(), 0.0, "a wizard is under it")
	_take(_me, "golem")
	assert_gt(_harm_at_its_feet(), 0.0)


func test_its_change_of_form_within_a_tick_is_not_answered_from_before_it() -> void:
	await _embers(40.0)
	assert_eq(_harm_at_its_feet(), 0.0)
	_me.bear.begin()
	assert_gt(_brain.threat.hazard_at(_me.global_position), 0.0)


func test_the_planner_gives_its_form_room_past_what_is_in_the_way() -> void:
	var tile := Vector2i(10, 10)
	var feet := MoveMap.feet(tile)
	var aside: Peril = autofree(Peril.new(Rect2(feet + Vector2(40.0, -20.0), Vector2(10.0, 20.0))))
	for form: String in ["", "bear", "golem"]:
		var peril := PlanPerils.new([])
		peril.body = form
		peril.bear_in_mind([aside], tile, tile + Vector2i(4, 0))
		assert_eq(peril.on(tile).size(), 0 if form == "" else 1, "'%s'" % form)


func test_it_does_not_walk_a_bear_or_a_golem_past_what_its_side_would_meet() -> void:
	var here := _me.global_position
	var aside := Peril.new(Rect2(here + Vector2(30.0, -20.0), Vector2(24.0, 20.0)))
	aside.add_to_group("perils")
	_lab.add_child(aside)
	_brain.notice._live_at = -1000  # (gathered again now, not waited out)
	_me.eyes.snap()
	_brain.notice.look()
	var asked := here + Vector2(0.0, -10.0)
	assert_false(_brain.travel.harms_at(asked), "a wizard is clear of it")
	for form: String in ["bear", "golem"]:
		_take(_me, form)
		assert_true(_brain.travel.harms_at(asked), form)
		_me.get(form).call("end")
	aside.free()


## What would still be taken standing where it is by one thing on its way.
func _taken(thing: Dictionary) -> float:
	_brain.picture.shots.clear()
	_brain.picture.stones.clear()
	if thing.has("node"):
		_brain.picture.shots.append(thing)
	else:
		_brain.picture.stones.append(thing)
	_brain.notice._forget()
	return _brain.threat.still_hit(_me.global_position, 0.0)


func _shot(from: Vector2, dir: Vector2) -> Dictionary:
	var node := Node2D.new()
	add_child_autofree(node)
	node.global_position = _me.global_position + from
	return {"node": node, "eta": 0.5, "dir": dir, "speed": 300.0, "harm": 20.0, "thick": 4.0}


func test_a_shot_over_a_wizards_head_does_not_pass_over_a_golem() -> void:
	var over := _shot(Vector2(300.0, -90.0), Vector2.LEFT)
	assert_eq(_taken(over), 0.0)
	_take(_me, "golem")
	assert_eq(_taken(over), 20.0)


func test_a_shot_down_beside_a_wizard_does_not_miss_a_bear_or_a_golem() -> void:
	var beside := _shot(Vector2(40.0, -300.0), Vector2.DOWN)
	assert_eq(_taken(beside), 0.0)
	for form: String in ["bear", "golem"]:
		_take(_me, form)
		assert_eq(_taken(beside), 20.0, form)
		_me.get(form).call("end")


func test_a_stone_beside_a_wizard_does_not_miss_a_bear_or_a_golem() -> void:
	var stone := {"x": _me.global_position.x + 50.0, "eta": 0.5, "harm": 20.0, "half": 10.0}
	assert_eq(_taken(stone), 0.0)
	for form: String in ["bear", "golem"]:
		_take(_me, form)
		assert_eq(_taken(stone), 20.0, form)
		_me.get(form).call("end")


func test_its_threat_table_is_made_for_the_body_it_has_now() -> void:
	var foe := await _sees_rival()
	_brain.threat.refresh()
	var id: int = (foe["w"] as Wizard).get_instance_id()
	var before: float = _brain.threat._tables[id][0]["limit"]
	_me.bear.begin()
	_brain.picture.refresh()
	_brain.threat.refresh()
	assert_eq(float(_brain.threat._tables[id][0]["limit"]), before + FormBody.wider("bear"))


func test_lava_beside_a_bear_or_a_golem_is_not_what_it_stands_in() -> void:
	var lip := Lab.LAVA.y + Lab.SHIFT + 1
	_me.global_position = Vector2(ArenaGen.column_x(lip) + 16.0, ArenaGen.GROUND_Y)
	_brain.notice._live_at = -1000
	_me.eyes.snap()
	_brain.notice.look()
	assert_gt(_brain.threat.hazard_at(_me.global_position + Vector2(-80.0, 0.0)), 0.0, "the pit")
	for form: String in ["bear", "golem"]:
		_take(_me, form)
		assert_eq(_harm_at_its_feet(), 0.0, form)
		_me.get(form).call("end")


func test_a_flytrap_beside_a_bear_is_met_by_its_side() -> void:
	var trap: Flytrap = load("res://scripts/spells/flytrap.gd").new()
	trap.global_position = _me.global_position + Vector2(60.0, 0.0)
	_lab.add_child(trap)
	trap._state = "waiting"  # (grown, without waiting it out)
	_me.eyes.snap()
	_brain.notice.look()
	var point := _me.global_position + Vector2(0.0, -SupposedWizard.ASKED_HIGH)
	assert_false(_brain.danger.in_danger(point), "a wizard is clear of its jaws")
	_take(_me, "bear")
	assert_true(_brain.danger.in_danger(point), "a bear's side is in them")
	trap.free()
