extends GdUnitTestSuite
## Layer: unit. The level mark's tooltip words and the levelled foot lines (docs/handoff/32b_levels_build.md step 7).
## The words are a draft the owner confirms; this test makes sure no growth in the data goes without words.


func test_every_growth_key_in_the_data_has_words() -> void:
	for spell_name in SpellData.spells:
		var s: Spell = SpellData.spells[spell_name]
		for key: String in s.levels:
			assert_bool(Spell.LEVEL_WORDS.has(key)) \
				.override_failure_message("%s grows %s, which has no tooltip words" % [spell_name, key]).is_true()


func test_no_level_mark_lines_at_level_one_and_a_title_above() -> void:
	var s: Spell = SpellData.spells["Frostbolt"]
	assert_int(s.level_lines(1).size()).is_equal(0)
	var lines := s.level_lines(4)
	assert_str(lines[0]).is_equal("Level 4")
	assert_int(lines.size()).is_greater(1)
	for line: String in lines:
		assert_bool(line.ends_with(".")).override_failure_message("a tooltip line ends with a full stop: " + line).is_false()


func test_damage_line_grows_with_its_step() -> void:
	var s: Spell = SpellData.spells["Spark"]
	assert_str(s.damage_line(1)).is_equal("30 dmg")
	assert_str(s.damage_line(5)).is_equal("42 dmg")


func test_cost_line_falls_two_percent_a_level() -> void:
	var s: Spell = SpellData.spells["Spark"]
	assert_str(s.cost_line(4)).is_not_equal(s.cost_line(1))
	assert_str(s.cost_line(4)).is_equal("38 stamina")


func test_every_spell_that_grows_damage_shows_it_growing() -> void:
	for spell_name in SpellData.spells:
		var s: Spell = SpellData.spells[spell_name]
		if (s.levels.has("damage") or s.levels.has("harm")) and s.damage != "":
			assert_str(s.damage_line(5)) \
				.override_failure_message("%s grows damage but its damage line stays %s" % [spell_name, s.damage_line(5)]) \
				.is_not_equal(s.damage_line(1))


func test_a_share_step_shows_as_a_percent() -> void:
	for spell_name in SpellData.spells:
		var s: Spell = SpellData.spells[spell_name]
		for key: String in s.levels:
			if s.levels[key] is String:
				var lines := s.level_lines(2)
				var found := false
				for line: String in lines:
					found = found or (line.begins_with("+") and line.contains("%"))
				assert_bool(found).override_failure_message("%s grows %s by a share but no tooltip line shows a percent" % [spell_name, key]).is_true()


func test_a_max_stamina_spell_says_max_stamina_in_its_tooltip() -> void:
	var s: Spell = SpellData.spells["Crimson Veil"]
	assert_bool(s.pays_max()).is_true()
	assert_bool(s.level_lines(4).has("\u22126% max stamina")).is_true()


func test_the_stamina_line_stops_at_all_of_it() -> void:
	var s: Spell = SpellData.spells["Spark"]
	assert_bool(s.level_lines(60).has("\u2212100% stamina")).is_true()
	assert_str(s.cost_line(60)).is_equal("0 stamina")
