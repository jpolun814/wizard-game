extends GutTest

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")


func test_stamina_value_monotonic_and_non_negative() -> void:
	var body: Wizard = WIZARD_SCENE.instantiate()
	add_child(body)
	body.infinite_time = 0.0
	body.max_stamina = Wizard.MAX_STAMINA
	body.stamina = Wizard.MAX_STAMINA
	var dp := StaminaValue.new(body)
	dp.note([[15.0, 20.0], [45.0, 60.0]])
	dp.note([[20.0, 15.0], [50.0, 45.0]])
	dp.update(1.0)
	assert_gte(dp.value(180.0), dp.value(40.0))
	assert_gte(dp.price(20.0), 0.0)
	assert_gte(dp.price(60.0), dp.price(10.0))
	remove_child(body)
	body.free()


func test_liquid_grid_conserves_mass_settles_and_takes() -> void:
	var grid := LiquidGrid.new()
	grid.setup(Rect2(0.0, 0.0, 128.0, 128.0))
	# Solid floor along the bottom row so water collects there.
	var is_solid := func(point: Vector2) -> bool: return point.y >= 112.0
	grid.read_ground(is_solid)
	grid.fill(Rect2(32.0, 16.0, 48.0, 32.0))
	var before := grid.total()
	assert_gt(before, 0.0)
	for _i in 20:
		grid.step()
	assert_almost_eq(grid.total(), before, 0.5)
	assert_true(grid.wet_at(Vector2(56.0, 100.0)) or grid.wet_at(Vector2(56.0, 84.0)))
	var taken := grid.take(Rect2(0.0, 0.0, 128.0, 128.0), before * 0.5)
	assert_gt(taken, 0.0)
	assert_lt(grid.total(), before)


func test_game_settings_persistence_roundtrip() -> void:
	GameSettings.load_saved(true)
	var orig := bool(GameSettings.get_value("skip_opening"))
	GameSettings.set_value("skip_opening", not orig)
	GameSettings.save()
	GameSettings.load_saved(true)
	assert_eq(bool(GameSettings.get_value("skip_opening")), not orig)
	# Restore previous setting cleanly.
	GameSettings.set_value("skip_opening", orig)
	GameSettings.save()


func test_library_rating_and_ranks() -> void:
	var raised := Library.rating_after(1.0, 0, 1, 8, 5)
	assert_gt(raised, 1.0)
	var lowered := Library.rating_after(5.0, 10, 8, 8, 5)
	assert_lt(lowered, 5.0)
	assert_ne(Library.rank_of(1.0), Library.rank_of(9.0))


func _sfx_db() -> float:
	return AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Sfx.BUS))


## The Effects slider holds from frame to frame, and Silence fades from it and back to it.
func test_effects_volume_holds_through_silence() -> void:
	var orig := float(GameSettings.get_value("effects"))
	for level: float in [0.2, 0.0, 1.0, 0.2]:
		GameSettings.set_value("effects", level)
		await wait_process_frames(3)
		assert_almost_eq(_sfx_db(), linear_to_db(maxf(level, 0.0001)), 0.01, "at %s" % level)
	var listener := Node2D.new()
	listener.add_to_group("player")
	add_child(listener)
	var ring := Silence.new()
	add_child(ring)
	await wait_seconds(0.5)
	assert_almost_eq(_sfx_db(), linear_to_db(0.2) - 80.0, 0.01, "hushed")
	ring.free()
	await wait_seconds(0.5)
	assert_almost_eq(_sfx_db(), linear_to_db(0.2), 0.01, "back to the chosen volume")
	listener.free()
	GameSettings.set_value("effects", orig)


## A save that cannot be made leaves the file it was to replace as it was.
func test_failed_save_keeps_the_old_file() -> void:
	var path := "user://test_safe_file"
	assert_eq(SafeFile.write(path, "old".to_utf8_buffer()), OK)
	assert_eq(SafeFile.write(path, "new".to_utf8_buffer()), OK)
	assert_eq(FileAccess.get_file_as_string(path), "new")
	DirAccess.make_dir_absolute(path + SafeFile.PART)  # (so the new one cannot be written)
	assert_ne(SafeFile.write(path, "lost".to_utf8_buffer()), OK)
	assert_eq(FileAccess.get_file_as_string(path), "new")
	DirAccess.remove_absolute(path + SafeFile.PART)
	DirAccess.remove_absolute(path)


## A Library file cut short is kept under another name, never written over, and a save that stopped
## before the new file was moved into place is finished.
func test_damaged_library_is_set_aside() -> void:
	var path := "user://test_library.json"
	var cut := '{"matches": 12, "wins": 5, "history": [{"pla'
	FileAccess.open(path, FileAccess.WRITE).store_string(cut)
	Library.open(path)
	# (the error is meant, and tools/test.py takes a printed one for a failure)
	Engine.print_error_messages = false
	var matches := int(Library.stats()["matches"])
	Engine.print_error_messages = true
	assert_eq(matches, 0)
	assert_false(FileAccess.file_exists(path), "moved out of the way of the next save")
	assert_eq(FileAccess.get_file_as_string(path + SafeFile.DAMAGED + "1"), cut)

	FileAccess.open(path + SafeFile.PART, FileAccess.WRITE).store_string('{"matches": 7}')
	Library.open(path)
	assert_eq(int(Library.stats()["matches"]), 7)
	Library.open()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + SafeFile.DAMAGED + "1")
