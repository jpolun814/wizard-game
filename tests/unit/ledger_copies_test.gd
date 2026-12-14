extends GdUnitTestSuite
## Layer: unit (rules, no world). The ledger counts copies of each page, and a spell's level is its copies.
## Written for docs/handoff/32b_levels_build.md step 3. Rules, not numbers: the page is taken from the
## game's own list, so a spell added tomorrow is covered too.
## Says nothing about how the numbers look on screen (the spellbook is checked by its own test).


func _page() -> String:
	return Pages.every()[0]


func test_learning_a_page_three_times_makes_it_level_three() -> void:
	var ledger := Ledger.new()
	var page := _page()
	ledger.learn(page)
	ledger.learn(page)
	ledger.learn(page)
	assert_int(ledger.level(page)) \
		.override_failure_message("three copies of %s made level %d, not 3" % [page, ledger.level(page)]) \
		.is_equal(3)
	assert_int(ledger.copies(page)) \
		.override_failure_message("three copies of %s counted as %d" % [page, ledger.copies(page)]) \
		.is_equal(3)


func test_a_starting_page_is_level_one() -> void:
	var page := _page()
	var ledger := Ledger.of([page])
	assert_int(ledger.level(page)) \
		.override_failure_message("a starting page %s is not level 1" % page) \
		.is_equal(1)


func test_a_page_the_wizard_does_not_know_is_level_zero() -> void:
	var ledger := Ledger.of([_page()])
	var unknown := ""
	for page in Pages.every():
		if not ledger.knows(page):
			unknown = page
			break
	assert_str(unknown) \
		.override_failure_message("every page is known: the test needs an unknown one") \
		.is_not_empty()
	assert_int(ledger.level(unknown)) \
		.override_failure_message("an unknown page %s has level %d, not 0" % [unknown, ledger.level(unknown)]) \
		.is_equal(0)


func test_the_waiting_room_holds_every_page_at_level_one() -> void:
	var ledger := Ledger.complete()
	var page := _page()
	assert_int(ledger.level(page)) \
		.override_failure_message("the waiting room gives %s level %d, not 1" % [page, ledger.level(page)]) \
		.is_equal(1)


func test_a_test_level_overrides_a_known_page_only() -> void:
	var page := _page()
	var ledger := Ledger.of([page])
	ledger.test_levels[page] = 12
	assert_int(ledger.level(page)) \
		.override_failure_message("the test level did not show: %s is level %d, not 12" % [page, ledger.level(page)]) \
		.is_equal(12)
	assert_int(ledger.copies(page)) \
		.override_failure_message("copies() read the test level (it must never)") \
		.is_equal(1)
	var unknown := ""
	for other in Pages.every():
		if not ledger.knows(other):
			unknown = other
			break
	ledger.test_levels[unknown] = 9
	assert_int(ledger.level(unknown)) \
		.override_failure_message("a test level gave an unknown page %s a level" % unknown) \
		.is_equal(0)


func test_each_copy_bumps_the_change_counter_even_when_the_count_of_pages_does_not_change() -> void:
	var page := _page()
	var ledger := Ledger.of([page])
	var before := ledger.version
	var size_before := ledger.pages.size()
	ledger.learn(page)
	assert_int(ledger.pages.size()) \
		.override_failure_message("a copy of a known page changed the number of pages") \
		.is_equal(size_before)
	assert_int(ledger.version) \
		.override_failure_message("a copy of a known page did not change the version") \
		.is_greater(before)
