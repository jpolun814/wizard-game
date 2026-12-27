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


## A row keeps what is the same at every place: what a rival can do is what the plain formula, spell
## by spell, makes of it, at any distance, held, shielded, at any pace and with any way kept off.
func test_what_a_rival_can_do_is_the_sum_over_each_spell_as_it_is_worked_out() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(200.0, 0.0))
	_rival.ledger = Ledger.complete()
	_brain._sense(0.1)
	_brain.picture.refresh()
	_brain.threat._tables = {}
	_brain.threat.refresh()
	var table: Array = _brain.threat._tables[_rival.get_instance_id()]
	assert_gt(table.size(), 20, "plenty of spells")
	var foe: Dictionary = _brain.picture.foes[0]
	var me: Dictionary = _brain.picture.me
	var wrong := []
	var some := 0
	for held: float in [0.0, 1.5]:
		me["held"] = held > 0.0
		me["held_for"] = held
		for shield: float in [0.0, 5.0]:
			_me.shield_time = shield
			for pace: float in [-1.0, 0.0, 120.0]:
				for blocked: Array in [[], ["shot", "ray"]]:
					for off in range(-700, 701, 37):
						var feet: Vector2 = foe["feet"] + Vector2(off, -float(off % 5) * 9.0)
						_brain.threat._harms = {}
						var got := _brain.threat.rate_from(foe, feet, Vector2.INF, pace, blocked)
						var plain := _plain_rate(foe, table, feet, pace, blocked)
						some += int(got > 0.0)
						if got != plain:
							wrong.append([held, shield, pace, blocked, off, got, plain])
	_me.shield_time = 0.0
	assert_gt(some, 100, "it can do something from many places")
	assert_eq(wrong, [], "[held, shield, pace, blocked, off, got, the plain sum]")


func _plain_rate(foe: Dictionary, table: Array, feet: Vector2, pace: float,
	blocked: Array) -> float:
	var other: Wizard = foe["w"]
	var at: Vector2 = foe["feet"] + WizardShow.center_offset()
	var point := feet + WizardShow.center_offset()
	var dist := at.distance_to(point)
	var share := _brain.threat.in_reach(dist)
	if share <= 0.0:
		return 0.0
	var clear_way := _brain.threat._clear(other.get_instance_id(), at, point)
	var over := _brain.threat._over(point)
	var way := signf(point.x - at.x)
	var from_hand := (at + BrainAim.lead_of("gem", other, way)).distance_to(point)
	var from_mouth := (at + BrainAim.lead_of("mouth", other, way)).distance_to(point)
	var target: Dictionary = _brain.picture.me
	if pace >= 0.0:
		target = target.duplicate()
		target["vel"] = Vector2(pace, 0.0)
		if pace > 0.0:
			target["pace"] = pace
	var points := 0.0
	var throws := []
	for row: Dictionary in table:
		var does: Dictionary = row["does"]
		var by: String = does["by"]
		if (blocked.has(by) or not clear_way and (by in ["shot", "spray", "ray", "front", "dash",
				"around"] or does.get("sight", false))):
			continue
		if by == "sky" and not int(over[0]) & int(row["falls"]) or by == "roof" and not over[1]:
			continue
		if row["digs"] and not over[2]:
			continue
		var reach: float = does.get("reach",
			does.get("half", 0.0) if by in ["front", "around"] else INF)
		var spell: Spell = row["spell"]
		var start := (dist if spell.leaves == "body"
			else from_mouth if spell.leaves == "mouth" else from_hand)
		if minf(dist, start) > reach + AttackModel.HALF_BODY:
			continue
		var draw := BrainStrokes.usual_stroke(spell.spell_name, AttackModel.reaction_median())
		var lands := AttackModel.landing(does, AttackModel.warning(does, dist, draw), target)
		if by in ["shot", "lob"] and WizardStatus.has_shield(_me):
			lands = 0.0
		points += float(row["p"]) * lands * float(row["points"])
		if row["thrown"] and lands > 0.0:
			throws.append([row, float(row["p"]) * lands])
	var scale: float = (_brain.belief.cast_rate(other) * _brain.belief.aimed_share(other) * share)
	return (points * scale + _brain.threat._thrown_sum(ThreatModel._gather(throws), foe,
		at - WizardShow.center_offset(), feet) * scale)
