extends GdUnitTestSuite
## Layer: unit (rules, no world). A familiar adds FAMILIAR_LEVELS to each known spell of its school
## (33_familiars.md, step 1). Rules, not numbers: the spells come from the game's own list, so a spell
## added tomorrow is covered too. Nothing here is chance: no dice.


func _spell_of_school(school: String, known: bool) -> String:
	for name in SpellData.spells:
		if (SpellData.spells[name].school == school) == known:
			return name
	return ""


func test_a_familiar_adds_its_levels_to_a_known_spell_of_its_school() -> void:
	var school := "Fire"
	var page := _spell_of_school(school, true)
	assert_str(page).override_failure_message("no spell of school %s to test with" % school).is_not_empty()
	var ledger := Ledger.of([page])
	ledger.set_familiar(school)
	assert_int(ledger.level(page)) \
		.override_failure_message("%s with a %s familiar is level %d, not %d" % [page, school, ledger.level(page), 1 + Ledger.FAMILIAR_LEVELS]) \
		.is_equal(1 + Ledger.FAMILIAR_LEVELS)


func test_a_familiar_adds_its_levels_to_extra_copies_too() -> void:
	var school := "Water"
	var page := _spell_of_school(school, true)
	var ledger := Ledger.of([page])
	ledger.learn(page)
	ledger.set_familiar(school)
	assert_int(ledger.level(page)) \
		.override_failure_message("two copies with a familiar are level %d, not %d" % [ledger.level(page), 2 + Ledger.FAMILIAR_LEVELS]) \
		.is_equal(2 + Ledger.FAMILIAR_LEVELS)


func test_a_familiar_does_not_touch_a_spell_of_another_school() -> void:
	var school := "Air"
	var other := _spell_of_school(school, false)
	assert_str(other).override_failure_message("no spell outside %s to test with" % school).is_not_empty()
	var ledger := Ledger.of([other])
	ledger.set_familiar(school)
	assert_int(ledger.level(other)) \
		.override_failure_message("%s (not %s) got levels from the %s familiar" % [other, school, school]) \
		.is_equal(1)


func test_an_unknown_page_stays_level_zero_with_a_familiar() -> void:
	var school := "Earth"
	var page := _spell_of_school(school, true)
	var ledger := Ledger.new()
	ledger.set_familiar(school)
	assert_int(ledger.level(page)) \
		.override_failure_message("an unknown %s spell is level %d with a familiar, not 0" % [page, ledger.level(page)]) \
		.is_equal(0)


func test_a_chant_gets_nothing_from_a_familiar() -> void:
	var ledger := Ledger.of(["chant:mending"])
	var before := ledger.level("chant:mending")
	ledger.set_familiar("Flora")
	assert_int(ledger.level("chant:mending")) \
		.override_failure_message("a chant gained levels from a familiar (%d became %d)" % [before, ledger.level("chant:mending")]) \
		.is_equal(before)


func test_copies_do_not_change_with_a_familiar() -> void:
	var school := "Shadow"
	var page := _spell_of_school(school, true)
	var ledger := Ledger.of([page])
	ledger.set_familiar(school)
	assert_int(ledger.copies(page)) \
		.override_failure_message("copies() counted the familiar (%d, not 1)" % ledger.copies(page)) \
		.is_equal(1)


func test_setting_a_familiar_bumps_the_change_counter() -> void:
	var ledger := Ledger.new()
	var before := ledger.version
	ledger.set_familiar("Blood")
	assert_int(ledger.version) \
		.override_failure_message("setting a familiar did not change the version") \
		.is_greater(before)


func test_the_waiting_room_gives_four_for_a_spell_of_the_familiars_school() -> void:
	var school := "Fire"
	var page := _spell_of_school(school, true)
	var ledger := Ledger.complete()
	ledger.set_familiar(school)
	assert_int(ledger.level(page)) \
		.override_failure_message("the waiting room with a %s familiar gives %s level %d, not 4" % [school, page, ledger.level(page)]) \
		.is_equal(4)


func test_an_empty_school_removes_the_familiar() -> void:
	var school := "Water"
	var page := _spell_of_school(school, true)
	var ledger := Ledger.of([page])
	ledger.set_familiar(school)
	ledger.set_familiar("")
	assert_str(ledger.familiar) \
		.override_failure_message("the familiar did not go: '%s'" % ledger.familiar) \
		.is_empty()
	assert_int(ledger.level(page)) \
		.override_failure_message("%s is level %d after the familiar went, not 1" % [page, ledger.level(page)]) \
		.is_equal(1)


func test_a_new_ledger_has_no_familiar() -> void:
	assert_str(Ledger.new().familiar).is_empty()
	assert_str(Ledger.of(["chant:mending"]).familiar).is_empty()
	assert_str(Ledger.complete().familiar).is_empty()
