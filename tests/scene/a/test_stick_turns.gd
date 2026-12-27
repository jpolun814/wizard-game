extends GutTest

## One push of a gamepad's stick is many events, and turns one page (#299).


func after_each() -> void:
	await _tilt(0.0)
	await wait_process_frames(3)


## Sent between frames, where the engine hands on what the system sends: one made inside a physics
## frame is stamped as of the next, and `UiPush` does not take it for a new push.
func _tilt(value: float) -> void:
	await get_tree().process_frame
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = value
	Input.parse_input_event(stick)


## A push all the way over, in the several events a stick sends on its way.
func _push(way: float) -> void:
	for tilt: float in [0.6, 0.8, 1.0]:
		await _tilt(tilt * way)
		await wait_process_frames(3)
	await wait_seconds(0.4)
	await _tilt(0.0)
	await wait_process_frames(3)


## The number at the foot of the left page of the open tome.
func _left_page(library: LibraryScreen) -> String:
	for label: Label in library.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and label.text.is_valid_int():
			return label.text
	return ""


func test_one_push_of_a_stick_turns_one_leaf_of_a_tome() -> void:
	var library := LibraryScreen.new()
	add_child_autofree(library)
	library.open_tome("Fire")
	await wait_seconds(0.6)
	var held := get_viewport().gui_get_focus_owner()
	await _push(1.0)
	assert_eq(_left_page(library), "3")
	await _push(-1.0)
	assert_eq(_left_page(library), "1", "and back")
	assert_eq(get_viewport().gui_get_focus_owner(), held, "the push is the book's alone")


func test_one_push_of_a_stick_turns_one_page_of_the_stats() -> void:
	var stats := StatsScreen.new()
	stats.data = MatchStats.new()
	add_child_autofree(stats)
	stats.show_stats(1, 8, false)
	await wait_process_frames(2)
	await _push(1.0)
	assert_eq(stats._page, 1)
	await _push(-1.0)
	assert_eq(stats._page, 0, "and back")
