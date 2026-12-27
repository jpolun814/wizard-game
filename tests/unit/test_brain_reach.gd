extends "res://tests/support/brain_test.gd"

## What an AI wizard takes a spell to reach: as far as it goes from where it starts, the staff or
## the mouth, and not from the middle of the body (#366).


func test_a_rival_counts_a_scythe_as_far_as_it_cuts() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(225.0, 0.0))
	_rival.ledger = Ledger.complete()
	_brain._sense(0.1)
	_brain.picture.refresh()
	_brain.threat._tables = {}
	_brain.threat.refresh()
	var id := _rival.get_instance_id()
	_brain.threat._tables[id] = (_brain.threat._tables[id] as Array).filter(
		func(row: Dictionary) -> bool: return row["spell"].spell_name == "Scythe")
	assert_false((_brain.threat._tables[id] as Array).is_empty(), "it knows of the Scythe")
	var foe: Dictionary = _brain.picture.foes[0]
	assert_gt(_brain.threat.rate_from(foe, _me.global_position), 0.0, "225 px off: it is cut there")


func test_the_worth_of_a_page_counts_the_scythe_as_far_as_it_cuts() -> void:
	var blows: Dictionary = _brain.goals.worth._blows_at("Scythe", 1)
	assert_true(blows.has(192.0), "192 px off the blade still cuts: it is swung from the staff")
	assert_false(blows.has(320.0))


## The same distance from the rival is not the same distance from their staff: what is worked out
## for one place is not handed to another. (Both are high in the air, so nothing else tells them
## apart.)
func test_the_scythes_reach_is_asked_anew_for_another_side_of_them() -> void:
	_me.global_position += Vector2(0.0, -300.0)
	_me.eyes.snap()
	_rival = _wizard_at(_me.global_position + Vector2(225.0, 0.0))
	_rival.ledger = Ledger.complete()
	_brain._sense(0.1)
	_brain.picture.refresh()
	_brain.threat._tables = {}
	_brain.threat.refresh()
	var id := _rival.get_instance_id()
	_brain.threat._tables[id] = (_brain.threat._tables[id] as Array).filter(
		func(row: Dictionary) -> bool: return row["spell"].spell_name == "Scythe")
	var foe: Dictionary = _brain.picture.foes[0]
	var level := Vector2(-225.0, 0.0)
	var steep := Vector2(-20.0, -224.1)
	for order: Array in [[level, steep], [steep, level]]:
		_brain.threat._harms = {}
		for off: Vector2 in order:
			var rate := _brain.threat.rate_from(foe, foe["feet"] + off)
			assert_eq(rate > 0.0, off == level, "%s, asked %s" % [off, order])
