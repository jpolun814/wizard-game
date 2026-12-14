extends GdUnitTestSuite
## Layer: unit. The brain's reading of spell levels (docs/handoff/32b_levels_build.md step 10): a harm the brain works out for its
## own cast grows with the caster's level, and a rival's spell is read at level 1 (the default). Spark hits for 30 at level 1 and
## for 42 at level 5 (see spell_levels_cast_test), so the brain's harm must come out larger at level 5.


func test_the_brains_harm_for_its_own_spark_grows_with_the_level() -> void:
	var spell: Spell = SpellData.spells["Spark"]
	var target := {"frozen": false, "held": false, "held_for": 0.0, "wet": false, "oiled": false,
		"burning": false, "burn_left": 0.0, "hexed": false, "stone": false, "bear": false, "veil": 0,
		"submerged": false, "drawing": false, "chanting": false, "dazed": false, "slowed": false,
		"strength": Wizard.MAX_STAMINA, "vel": Vector2.ZERO, "left": {}}
	var one := AttackModel.harm_to(spell, target, 40.0, 1)
	var five := AttackModel.harm_to(spell, target, 40.0, 5)
	assert_float(one).override_failure_message("Spark's harm at level 1 is %s" % one).is_greater(0.0)
	assert_float(five).override_failure_message(
		"the brain's harm for Spark at level 5 (%s) is not above level 1 (%s)" % [five, one]).is_greater(one)


func test_a_rivals_spell_is_read_at_level_one_by_default() -> void:
	var spell: Spell = SpellData.spells["Spark"]
	var target := {"frozen": false, "held": false, "held_for": 0.0, "wet": false, "oiled": false,
		"burning": false, "burn_left": 0.0, "hexed": false, "stone": false, "bear": false, "veil": 0,
		"submerged": false, "drawing": false, "chanting": false, "dazed": false, "slowed": false,
		"strength": Wizard.MAX_STAMINA, "vel": Vector2.ZERO, "left": {}}
	assert_float(AttackModel.harm_to(spell, target, 40.0)).override_failure_message(
		"the default level is not level 1").is_equal(AttackModel.harm_to(spell, target, 40.0, 1))
