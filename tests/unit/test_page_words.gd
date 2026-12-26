extends GutTest


func test_the_stitch_page_gives_the_chants_own_time() -> void:
	assert_eq(Spellbook.ritual_effect("stitch"),
		"Regain max stamina whenever you hit someone, for %d seconds." % Mending.STITCH_SECONDS)


## Gust throws no things, since nothing is one (#380): its seal promises none.
func test_gusts_seal_promises_only_what_it_throws() -> void:
	var said := "\n".join(SpellData.spells["Gust"].level_lines(3))
	assert_string_contains(said, "creatures thrown")
	assert_false(said.contains("things"), said)
