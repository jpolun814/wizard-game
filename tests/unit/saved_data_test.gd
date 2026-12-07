extends GdUnitTestSuite
## Layer: unit (rules, no world). The two things a player's machine keeps between visits, through the game's own save and load functions:
##   - the settings (GameSettings, user://options.cfg): sound, window, cut-scenes, the wizard's look;
##   - the compendium (Library, user://compendium.json): the stats and the book's record.
## Each is checked three ways: a value saved comes back the same; a file that is missing loads with no error; a file that is damaged loads
## with no crash and a valid value. The files are written under a path of this test's own (the runner gives every job an empty save folder, so
## a real save is never touched). Rules, not numbers.


func after_test() -> void:
	# Put both back as the game has them, so no other test in this job sees a path of this one.
	GameSettings.path = "user://options.cfg"


## A fresh game starts with the defaults in memory (nothing has been loaded yet); each test starts the same way, so no test sees another's values.
func _fresh_settings() -> void:
	GameSettings.values = GameSettings.DEFAULTS.duplicate()


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func test_a_setting_saved_comes_back_the_same() -> void:
	_fresh_settings()
	GameSettings.path = "user://saved_data_settings_round_trip.cfg"
	GameSettings.set_value("master", 0.5)
	GameSettings.set_value("skip_opening", true)
	GameSettings.save()
	# Changed in memory only (set_value would save it too), so that the load has something to bring back.
	GameSettings.values["master"] = 1.0
	GameSettings.values["skip_opening"] = false
	GameSettings.load_saved(true)
	assert_float(GameSettings.get_value("master")).override_failure_message("a saved volume of 0.5 came back as %s" % str(GameSettings.get_value("master"))).is_equal_approx(0.5, 0.001)
	assert_bool(GameSettings.get_value("skip_opening")).override_failure_message("a saved choice of true came back as %s" % str(GameSettings.get_value("skip_opening"))).is_true()


func test_a_missing_settings_file_loads_with_no_error_and_the_defaults() -> void:
	_fresh_settings()
	GameSettings.path = "user://saved_data_settings_never_written.cfg"
	GameSettings.load_saved(true)
	assert_float(GameSettings.get_value("master")) \
		.override_failure_message("with no settings file the volume is %s, not the default %s" % [str(GameSettings.get_value("master")), str(GameSettings.DEFAULTS["master"])]) \
		.is_equal_approx(GameSettings.DEFAULTS["master"], 0.001)


func test_a_damaged_settings_file_loads_with_no_crash_and_a_valid_value() -> void:
	_fresh_settings()
	GameSettings.path = "user://saved_data_settings_damaged.cfg"
	_write(GameSettings.path, "this is [not a settings file at all\n= = =\n")
	GameSettings.load_saved(true)
	assert_bool(typeof(GameSettings.get_value("master")) == TYPE_FLOAT) \
		.override_failure_message("a damaged settings file left the volume as %s, not a number" % str(GameSettings.get_value("master"))) \
		.is_true()


func test_a_setting_of_the_wrong_kind_in_the_file_falls_back_to_the_default() -> void:
	_fresh_settings()
	GameSettings.path = "user://saved_data_settings_wrong_kind.cfg"
	var file := ConfigFile.new()
	file.set_value("options", "master", "loud")  # a volume written as text
	file.save(GameSettings.path)
	GameSettings.load_saved(true)
	assert_float(GameSettings.get_value("master")) \
		.override_failure_message("a volume written as text became %s, not the default" % str(GameSettings.get_value("master"))) \
		.is_equal_approx(GameSettings.DEFAULTS["master"], 0.001)


func test_the_compendium_saved_comes_back_the_same() -> void:
	var path := "user://saved_data_compendium_round_trip.json"
	Library.use_file(path)
	Library.record_page("Ignite")
	Library.record_cast("Ignite", 0.9)
	Library.flush()
	var before := Library.stats()
	Library.use_file(path)  # the same file again, read back from the disk
	assert_dict(Library.stats()) \
		.override_failure_message("the compendium read back as %s, not as it was saved: %s" % [str(Library.stats()), str(before)]) \
		.is_equal(before)


func test_a_missing_compendium_file_loads_with_no_error() -> void:
	Library.use_file("user://saved_data_compendium_never_written.json")
	var stats := Library.stats()
	assert_dict(stats).override_failure_message("a missing compendium file gave no stats at all").is_not_null()


func test_a_damaged_compendium_file_loads_with_no_crash() -> void:
	var path := "user://saved_data_compendium_damaged.json"
	_write(path, "{{{ not json at all")
	Library.use_file(path)
	var stats := Library.stats()
	assert_dict(stats).override_failure_message("a damaged compendium file gave no stats at all").is_not_null()
