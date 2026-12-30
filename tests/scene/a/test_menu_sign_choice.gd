extends GutTest

## While a drawn sign flares, its choice is the one made: nothing else can be chosen (#300).

const MENU_SCENE := preload("res://scenes/menu.tscn")

var _window: SubViewport  # a screen of its own: GUT's panel lies over the test's and takes clicks
var _host: MatchHost
var _menu: Menu


func before_each() -> void:
	_window = SubViewport.new()
	_window.size = Vector2i(1280, 720)
	add_child(_window)
	_host = MatchHost.new()
	_window.add_child(_host)
	_menu = MENU_SCENE.instantiate()
	_menu.host = _host
	_host.current = _menu
	_host.add_child(_menu)
	await wait_until(func() -> bool: return _menu.get_node("Box").visible, 3.0)
	await wait_process_frames(3)


func after_each() -> void:
	_window.free()


func _find(named: String) -> Control:
	return _menu.find_child(named, true, false)


func _button(named: String) -> Button:
	return _find(named) as Button


func _click(button: Button) -> void:
	var at := button.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	_window.push_input(move, true)
	await wait_process_frames(2)
	for pressed: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = at
		click.global_position = at
		_window.push_input(click, true)
		await wait_process_frames(1)


func _enter() -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.physical_keycode = KEY_ENTER
		key.pressed = pressed
		_window.push_input(key)
		await wait_process_frames(1)


func _panels() -> Array[Node]:
	return _menu.find_children("*", "SettingsPanel", false, false)


func test_a_click_here_reaches_the_choice() -> void:
	await _click(_button("Settings"))
	assert_eq(_panels().size(), 1, "(else the tests below prove nothing)")


func test_a_click_elsewhere_while_a_sign_flares_is_nothing() -> void:
	var pressed := [false]
	var settings := _button("Settings")
	settings.pressed.connect(func() -> void: pressed[0] = true)
	var other := _button("Library")
	var other_pressed := [false]
	other.pressed.connect(func() -> void: other_pressed[0] = true)
	# disconnect Library's scene-change listener for this check
	for conn: Dictionary in other.pressed.get_connections():
		if (conn["callable"] as Callable).get_object() == _menu:
			other.pressed.disconnect(conn["callable"])
	_menu._choose(settings)
	await _click(other)
	assert_false(other_pressed[0], "another choice does not fire over the drawn choice")
	await wait_until(func() -> bool: return _panels().size() == 1, 3.0)
	assert_true(pressed[0], "and the drawn choice is made")


func test_enter_while_a_sign_flares_is_nothing() -> void:
	var settings := _button("Settings")
	var other := _button("Library")
	var other_pressed := [false]
	for conn: Dictionary in other.pressed.get_connections():
		if (conn["callable"] as Callable).get_object() == _menu:
			other.pressed.disconnect(conn["callable"])
	other.pressed.connect(func() -> void: other_pressed[0] = true)
	other.grab_focus()
	await wait_process_frames(2)
	_menu._choose(settings)
	await _enter()
	assert_false(other_pressed[0], "Enter on another choice does not fire while a sign flares")
	await wait_until(func() -> bool: return _panels().size() == 1, 3.0)
	assert_eq(_panels().size(), 1)


func test_the_choices_work_again_when_the_drawn_one_stays_on_the_page() -> void:
	var settings := _button("Settings")
	_menu._choose(settings)
	await wait_until(func() -> bool: return _panels().size() == 1, 3.0)
	assert_eq(_panels().size(), 1, "Settings was chosen")
	(_panels()[0] as SettingsPanel).close()
	await wait_process_frames(3)
	assert_eq(_panels().size(), 0)
	await _click(settings)
	assert_eq(_panels().size(), 1, "and can be clicked again")
	(_panels()[0] as SettingsPanel).close()
	await wait_process_frames(3)
	settings.grab_focus()
	await _enter()
	assert_eq(_panels().size(), 1, "and pressed with Enter")
