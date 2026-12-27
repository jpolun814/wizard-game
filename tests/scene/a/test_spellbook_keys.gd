extends GutTest

var _lab: Lab
var _book: Spellbook


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(2)
	_lab.player.ledger.everything = true


func after_all() -> void:
	TestStage.close(_lab)


func before_each() -> void:
	_book = Spellbook.new()
	_lab.add_child(_book)
	await wait_process_frames(2)


func after_each() -> void:
	_book.free()


## The page the person has turned to, as written at the foot of the left page.
func _left_page() -> String:
	var labels := _book.find_children("*", "Label", true, false)
	for label: Label in labels:
		if label.is_visible_in_tree() and label.text.is_valid_int():
			return label.text
	return ""


func _open() -> void:
	_book.show_page("contents")
	await wait_seconds(0.4)


func test_a_gamepad_turns_the_pages() -> void:
	await _open()
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_DPAD_RIGHT
	await _tap(button)
	assert_eq(_left_page(), "3", "the D-pad turns one leaf")
	button.button_index = JOY_BUTTON_DPAD_LEFT
	await _tap(button)
	assert_eq(_left_page(), "1", "and back")


## Where the engine hands on what the system sends: between frames, never inside a physics one. An
## event made in one is stamped as of the next, and `UiPush` does not take it for a new push.
func _between_frames() -> void:
	await get_tree().process_frame


func _tap(button: InputEventJoypadButton) -> void:
	for pressed: bool in [true, false]:
		button.pressed = pressed
		await _between_frames()
		Input.parse_input_event(button.duplicate())
		await wait_process_frames(3)
	await wait_seconds(0.4)


## A stick sends a new event every time it moves, so one push is many events.
func test_one_push_of_a_stick_turns_one_leaf() -> void:
	await _open()
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	for tilt: float in [0.6, 0.8, 1.0]:
		stick.axis_value = tilt
		await _between_frames()
		Input.parse_input_event(stick.duplicate())
		await wait_process_frames(3)
	await wait_seconds(0.4)
	assert_eq(_left_page(), "3")
	stick.axis_value = 0.0
	await _between_frames()
	Input.parse_input_event(stick.duplicate())
	await wait_process_frames(3)


func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	for pressed: bool in [true, false]:
		event.pressed = pressed
		await _between_frames()
		Input.parse_input_event(event.duplicate())
		await wait_process_frames(1)


func test_an_arrow_as_the_book_shuts_leaves_it_shutting() -> void:
	await _open()
	await _press(&"book")
	await _press(&"ui_right")
	await wait_seconds(0.6)
	assert_false(_book.visible)


func test_tab_as_the_book_shuts_opens_it_again() -> void:
	await _open()
	await _press(&"book")
	await _press(&"book")
	await wait_seconds(0.6)
	assert_true(_book.visible)
	assert_eq(_left_page(), "1", "with its writing back")


func test_a_page_shown_as_the_book_shuts_stays_open() -> void:
	await _open()
	await _press(&"book")
	_book.show_page("contents")
	await wait_seconds(0.6)
	assert_true(_book.visible)
