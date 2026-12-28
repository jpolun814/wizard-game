extends GutTest


func test_the_stitch_page_gives_the_chants_own_time() -> void:
	assert_eq(Spellbook.ritual_effect("stitch"),
		"Regain max stamina whenever you hit someone, for %d seconds." % Mending.STITCH_SECONDS)


## Gust throws no things, since nothing is one (#380): its seal promises none.
func test_gusts_seal_promises_only_what_it_throws() -> void:
	var said := "\n".join(SpellData.spells["Gust"].level_lines(3))
	assert_string_contains(said, "creatures thrown")
	assert_false(said.contains("things"), said)


## Countable units on a page's seal agree with the number (#465).
func test_seal_units_follow_the_number() -> void:
	var plague_one := "\n".join(SpellData.spells["Insect Plague"].level_lines(2))
	var plague_two := "\n".join(SpellData.spells["Insect Plague"].level_lines(3))
	assert_string_contains(plague_one, "+1 insect\n")
	assert_string_contains(plague_two, "+2 insects\n")
	var octo_one := "\n".join(SpellData.spells["Octopus"].level_lines(2))
	var octo_two := "\n".join(SpellData.spells["Octopus"].level_lines(3))
	assert_string_contains(octo_one, "+1 arm\n")
	assert_string_contains(octo_two, "+2 arms\n")
