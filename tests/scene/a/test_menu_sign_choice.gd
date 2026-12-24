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
	_menu._choose(_button("Multiplayer"))
	await _click(_button("Settings"))
	assert_eq(_panels().size(), 0, "the settings do not open over the drawn choice")
	await wait_until(func() -> bool: return _menu.get_node("Box/Multi").visible, 3.0)
	assert_true(_menu.get_node("Box/Multi").visible, "and the drawn choice is made")


func test_enter_while_a_sign_flares_is_nothing() -> void:
	var settings := _button("Settings")
	settings.grab_focus()
	await wait_process_frames(2)
	_menu._choose(_button("Multiplayer"))
	await _enter()
	assert_eq(_panels().size(), 0)
	await wait_until(func() -> bool: return _menu.get_node("Box/Multi").visible, 3.0)
	assert_true(_menu.get_node("Box/Multi").visible)


func test_the_choices_work_again_when_the_drawn_one_stays_on_the_page() -> void:
	# an empty address: Join answers with a line and the page stays
	_menu.get_node("Box").visible = false
	_menu._show_page(_menu.get_node("Box/Multi"), _button("Host"), true)
	await wait_until(func() -> bool: return _menu.get_node("Box").visible, 3.0)
	await wait_process_frames(3)
	var join := _button("Join")
	(_find("Address") as LineEdit).text = ""
	_menu._choose(join)
	await wait_seconds(0.6)
	assert_ne(_menu.get_node("Box/Status").text, "", "Join was chosen")
	_menu.get_node("Box/Status").text = ""
	await wait_process_frames(3)  # the line leaves the page, and the choices move
	await _click(join)
	assert_ne(_menu.get_node("Box/Status").text, "", "and can be clicked again")
	_menu.get_node("Box/Status").text = ""
	join.grab_focus()
	await _enter()
	assert_ne(_menu.get_node("Box/Status").text, "", "and pressed with Enter")
