extends GdUnitTestSuite
## Layer: unit (rules, no world). InputRecord (scripts/wizard/input_record.gd) is what one wizard is asked to do in one tick: the wizard reads only this,
## so a copy, a saved record and a cleared tick must each mean the same thing. Rules, not numbers: the test sets every field to a value that is
## not its default, so a field that a copy or a round trip forgets shows up.
##
## Note on clear_edges: its own comment says a tick's clicks are gone and the held keys stay. `buttons` is the mouse buttons held, so it is
## treated here as a click (cleared), as the function's comment says. `walk` is a held key (kept).


func _full_record() -> InputRecord:
	var rec := InputRecord.new()
	rec.tick = 42
	rec.walk = -0.5
	rec.fly = 0.25
	rec.jump = true
	rec.jump_strength = 0.6
	rec.jump_released = true
	rec.down = true
	rec.drop = true
	rec.dive = true
	rec.climb = true
	rec.let_go = true
	rec.punch = true
	rec.read = true
	rec.buttons = 5
	rec.cursor = PackedVector2Array([Vector2(1, 2), Vector2(3, 4)])
	rec.typed = "teneo" + InputRecord.BACKSPACE
	rec.enter = true
	rec.escape = true
	rec.watch_next = true
	rec.decoy = 0.75
	return rec


func test_a_copy_asks_for_the_same_thing_as_the_original() -> void:
	var original := _full_record()
	assert_bool(original.duplicate().same_as(original)) \
		.override_failure_message("a copied record differs from the original in some field").is_true()


func test_a_saved_record_reads_back_as_the_same_record() -> void:
	var original := _full_record()
	var back := InputRecord.from_data(original.to_data())
	assert_bool(back.same_as(original)) \
		.override_failure_message("a record that went through to_data and from_data came back different: %s" % str(original.to_data())).is_true()


func test_a_record_with_one_field_changed_is_not_the_same() -> void:
	# The control for the two tests above: if same_as said yes to everything they would prove nothing.
	var original := _full_record()
	var changed := original.duplicate()
	changed.walk = 1.0
	assert_bool(changed.same_as(original)).override_failure_message("two records that differ in walk were called the same").is_false()


func test_clearing_the_edges_clears_the_one_tick_presses_and_keeps_what_is_held() -> void:
	var rec := _full_record()
	rec.clear_edges()
	var problems := PackedStringArray()
	for edge in ["jump", "jump_released", "drop", "punch", "read", "enter", "escape", "watch_next"]:
		if rec.get(edge) != false:
			problems.append("%s is still set" % edge)
	if rec.typed != "":
		problems.append("typed still holds '%s'" % rec.typed)
	if rec.buttons != 0:
		problems.append("the clicks (buttons) are still set: %d" % rec.buttons)
	assert_array(problems).override_failure_message("after clear_edges: %s" % ", ".join(problems)).is_empty()
	assert_float(rec.walk).override_failure_message("clear_edges changed walk, which is a held key").is_equal(-0.5)
	assert_bool(rec.down).override_failure_message("clear_edges let go of S, which is a held key").is_true()
	assert_bool(rec.climb).override_failure_message("clear_edges let go of W, which is a held key").is_true()
