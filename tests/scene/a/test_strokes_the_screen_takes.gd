extends GutTest

## A stroke is not cast by opening the chant box or the menu under it, and a press that begins on
## the screen's own parts is not a stroke.

var _lab: Lab
var _read := []


func before_each() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)
	_read = []
	_lab.player.set_physics_process(false)
	_lab.caster.cast_resolved.connect(func(spell: String, _t: String, _o: Vector2, _a: float,
		_i: Dictionary) -> void: _read.append(spell))
	_lab.caster.misfired.connect(func() -> void: _read.append("misfire"))


func after_each() -> void:
	Input.action_release("school_left")
	TestStage.close(_lab)


## One tick of the person's hand, as the wizard takes it, with what came over the wire when asked.
func _tick(record: InputRecord, wired: bool) -> void:
	var taken := record
	if wired:
		taken = NetInput.decode(NetInput.encode([record]))[0]
	_lab.player.pad.take(taken)
	WizardHand.use_chant_box(_lab.player)
	WizardHand.read_hand(_lab.player)


func _held(x: float, enter := false) -> InputRecord:
	var record := InputRecord.new()
	record.buttons = SpellData.LEFT
	var at := _lab.player.center() + Vector2(x, 0.0)
	record.cursor = PackedVector2Array([at, at + Vector2(30.0, 0.0)])
	record.enter = enter
	return record


func test_enter_in_the_middle_of_a_stroke_puts_it_out() -> void:
	for wired: bool in [false, true]:
		_read = []
		_tick(InputRecord.new(), wired)
		_tick(_held(0.0), wired)
		assert_true(_lab.caster.is_drawing())
		_tick(_held(40.0, true), wired)
		assert_true(_lab.player.chant_box.open)
		assert_false(_lab.caster.is_drawing())
		assert_eq(_read, [], "nothing is cast and nothing misfires")
		_lab.player.chant_box.cancel()
		_tick(_held(80.0), wired)
		assert_false(_lab.caster.is_drawing(), "the same press does not begin again")
		_tick(InputRecord.new(), wired)
		_tick(_held(0.0), wired)
		assert_true(_lab.caster.is_drawing(), "a new press draws")
		_lab.caster.clear_stroke()
		_tick(InputRecord.new(), wired)


func test_the_menu_over_a_stroke_puts_it_out() -> void:
	for wired: bool in [false, true]:
		_read = []
		_tick(_held(0.0), wired)
		_tick(_held(40.0), wired)
		Input.action_press("school_left")
		_lab.player.movement_enabled = false  # (what the arena does under a network game's menu)
		_tick(_lab.player.keys.record(1), wired)
		assert_false(_lab.caster.is_drawing())
		assert_eq(_read, [])
		_lab.player.movement_enabled = true
		Input.action_release("school_left")
		_tick(InputRecord.new(), wired)


## The pointer is moved, as the window tells of it.
func _away(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	_send(move)


## The left button going down or up with the pointer there.
func _mouse(at: Vector2, down: bool) -> void:
	_away(at)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = at
	click.global_position = at
	click.pressed = down
	_send(click)


## Handed to the game once, as the window hands it: the position in the window's own pixels.
func _send(event: InputEventMouse) -> void:
	event.position = get_tree().root.get_final_transform() * event.position
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_a_press_begun_on_the_screen_is_never_a_stroke() -> void:
	_lab.revealed["minimap"] = true
	await wait_process_frames(3)
	var rects := _lab.caster.blocked_rects
	var map := rects[rects.size() - 1]
	var world := get_viewport().get_visible_rect().size * 0.5
	_mouse(map.get_center(), true)  # (the click hides the map itself)
	_lab.revealed["minimap"] = false  # (what the click does: GUT's own panel lies over the map here)
	await wait_process_frames(3)
	_away(world)
	assert_eq(_lab.player.keys.record(1).buttons, 0, "the press is still the screen's")
	_away(world + Vector2(40.0, 0.0))
	assert_eq(_lab.player.keys.record(2).buttons, 0)
	_mouse(world, false)
	assert_eq(_lab.player.keys.record(3).buttons, 0)
	_mouse(world, true)
	assert_eq(_lab.player.keys.record(4).buttons, SpellData.LEFT, "a press in the world draws")
	_mouse(map.get_center(), true)
	assert_eq(_lab.player.keys.record(5).buttons, SpellData.LEFT, "and goes on over the screen")
	_mouse(world, false)


## Another window taken in the middle of a stroke lets the buttons go by itself (the engine releases
## every action), and a menu that stops the world hides the button being let go: neither casts.
func test_a_stroke_left_for_another_window_or_the_pause_menu_is_put_out() -> void:
	for paused: bool in [false, true]:
		_read = []
		# (a press of the real button: the engine lets go of those, not of `Input.action_press`)
		var press := InputEventMouseButton.new()
		press.button_index = MOUSE_BUTTON_LEFT
		press.pressed = true
		Input.parse_input_event(press)
		Input.flush_buffered_events()
		assert_eq(PersonInput.held_buttons(), SpellData.LEFT)
		_tick(_held(0.0), false)
		_tick(_held(40.0), false)
		assert_true(_lab.caster.is_drawing())
		if paused:
			_lab.hud.toggle_pause()
			assert_true(get_tree().paused)
			Input.action_release("school_left")
			_lab.hud.toggle_pause()
		else:
			get_tree().notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
			assert_eq(PersonInput.held_buttons(), 0, "the engine has let the button go")
		_tick(_lab.player.keys.record(1), false)
		assert_false(_lab.caster.is_drawing())
		assert_eq(_read, [], "after the menu" if paused else "after another window")
		_tick(_lab.player.keys.record(2), false)
		_tick(_held(0.0), false)
		assert_true(_lab.caster.is_drawing(), "a new press draws")
		_lab.caster.clear_stroke()
		_tick(InputRecord.new(), false)
	get_tree().notification(NOTIFICATION_APPLICATION_FOCUS_IN)
