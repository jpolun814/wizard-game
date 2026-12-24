extends GutTest

var _box: RitualInput


func before_each() -> void:
	_box = RitualInput.new()
	add_child(_box)


func after_each() -> void:
	for action: String in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		Input.action_release(action)
	_box.free()


func test_the_box_opened_with_an_arrow_held_takes_typing() -> void:
	for action: String in ["ui_up", "ui_down", "ui_left", "ui_right"]:
		Input.action_press(action)
		_box.open()
		await wait_process_frames(2)
		var letter := InputEventKey.new()
		letter.keycode = KEY_V
		letter.unicode = "v".unicode_at(0)
		letter.pressed = true
		get_viewport().push_input(letter)
		assert_eq(_box.typed(), "v", "typed with %s held" % action)
		assert_false(_box.asked_enter, "nothing was said")
		_box.cancel()
		Input.action_release(action)
		await wait_process_frames(1)
