extends GutTest

## The settings file a player has from an older game still loads.


func test_a_file_that_names_a_set_of_colors_still_loads() -> void:
	var file := ConfigFile.new()
	file.load(GameSettings.PATH)
	var before := file.encode_to_text()
	file.set_value("options", "palette", 3)
	file.set_value("options", "frame_cap", 60)
	assert_eq(file.save(GameSettings.PATH), OK)

	GameSettings.load_saved(true)

	assert_eq(int(GameSettings.get_value("frame_cap")), 60, "the rest of it is read")
	assert_false(GameSettings.DEFAULTS.has("palette"), "there are no sets of colors to choose")
	assert_false(GameSettings.values.has("palette"))
	var restored := FileAccess.open(GameSettings.PATH, FileAccess.WRITE)
	restored.store_string(before)
	restored.close()
	GameSettings.load_saved(true)
