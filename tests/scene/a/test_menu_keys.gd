extends GutTest

const MENU_SCENE := preload("res://scenes/menu.tscn")

var _host: MatchHost
var _menu: Menu


func before_each() -> void:
	_host = MatchHost.new()
	add_child(_host)
	_menu = MENU_SCENE.instantiate()
	_menu.host = _host
	_host.current = _menu
	_host.add_child(_menu)
	# the choices are not there to be reached until the book has fallen open
	await wait_until(func() -> bool: return _menu.get_node("Box").visible, 3.0)


func after_each() -> void:
	_host.free()


func test_the_keyboard_stays_on_the_settings_page_while_it_is_open() -> void:
	var settings: Button = _menu.find_child("Settings", true, false)
	settings.grab_focus()
	settings.pressed.emit()
	await wait_process_frames(3)
	var panel: SettingsPanel = _menu.find_children("*", "SettingsPanel", false, false)[0]
	var done := get_viewport().gui_get_focus_owner()
	assert_true(done != null and panel.is_ancestor_of(done), "the page takes the keyboard")
	var reached := {}
	var waiting: Array[Control] = [done]
	while not waiting.is_empty():
		var at: Control = waiting.pop_back()
		if at == null or reached.has(at):
			continue
		reached[at] = true
		waiting.append(at.find_next_valid_focus())
		waiting.append(at.find_prev_valid_focus())
		for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			waiting.append(at.find_valid_focus_neighbor(side))
	var outside := reached.keys().filter(func(c: Control) -> bool: return not panel.is_ancestor_of(c))
	assert_eq(outside.map(func(c: Control) -> String: return c.name), [],
		"Tab and the arrows reach nothing behind the page")
	panel.close()
	await wait_process_frames(2)
	assert_eq(get_viewport().gui_get_focus_owner(), settings as Control, "back on the choice")
	assert_ne(settings.find_next_valid_focus(), null, "and the menu takes the keyboard again")
	assert_ne(settings.find_next_valid_focus(), settings as Control)


## The first button takes the keyboard a moment after the menu is made, and a menu can be gone by
## then: it may not call on one that was freed, or taken out of the tree, in its first frame.
func test_a_menu_gone_in_its_first_frame_raises_no_error() -> void:
	for freed: bool in [true, false]:
		var menu: Menu = MENU_SCENE.instantiate()
		menu.host = _host
		_host.add_child(menu)
		if freed:
			menu.free()
		else:
			_host.remove_child(menu)
		await wait_process_frames(2)
		if not freed:
			menu.free()
	assert_true(is_instance_valid(_menu), "(GUT fails the test on an engine error)")
