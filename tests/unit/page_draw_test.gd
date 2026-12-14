extends GdUnitTestSuite
## Layer: unit (rules, no world). A sealed page's draw leans to the reader's familiar (33b step 2):
## WorldPages.choose takes the familiar's school a quarter of the time, given the roll. The rolls are
## passed in, so no seed can fail this test. Nothing here is chance.


func _school_pair(school: String) -> Array:
	var own := ""
	var other := ""
	for name in SpellData.spells:
		var s: String = SpellData.spells[name].school
		if s == school and own == "":
			own = name
		elif s != school and other == "":
			other = name
	return [own, other]


func test_a_roll_under_the_familiar_odds_draws_from_its_school() -> void:
	var school := "Fire"
	var pair := _school_pair(school)
	var options: Array = [pair[0], pair[1]]
	var roll := Pages.FAMILIAR_ODDS - 0.01
	var pick := WorldPages.choose(options, school, roll, 0.0)
	assert_str(pick) \
		.override_failure_message("a roll of %.2f under the %.2f odds drew %s, not a %s spell" % [roll, Pages.FAMILIAR_ODDS, pick, school]) \
		.is_equal(pair[0])


func test_a_roll_over_the_familiar_odds_draws_from_the_rest() -> void:
	var school := "Fire"
	var pair := _school_pair(school)
	var options: Array = [pair[0], pair[1]]
	var roll := Pages.FAMILIAR_ODDS + 0.01
	var pick := WorldPages.choose(options, school, roll, 0.0)
	assert_str(pick) \
		.override_failure_message("a roll of %.2f over the %.2f odds drew %s, not from the rest" % [roll, Pages.FAMILIAR_ODDS, pick]) \
		.is_equal(pair[1])


func test_with_no_familiar_every_page_is_one_draw() -> void:
	var pair := _school_pair("Fire")
	var options: Array = [pair[0], pair[1]]
	assert_str(WorldPages.choose(options, "", 0.0, 0.0)).is_equal(pair[0])
	assert_str(WorldPages.choose(options, "", 0.99, 0.99)).is_equal(pair[1])


func test_when_one_side_is_empty_the_other_is_used() -> void:
	var school := "Water"
	var pair := _school_pair("Fire")  # only the rest of this list: no Water spell is among them
	var options: Array = [pair[0], pair[1]]
	# every option is Fire, so a Water familiar's own side is empty and the rest is drawn at any roll
	assert_str(WorldPages.choose(options, school, 0.0, 0.0)) \
		.override_failure_message("with no %s spell to lean to, the draw gave nothing from the rest" % school) \
		.is_not_empty()


func test_nothing_to_choose_gives_nothing() -> void:
	assert_str(WorldPages.choose([], "Fire", 0.0, 0.0)).is_empty()


func test_the_same_pick_for_the_same_numbers() -> void:
	var options: Array = Pages.every()
	assert_str(WorldPages.choose(options, "Air", 0.3, 0.6)) \
		.is_equal(WorldPages.choose(options, "Air", 0.3, 0.6))
