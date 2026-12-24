extends GutTest


func test_the_stitch_page_gives_the_chants_own_time() -> void:
	assert_eq(Spellbook.ritual_effect("stitch"),
		"Regain max stamina whenever you hit someone, for %d seconds." % Mending.STITCH_SECONDS)
