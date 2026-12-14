extends GdUnitTestSuite
## Layer: unit (rules, no world). The level arithmetic of spells (docs/handoff/32b_levels_build.md step 5).
## Level 1 is always today's spell: every spell's grown facts and parts, and its cost, are unchanged at
## level 1 (a loop over every spell, so the next one is covered too). The formulas are checked on a spell
## of our own, so no number here is a game figure.
## Says nothing about how a spell looks or sounds at a level.


func _spell(steps: Dictionary) -> Spell:
	var spell := Spell.new()
	spell.levels = steps
	return spell


func test_a_flat_step_adds_once_per_level_above_the_first() -> void:
	var spell := _spell({"x": 3.0})
	assert_float(spell.grown("x", 30.0, 1)) \
		.override_failure_message("level 1 changed the base: got %s" % spell.grown("x", 30.0, 1)).is_equal(30.0)
	assert_float(spell.grown("x", 30.0, 2)) \
		.override_failure_message("level 2 of a flat step 3 on 30 gave %s" % spell.grown("x", 30.0, 2)).is_equal(33.0)
	assert_float(spell.grown("x", 30.0, 5)) \
		.override_failure_message("level 5 of a flat step 3 on 30 gave %s" % spell.grown("x", 30.0, 5)).is_equal(42.0)


func test_a_percent_step_is_that_share_of_the_base_per_level() -> void:
	var spell := _spell({"p": "10%"})
	assert_float(spell.grown("p", 30.0, 2)) \
		.override_failure_message("a 10%% step on 30 at level 2 gave %s, not 33" % spell.grown("p", 30.0, 2)).is_equal(33.0)


func test_a_key_with_no_step_does_not_change() -> void:
	var spell := _spell({})
	assert_float(spell.grown("missing", 12.0, 9)) \
		.override_failure_message("a number with no step changed at level 9").is_equal(12.0)


func test_a_count_steps_by_whole_numbers_and_rounds() -> void:
	var spell := _spell({"n": 1.0, "m": "10%"})
	assert_int(spell.grown_int("n", 5, 3)) \
		.override_failure_message("a count of 5 with a step of 1 at level 3 gave %d, not 7" % spell.grown_int("n", 5, 3)).is_equal(7)
	assert_int(spell.grown_int("m", 16, 2)) \
		.override_failure_message("a count of 16 with 10%% at level 2 gave %d, not 18" % spell.grown_int("m", 16, 2)).is_equal(18)


func test_each_repeated_hit_keeps_its_share_so_the_whole_damage_comes_out_right() -> void:
	# a tick of 3.3 (level 2 of Fire Breath) deals 3, 3, 3, then 4 over four ticks: the share is kept
	var owed := {}
	var target := Node.new()
	var dealt := []
	for _tick in 4:
		dealt.append(WholeHits.take(owed, target, 3.3))
	target.free()
	assert_array(dealt) \
		.override_failure_message("four ticks of 3.3 dealt %s, not [3, 3, 3, 4]" % str(dealt)).is_equal([3, 3, 3, 4])


func test_a_cost_goes_down_two_percent_a_level_and_reaches_nothing_only_at_level_51() -> void:
	var spell := Spell.new()
	spell.cost = 40.0
	assert_float(spell.cost_at({}, 1)) \
		.override_failure_message("level 1 cost %s, not the base 40" % spell.cost_at({}, 1)).is_equal(40.0)
	assert_float(spell.cost_at({}, 2)) \
		.override_failure_message("level 2 cost %s, not 39.2" % spell.cost_at({}, 2)).is_equal_approx(39.2, 0.001)
	assert_float(spell.cost_at({}, 50)) \
		.override_failure_message("level 50 cost %s, not above 0" % spell.cost_at({}, 50)).is_greater(0.0)
	assert_float(spell.cost_at({}, 51)) \
		.override_failure_message("level 51 cost %s, not 0" % spell.cost_at({}, 51)).is_equal(0.0)


func test_every_spell_is_unchanged_at_level_one() -> void:
	var broken := PackedStringArray()
	for name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[name]
		if spell.strikes_at(1) != spell.strikes:
			broken.append("%s: strikes change at level 1" % name)
		if spell.helps_at(1) != spell.helps:
			broken.append("%s: helps change at level 1" % name)
		if spell.parts_at(1) != spell.parts:
			broken.append("%s: parts change at level 1" % name)
		if spell.cost_at({}, 1) != spell.cost_for({}):
			broken.append("%s: cost changes at level 1" % name)
	assert_array(Array(broken)) \
		.override_failure_message("%d spell(s) differ from today at level 1: %s" % [broken.size(), ", ".join(broken)]) \
		.is_empty()


func test_every_spell_the_table_grows_has_a_step() -> void:
	# 32b step 5.6: each spell with a row has a step, except the four that only get cheaper, and Mudslide, whose
	# step the owner removed on 2026-12-13 (its stickiness stays as it is)
	var exempt := ["Bathe", "Immortal Snail", "Liana", "Sneak", "Mudslide"]
	var bare := PackedStringArray()
	for name: String in SpellData.spells:
		if exempt.has(name):
			continue
		var spell: Spell = SpellData.spells[name]
		if spell.levels.is_empty() and spell.levels_heal.is_empty():
			bare.append(name)
	assert_array(Array(bare)) \
		.override_failure_message("spells with no level step: %s" % ", ".join(bare)).is_empty()


func test_spark_strikes_grow_with_the_level_the_game_uses() -> void:
	# Spark's damage steps by 3 a level, and the AI's fact for it (strikes harm) steps with it
	var spark: Spell = SpellData.spells["Spark"]
	assert_float(spark.strikes_at(5)["harm"]) \
		.override_failure_message("Spark's harm at level 5 is %s, not 42" % spark.strikes_at(5)["harm"]) \
		.is_equal_approx(42.0, 0.001)
