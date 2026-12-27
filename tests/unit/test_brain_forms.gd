extends "res://tests/support/brain_test.gd"

## The AI's sums take a bear and a golem for the bodies they are (#455): its own when it judges
## whether it is clear of harm, and a rival's as far as it has seen it.

const SHAPE := preload("res://scripts/wizard/form_body.gd")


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


func _take(wizard: Wizard, form: String) -> void:
	if form == "bear":
		wizard.bear.begin()
		return
	wizard.golem.begin()
	for k in 600:
		if wizard.golem.risen():
			return
		wizard.golem.tick(1.0 / 60.0)
	fail_test("the golem did not rise")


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
	await _embers(0.0, 62.0)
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
	await wait_physics_frames(25)  # (what harms is gathered again only so often)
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


## A rival it sees `off` to a side, pictured.
func _sees_rival(off := 200.0) -> Dictionary:
	_rival = _wizard_at(_me.global_position + Vector2(off, 0.0))
	await wait_physics_frames(3)
	return _looks()


func _looks() -> Dictionary:
	_me.eyes.snap()
	_brain.sight.look_about(0.5)
	_brain.picture.refresh()
	return _brain.picture.foes[0]


func test_its_threat_table_is_made_for_the_body_it_has_now() -> void:
	var foe := await _sees_rival()
	_brain.threat.refresh()
	var id: int = (foe["w"] as Wizard).get_instance_id()
	var before: float = _brain.threat._tables[id][0]["limit"]
	_me.bear.begin()
	_brain.picture.refresh()
	_brain.threat.refresh()
	assert_eq(float(_brain.threat._tables[id][0]["limit"]), before + SHAPE.wider("bear"))


func test_it_aims_at_the_middle_of_the_bear_and_the_golem_it_sees() -> void:
	await _sees_rival()
	for form: String in ["bear", "golem"]:
		_take(_rival, form)
		_looks()
		var middle := _rival.global_position.y - SHAPE.height(form) * 0.5
		assert_eq(_brain.sight.seen_center(_rival).y, middle, form)
		assert_eq((_brain.picture.foes[0]["center"] as Vector2).y, middle, form)
		_rival.get(form).call("end")


func test_a_change_of_form_it_did_not_see_stays_unknown() -> void:
	for form: String in ["bear", "golem"]:
		var foe := await _sees_rival()
		assert_eq(FormBody.shown(foe), "")
		# (off its screen, where it was last seen at 200 px)
		_rival.global_position = _me.global_position + Vector2(9000.0, 0.0)
		var row := _looks()
		var middle := _brain.sight.seen_center(_rival)
		_brain.threat.refresh()
		var rate := _brain.threat.rate_from(row, _me.global_position)
		_take(_rival, form)
		row = _looks()
		assert_eq(_brain.sight.seen_center(_rival), middle, form)
		assert_eq(FormBody.shown(row), "", form)
		_brain.threat._harms.clear()
		assert_eq(_brain.threat.rate_from(row, _me.global_position), rate, form)
		_rival.free()
		_brain.sight.known.clear()


func test_the_form_it_last_saw_is_the_one_it_goes_by() -> void:
	await _sees_rival()
	_take(_rival, "golem")
	_looks()
	_rival.global_position = _me.global_position + Vector2(9000.0, 0.0)
	_looks()
	var middle := _brain.sight.seen_center(_rival)
	_rival.golem.end()
	_looks()
	assert_eq(_brain.sight.seen_center(_rival), middle)
	assert_eq(middle.y, _brain.sight.seen_feet(_rival).y - SHAPE.height("golem") * 0.5)


## A spell thrown from the staff.
func _a_shot() -> Spell:
	return SpellData.spells.values().filter(func(spell: Spell) -> bool:
		return spell.strikes.get("by", "") == "shot" and spell.leaves != "body")[0]


func test_more_pieces_of_a_spread_find_a_wider_body() -> void:
	var foe := await _sees_rival()
	var spells: Array = SpellData.spells.values().filter(func(spell: Spell) -> bool:
		return spell.pellets > 1 and spell.spread > 0.0 and not spell.strikes.is_empty())
	assert_false(spells.is_empty())
	var spell: Spell = spells[0]
	var wide := foe.duplicate()
	wide["stone"] = true
	# (where the pieces lie a wizard's width apart)
	var dist := SpellFacts.BODY * (spell.pellets - 1) / spell.spread
	# (as a share of what all the pieces do, point blank: a golem takes less of each)
	var narrow := AttackModel.harm_to(spell, foe, dist) / AttackModel.harm_to(spell, foe, 1.0)
	var broad := AttackModel.harm_to(spell, wide, dist) / AttackModel.harm_to(spell, wide, 1.0)
	assert_gt(broad, narrow * 1.5)


func test_what_flies_level_takes_a_golem_over_a_wizards_head() -> void:
	var foe := await _sees_rival()
	var shot := _a_shot()
	var does := shot.strikes_at(1).duplicate()
	does["level"] = true
	does.erase("reach")
	does.erase("half")
	var row := foe.duplicate()
	row["shield"] = false
	var from: Vector2 = (row["center"] as Vector2) + Vector2(-100.0, -45.0 - 4.0)
	assert_true(_brain.attack._kept_off(shot, does, row, from, 100.0))
	row["stone"] = true
	assert_false(_brain.attack._kept_off(shot, does, row, from, 100.0))


func test_fire_finds_the_thorns_that_only_a_wider_body_is_in() -> void:
	var foe := await _sees_rival()
	var feet: Vector2 = foe["feet"]
	_brain.notice.worked()["thickets"] = [Rect2(feet + Vector2(20.0, -60.0), Vector2(30.0, 40.0))]
	assert_false(_brain.throws.catches(foe, feet))
	for form: String in ["bear", "stone"]:
		var wide := foe.duplicate()
		wide[form] = true
		assert_true(_brain.throws.catches(wide, feet), form)


func test_a_spell_starts_where_it_would_for_the_wizard_it_changes_back_to() -> void:
	var spell: Spell = _a_shot()
	var as_wizard := BrainAim.lead(spell, _me, 1.0)
	for form: String in ["bear", "golem"]:
		_take(_me, form)
		var lead := BrainAim.lead(spell, _me, 1.0)
		assert_almost_eq(lead.x, as_wizard.x, 0.01, form)
		assert_almost_eq(lead.y, as_wizard.y, 0.01, form)
		_me.get(form).call("end")


func test_lava_beside_a_bear_or_a_golem_is_not_what_it_stands_in() -> void:
	var lip := Lab.LAVA.y + Lab.SHIFT + 1
	_me.global_position = Vector2(ArenaGen.column_x(lip) + 16.0, ArenaGen.GROUND_Y)
	await wait_physics_frames(25)
	_me.eyes.snap()
	_brain.notice.look()
	assert_gt(_brain.threat.hazard_at(_me.global_position + Vector2(-80.0, 0.0)), 0.0, "the pit")
	for form: String in ["bear", "golem"]:
		_take(_me, form)
		assert_eq(_harm_at_its_feet(), 0.0, form)
		_me.get(form).call("end")
