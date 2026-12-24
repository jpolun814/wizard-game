extends "res://tests/support/brain_test.gd"

## An AI wizard judges its own spells at the level it holds them (#203).


func _hold(name: String, level: int) -> void:
	_me.ledger = Ledger.of([name])
	_me.ledger.set_test_level(name, level)


func _worth_at(name: String, level: int) -> float:
	_hold(name, level)
	_brain.threat._harms = {}
	return _brain.self_model.spell_value(name)


func _in_a_fight() -> void:
	_me.max_stamina = 40.0
	_me.stamina = 40.0
	_rival = _wizard_at(_me.global_position + Vector2(200.0, 0.0))
	_rival.set_physics_process(true)
	await wait_physics_frames(20)
	_brain._sense(0.1)
	_brain._sense(0.1)
	_brain.threat.my_rate = 1.0
	_brain.threat.refresh()
	assert_gt(_brain.self_model.incoming(), 0.0, "a rival who may strike it")


func test_a_heal_is_worth_more_at_a_higher_level() -> void:
	_me.max_stamina = 20.0
	_brain.picture.refresh()
	for name: String in ["Cauterize", "Breathe", "Mud Mask", "Berry Bush"]:
		assert_gt(_worth_at(name, 4), _worth_at(name, 1), name)


func test_a_heal_is_worth_what_the_game_would_mend() -> void:
	_me.max_stamina = 20.0
	_brain.picture.refresh()
	var cauterize: Spell = SpellData.spells["Cauterize"]
	var burn := SpellFacts.harm_after("Cauterize", false)
	assert_almost_eq(_worth_at("Cauterize", 2), cauterize.heal_at(2) - burn, 0.01)


func test_what_protects_for_a_time_is_worth_more_at_a_higher_level() -> void:
	await _in_a_fight()
	for name: String in ["Barrier", "Smoke Screen", "Eclipse", "Obsidian Armor", "Adrenaline",
		"Healing Spring"]:
		var spell: Spell = SpellData.spells[name]
		var first := _worth_at(name, 1)
		assert_gt(first, 0.0, name)
		if maxf(maxf(spell.lasts, spell.cover_lasts), spell.helps.get("haste", 0.0)) \
				< BrainPriors.num("fight_seconds"):  # (past the fight's end there is no more to win)
			assert_gt(_worth_at(name, 3), first, name)


func test_a_second_copy_of_a_page_that_does_not_strike_is_worth_something() -> void:
	await _in_a_fight()
	for name: String in ["Cauterize", "Breathe", "Barrier", "Smoke Screen", "Eclipse"]:
		_hold(name, 1)
		_brain.goals.worth._worth_until = -1.0
		assert_gt(_brain.goals.worth.level_gain_of([name]), 0.0, name)


func test_a_copy_keeps_the_worth_judged_in_fights_when_nobody_is_about() -> void:
	await _in_a_fight()
	_hold("Barrier", 1)
	var worth := _brain.goals.worth
	worth._others = ["Barrier"]
	for k in 3:
		worth.sample_casting()
	assert_true(worth.cast_worth.has("Barrier"), "it was worth a cast in the fight")
	_rival.global_position = Vector2(-9000.0, -9000.0)
	_brain.picture.foes = [] as Array[Dictionary]
	_brain.threat._tables = {}
	_brain.threat._harms = {}
	worth._worth_until = -1.0
	assert_gt(worth.level_gain_of(["Barrier"]), 0.0)
	assert_gt(worth.level_gain_of(["Barrier"], 2), worth.level_gain_of(["Barrier"]))


func test_a_place_is_judged_by_the_reach_the_spell_has_at_its_level() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(330.0, 0.0))
	_rival.set_physics_process(true)
	await wait_physics_frames(20)
	_hold("Shadow Step", 3)
	_brain._sense(0.1)
	_brain._sense(0.1)
	_brain.threat.refresh()
	_brain.places._note_blows()
	var there := _brain.places.offense_from(_me.global_position)
	assert_gt(there, 0.0, "330 px off: a step of 420 reaches")


func test_a_way_is_paid_for_at_the_level_of_its_spells() -> void:
	var step: Spell = SpellData.spells["Shadow Step"]
	var spells := PlanSpells.new()
	spells.learn([step], func(_s: Spell) -> float: return 0.3, 0.0, 200.0, Wizard.SPEED,
		{"Shadow Step": 3})
	assert_almost_eq(float(spells.carries[0]["effect"]["most"]), step.grown("reach", 300.0, 3), 0.01)
	var cast := {"spell": step, "far": 300.0, "level": 3}
	assert_almost_eq(MoveWorld.dear(cast), step.cost_at({"length": 300.0}, 3), 0.01)


func test_every_cast_of_a_way_knows_its_level() -> void:
	# a flat floor over a pit too wide to leap, and every spell that moves its caster, at level 3
	var cells := TileGrid.new()
	cells.size = Vector2i(60, 30)
	cells.data = PackedByteArray()
	cells.data.resize(60 * 30)
	for x in 60:
		if x < 12 or x > 22:
			for y in range(20, 30):
				cells.data[y * 60 + x] = 1
	var map := MoveMap.new(cells, 29)
	for name: String in ["Shadow Step", "Rocket Jump"]:
		var spell: Spell = SpellData.spells[name]
		var plan := MovePlan.new(map, Vector2i(10, 19), Vector2i(24, 19), {"spells": [spell],
			"levels": {name: 3}, "stamina": 200.0, "most": 200.0, "second": 1.0,
			"draw": func(_s: Spell) -> float: return 0.3})
		assert_true(plan.work() and plan.found, "%s takes it over" % name)
		for leg: PlanLeg in plan.legs():
			for cast: Dictionary in leg.casts:
				assert_eq(cast.get("level", 0), 3, name)
