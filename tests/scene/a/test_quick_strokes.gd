extends GutTest

## What a person does between two looks at their keys and mouse is not lost: a stroke pressed, drawn
## and let go while the game hitched is on the records and read like any other (#459).

var _lab: Lab
var _read := []  # each stroke the hand read, as [buttons, points]
var _tick := 0


## A hand whose cursor is the last mouse event's (a headless game has no pointer to ask).
class Pointed extends PersonInput:
	var at := Vector2.ZERO

	func pointer() -> Vector2:
		return at


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)
	_lab.player.set_physics_process(false)
	_lab.player.set_process(false)  # (the frames drawn are the test's to say)
	_lab.caster.stroke_read.connect(func(mask: int, points: PackedVector2Array, _g: String,
		_s: float) -> void: _read.append([mask, points.duplicate()]))


func after_all() -> void:
	TestStage.close(_lab)


func before_each() -> void:
	_lab.player.keys = Pointed.new(_lab.player)
	_lab.player.chant_box.cancel()
	_lab.caster.clear_stroke()
	_take(InputRecord.new())
	_read = []


## Events in the order made and handed to the game all at once, as after a hitch.
func _hand_over(events: Array) -> void:
	var to_window := get_tree().root.get_final_transform()
	for event: InputEvent in events:
		if event is InputEventMouse:
			event.position = to_window * (event as InputEventMouse).position
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func _button(at: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var click := InputEventMouseButton.new()
	click.button_index = button
	click.position = at
	click.pressed = down
	(_lab.player.keys as Pointed).at = at
	return click


func _motion(at: Vector2) -> InputEventMouseMotion:
	var move := InputEventMouseMotion.new()
	move.position = at
	(_lab.player.keys as Pointed).at = at
	return move


func _key(code: Key, down: bool) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	key.pressed = down
	return key


## The way round a circle, from its right side.
func _circle() -> Array:
	var way := []
	for i in 33:
		way.append(Vector2(500.0, 300.0) + Vector2.from_angle(TAU * i / 32.0) * 80.0)
	return way


func _stroke(way: Array, button := MOUSE_BUTTON_LEFT) -> Array:
	var events: Array = [_button(way[0], true, button)]
	for at: Vector2 in way.slice(1):
		events.append(_motion(at))
	events.append(_button(way[-1], false, button))
	return events


## A record as a server would have it, taken by the hand.
func _take(record: InputRecord) -> void:
	_lab.player.pad.take(NetInput.decode(NetInput.encode([record]))[0])
	WizardHand.use_chant_box(_lab.player)
	WizardHand.read_hand(_lab.player)


func _ticks(count: int) -> Array[InputRecord]:
	var made: Array[InputRecord] = []
	for i in count:
		_tick += 1
		made.append(_lab.player.keys.record(_tick))
		_take(made[-1])
	return made


func test_a_stroke_done_between_two_looks_is_read_as_one_drawn_over_many() -> void:
	var way := _circle()
	# drawn at an ordinary pace: a frame and a tick for each step
	_hand_over([_button(way[0], true)])
	for at: Vector2 in way:
		_hand_over([_motion(at)])
		_lab.player.keys.sample()
		_ticks(1)
	_hand_over([_button(way[-1], false)])
	_ticks(2)
	_hand_over(_stroke(way))
	_ticks(3)
	assert_eq(_read.size(), 2, "both were read")
	if _read.size() == 2:
		assert_eq(_read[1][0], _read[0][0], "the same buttons")
		var slow: PackedVector2Array = _read[0][1]
		var quick: PackedVector2Array = _read[1][1]
		assert_eq(quick.size(), slow.size())
		for i in mini(slow.size(), quick.size()):
			assert_almost_eq(quick[i], slow[i], Vector2(0.01, 0.01), "point %d" % i)


func test_two_buttons_one_after_the_other_are_one_stroke_of_both() -> void:
	var from := Vector2(400.0, 300.0)
	var to := Vector2(600.0, 300.0)
	_hand_over([_button(from, true), _button(from, true, MOUSE_BUTTON_RIGHT), _motion(to),
		_button(to, false), _button(to, false, MOUSE_BUTTON_RIGHT)])
	_ticks(4)
	assert_eq(_read.map(func(stroke: Array) -> int: return stroke[0]),
		[SpellData.LEFT | SpellData.RIGHT])


func test_two_quick_strokes_are_two() -> void:
	var across := [Vector2(400.0, 300.0), Vector2(600.0, 300.0)]
	var down := [Vector2(500.0, 200.0), Vector2(500.0, 400.0)]
	_hand_over(_stroke(across) + _stroke(down, MOUSE_BUTTON_RIGHT))
	_ticks(6)
	assert_eq(_read.map(func(stroke: Array) -> int: return stroke[0]),
		[SpellData.LEFT, SpellData.RIGHT])


func test_a_click_done_between_two_looks_is_down_for_one_record() -> void:
	var at := Vector2(500.0, 300.0)
	_hand_over([_button(at, true), _button(at, false)])
	assert_eq(_ticks(3).map(func(rec: InputRecord) -> int: return rec.buttons),
		[SpellData.LEFT, 0, 0], "what a bear's claw is struck by")


func test_the_way_drawn_during_a_hitch_with_the_button_held_is_kept() -> void:
	_hand_over([_button(Vector2(400.0, 300.0), true)])
	_ticks(1)
	_lab.player.keys.sample(Time.get_ticks_msec() - 500)  # (the last frame drawn was long ago)
	_ticks(1)
	_hand_over([_motion(Vector2(450.0, 250.0)), _motion(Vector2(500.0, 300.0))])
	assert_eq(_ticks(1)[0].cursor.size(), 2)
	# in an ordinary frame the one look at the cursor stands for the motions, as before
	_lab.player.keys.sample()
	_ticks(1)
	_hand_over([_motion(Vector2(520.0, 300.0)), _motion(Vector2(540.0, 300.0))])
	_lab.player.keys.sample()
	assert_eq(_ticks(1)[0].cursor.size(), 1)
	_hand_over([_button(Vector2(540.0, 300.0), false)])
	_ticks(1)


func test_a_stroke_of_an_ordinary_pace_gets_no_points_of_its_events() -> void:
	# pressed, drawn over two frames and let go, with several motions beside each change: the points
	# are the looks at the cursor and nothing else, as before
	_hand_over([_button(Vector2(400.0, 300.0), true), _motion(Vector2(420.0, 300.0))])
	_lab.player.keys.sample()
	var cursors := [_ticks(1)[0].cursor.size()]
	_hand_over([_motion(Vector2(440.0, 300.0)), _motion(Vector2(470.0, 300.0))])
	_lab.player.keys.sample()
	cursors.append(_ticks(1)[0].cursor.size())
	_hand_over([_motion(Vector2(480.0, 300.0)), _button(Vector2(500.0, 300.0), false)])
	_lab.player.keys.sample()
	cursors.append(_ticks(1)[0].cursor.size())
	assert_eq(cursors, [1, 1, 0])
	assert_eq(_read.size(), 1)


func test_a_flick_over_two_frames_with_no_tick_between_is_read() -> void:
	_hand_over([_button(Vector2(400.0, 300.0), true)])
	_lab.player.keys.sample()
	_hand_over([_motion(Vector2(500.0, 300.0)), _button(Vector2(600.0, 300.0), false)])
	_lab.player.keys.sample()
	_ticks(3)
	assert_eq(_read.size(), 1)


func test_a_long_way_goes_on_as_many_records_as_a_packet_can_carry() -> void:
	var way := []
	for i in NetInput.POINTS_PER_RECORD * 3:
		way.append(Vector2(100.0 + i * 3.0, 300.0))
	_hand_over(_stroke(way))
	var made := _ticks(5)
	var carried := 0
	for rec in made:
		assert_lte(rec.cursor.size(), NetInput.POINTS_PER_RECORD)
		carried += rec.cursor.size()
	assert_eq(carried, way.size() + 1, "every point, the release among them")
	assert_eq(_read.size(), 1)
	var full: InputRecord = made[0].duplicate()
	full.tick = 2147483647
	assert_not_null(NetInput.decode(NetInput.encode([full, full, full, full])),
		"four such records fit the server's limit on a packet")


func test_a_click_on_the_screen_among_strokes_is_no_stroke() -> void:
	var box := _lab.hud.stamina_bar.get_global_rect()
	_lab.caster.blocked_rects = [box]
	var across := [Vector2(400.0, 300.0), Vector2(600.0, 300.0)]
	_hand_over(_stroke(across)
		+ _stroke([box.get_center(), box.get_center() + Vector2(0.0, 40.0)]))
	_ticks(5)
	assert_eq(_read.size(), 1, "the one drawn in the world")


func test_a_click_on_a_menu_is_not_played_once_it_has_shut() -> void:
	_lab.player.movement_enabled = false  # (what the arena does under a network game's menu)
	_hand_over(_stroke([Vector2(400.0, 300.0), Vector2(600.0, 300.0)]))
	_lab.player.movement_enabled = true
	assert_eq(_ticks(2).map(func(rec: InputRecord) -> int: return rec.buttons), [0, 0])


func test_a_stroke_not_yet_on_a_record_goes_with_the_window() -> void:
	_hand_over(_stroke([Vector2(400.0, 300.0), Vector2(600.0, 300.0)]))
	_lab.player.keys.lose_hands()
	_ticks(3)
	assert_eq(_read, [])


func test_enter_pressed_after_a_stroke_does_not_put_it_out() -> void:
	_hand_over(_stroke([Vector2(400.0, 300.0), Vector2(600.0, 300.0)]))
	_lab.player.keys.ask_to_chant()
	var made := _ticks(3)
	assert_eq(_read.size(), 1)
	assert_eq(made.map(func(rec: InputRecord) -> bool: return rec.enter), [false, false, true])


func test_a_punch_a_drop_and_a_climb_tapped_between_two_looks_are_done_once() -> void:
	_hand_over([_key(KEY_P, true), _key(KEY_P, false), _key(KEY_S, true), _key(KEY_S, false),
		_key(KEY_W, true), _key(KEY_W, false)])
	var made := _ticks(1)[0]
	assert_true(made.punch, "P")
	assert_true(made.drop, "S")
	assert_true(made.climb, "W")
	await wait_physics_frames(1)
	made = _ticks(1)[0]
	assert_false(made.punch or made.drop or made.climb, "once")
