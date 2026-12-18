extends GdUnitTestSuite
## Layer: scene. Five spells from five schools are cast through the arena's own spawn path at level 1 and at level 5
## (docs/handoff/32b_levels_build.md step 5). Each test checks the one number that should grow, at the value the data
## gives it, and that the spell's own AI fact (strikes_at) matches the game at level 5. Nothing else is judged here: the
## other numbers of each spell are the spells layer's business.
## Expected values come from the data and the 32b table: Spark 30 +3 a level; Crimson Veil 2 +1; Wild Shape 1 +2;
## Blizzard 5 s -0.25 (never under 0.25); Barbs 5 +1. Level 5 is four steps up.


func _cast_at(spell_name: String, level: int) -> Dictionary:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 60)
	var arena: Arena = host.current
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of([spell_name])
	wizard.ledger.set_test_level(spell_name, level)
	var spell: Spell = SpellData.spells[spell_name]
	var aim := 0.0
	var origin := wizard.center() + Vector2(60.0, 0.0)
	# the drawn stroke a shape spell reads (Blizzard): a short level line in front of the caster
	var stroke := PackedVector2Array([origin + Vector2(-40.0, 0.0), origin + Vector2(40.0, 0.0)])
	arena.spawn_spell(spell_name, spell.targeting, origin, aim, {"line": stroke}, wizard)
	# read the numbers now: a spark or a bolt is gone within a few frames, and a freed node has no numbers
	var made: Array = wizard.made.get(spell_name, [])
	var first = made[0] if made.size() > 0 else null
	var numbers := {
		# the Barbs effect itself is made too: count the thorns only
		"thorns": made.filter(func(n: Node) -> bool: return n is Thorn).size(),
		"damage": first.get("damage") if first != null else null,
		"chill_to_freeze": first.get("chill_to_freeze") if first != null else null,
	}
	await SuiteRoom.frames(self, 2)
	return {"arena": arena, "wizard": wizard, "numbers": numbers, "spell": spell}


func test_spark_hits_for_thirty_at_level_one_and_forty_two_at_level_five() -> void:
	var one := await _cast_at("Spark", 1)
	var five := await _cast_at("Spark", 5)
	var damage_one: Variant = (one["numbers"] as Dictionary)["damage"]
	var damage_five: Variant = (five["numbers"] as Dictionary)["damage"]
	assert_int(int(damage_one)).override_failure_message("Spark at level 1 hit for %s, not 30" % damage_one).is_equal(30)
	assert_int(int(damage_five)).override_failure_message("Spark at level 5 hit for %s, not 42" % damage_five).is_equal(42)
	# the AI reads the same fact from the data, so the two must agree at level 5
	var fact: float = (five["spell"] as Spell).strikes_at(5)["harm"]
	assert_float(fact).override_failure_message("Spark's strikes harm at level 5 is %s, the game hit for 42" % fact) \
		.is_equal_approx(42.0, 0.001)


func test_crimson_veil_turns_away_two_blows_at_level_one_and_six_at_level_five() -> void:
	var one := await _cast_at("Crimson Veil", 1)
	var five := await _cast_at("Crimson Veil", 5)
	assert_int((one["wizard"] as Wizard).veil).override_failure_message("Crimson Veil at level 1 turns away %d, not 2" % (one["wizard"] as Wizard).veil).is_equal(2)
	assert_int((five["wizard"] as Wizard).veil).override_failure_message("Crimson Veil at level 5 turns away %d, not 6" % (five["wizard"] as Wizard).veil).is_equal(6)


func test_wild_shape_bear_has_one_stamina_at_level_one_and_nine_at_level_five() -> void:
	var one := await _cast_at("Wild Shape", 1)
	var five := await _cast_at("Wild Shape", 5)
	assert_float((one["wizard"] as Wizard).max_stamina).override_failure_message("Wild Shape at level 1 gave the bear %s, not 1" % (one["wizard"] as Wizard).max_stamina).is_equal_approx(1.0, 0.001)
	assert_float((five["wizard"] as Wizard).max_stamina).override_failure_message("Wild Shape at level 5 gave the bear %s, not 9" % (five["wizard"] as Wizard).max_stamina).is_equal_approx(9.0, 0.001)


func test_blizzard_freezes_after_five_seconds_at_level_one_and_four_at_level_five() -> void:
	var one := await _cast_at("Blizzard", 1)
	var five := await _cast_at("Blizzard", 5)
	var chill_one: Variant = (one["numbers"] as Dictionary)["chill_to_freeze"]
	var chill_five: Variant = (five["numbers"] as Dictionary)["chill_to_freeze"]
	assert_float(float(chill_one)).override_failure_message("Blizzard at level 1 freezes after %s s, not 5" % chill_one).is_equal_approx(5.0, 0.001)
	assert_float(float(chill_five)).override_failure_message("Blizzard at level 5 freezes after %s s, not 4" % chill_five).is_equal_approx(4.0, 0.001)


func test_barbs_come_as_five_thorns_at_level_one_and_nine_at_level_five() -> void:
	var one := await _cast_at("Barbs", 1)
	var five := await _cast_at("Barbs", 5)
	var count_one: int = (one["numbers"] as Dictionary)["thorns"]
	var count_five: int = (five["numbers"] as Dictionary)["thorns"]
	assert_int(count_one).override_failure_message("Barbs at level 1 made %d thorns, not 5" % count_one).is_equal(5)
	assert_int(count_five).override_failure_message("Barbs at level 5 made %d thorns, not 9" % count_five).is_equal(9)
