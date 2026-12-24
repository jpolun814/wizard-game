extends "res://tests/support/brain_test.gd"

## What the legs of an AI wizard can do now, and the way it takes for it (#325).

const TILE := 32
const ROW := -40  # (well over the room, with nothing else about)


## Two floors with a gap of so many tiles between them, the far one so many tiles higher. The first
## ends at column 0.
func _floors(gap: int, rise := 0) -> StaticBody2D:
	var body := StaticBody2D.new()
	for side in 2:
		var form := CollisionShape2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(20 * TILE, 4 * TILE)
		form.shape = shape
		form.position = (Vector2(1 - 10, ROW + 3) if side == 0
			else Vector2(1 + gap + 10, ROW + 3 - rise)) * TILE
		body.add_child(form)
	_lab.add_child(body)
	return body


## A mind that does nothing but walk its route, and notes how that went.
class Walker extends WizardBrain:
	var left_with := -1.0  # its stamina in the last tick before it left the floor
	var fell := false
	var _had := 0.0

	func think(delta: float) -> void:
		if left_with < 0.0 and not wizard.is_on_floor() and not route.done():
			left_with = _had
		_had = wizard.stamina
		var steer := route.steer(wizard, delta)
		fell = fell or steer.has("fell")
		WizardMotion.walk(wizard, float(steer["dir"]) * float(steer["speed"]))
		if steer["jump"] and wizard.is_on_floor():
			wizard.pad.jump()


## Sends a body from column -2 over the gap, and gives back the mind that walked it. `set_up` is
## done to the body before it sets out.
func _crosses(gap: int, rise: int, set_up: Callable) -> Walker:
	_lab.player.set_physics_process(false)  # (or it falls out of the room while this goes on)
	var floors := _floors(gap, rise)
	var body := _wizard_at(Vector2(-1.5 * TILE, (ROW + 1) * TILE))
	body.set_physics_process(true)
	await wait_physics_frames(5)
	set_up.call(body)
	var mind := Walker.new(body)
	var path: Array[Vector2i] = [Vector2i(-2, ROW), Vector2i(-1, ROW), Vector2i(0, ROW),
		Vector2i(1 + gap, ROW - rise)]
	mind.route.set_path(path)
	body.brain = mind
	for _k in 150:
		await wait_physics_frames(1)
		if mind.route.done():
			break
	body.free()
	floors.free()
	return mind


func test_it_waits_at_the_edge_for_the_stamina_to_leap() -> void:
	var went: Walker = await _crosses(3, 0, func(body: Wizard) -> void: body.stamina = 2.0)
	assert_true(went.route.done(), "it came over")
	assert_false(went.fell, "it fell short")
	assert_gt(went.left_with, Wizard.JUMP_COST - 0.01, "stamina when it left the edge")


## A step a little too sheer to walk is hopped up, which takes the same.
func test_it_waits_under_a_step_for_the_stamina_to_hop() -> void:
	var went: Walker = await _crosses(0, 1, func(body: Wizard) -> void: body.stamina = 2.0)
	assert_true(went.route.done(), "it came up")


func _turn_to_stone(body: Wizard) -> void:
	body.golem.on = true
	body.golem.shown = true
	body.golem.set("_left", 100.0)


## The farthest leaps its way may hold for a golem are ones a golem makes.
func test_a_golem_makes_the_leaps_it_is_given() -> void:
	var most: Vector3i = GolemForm.leap()
	for row: Array in [[most.z - 1, 0], [most.z - 1, most.x]]:
		var went: Walker = await _crosses(row[0], row[1], _turn_to_stone)
		assert_true(went.route.done(), "over %d, up %d" % row)
		assert_false(went.fell, "over %d, up %d" % row)


## Ground with a pit so many tiles wide between column 20 and where it goes on, so many tiles up.
func _ground(gap: int, rise: int) -> WorldNav:
	var cells := TileGrid.new()
	cells.size = Vector2i(60, 40)
	cells.data = PackedByteArray()
	cells.data.resize(60 * 40)
	for x in 60:
		if x <= 20 or x > 20 + gap:
			for y in range(30 - (rise if x > 20 else 0), 40):
				cells.data[y * 60 + x] = 1
	var nav := WorldNav.new()
	nav.build(cells, 38)
	return nav


func test_a_golem_is_given_no_way_it_cannot_leap() -> void:
	for x in 5:
		for y in 5:
			_brain.explore.seen[Vector2i(x, y)] = true
	# gap, rise, whether a wizard goes over, whether a golem does
	for row: Array in [[6, 0, true, false], [2, 0, true, true], [0, 3, true, false],
			[0, 1, true, true]]:
		_me.nav = _ground(row[0], row[1])
		var from := Vector2i(10, 29)
		var to := Vector2i(35, 29 - int(row[1]))
		var said := "over %d, up %d" % [row[0], row[1]]
		_me.golem.on = false
		assert_eq(not _brain.travel.known_path(from, to).is_empty(), row[2], "a wizard, " + said)
		_me.golem.on = true
		assert_eq(not _brain.travel.known_path(from, to).is_empty(), row[3], "a golem, " + said)
		_me.golem.on = false


## The way it was on was a wizard's.
func test_turning_to_stone_it_looks_for_its_way_again() -> void:
	_me.nav = _ground(6, 0)
	_brain._run_clocks(0.1)
	var path: Array[Vector2i] = [Vector2i(10, 29), Vector2i(11, 29)]
	_brain.goal = "explore"
	_brain.route.set_path(path)
	_brain._run_clocks(0.1)
	assert_false(_brain.route.done(), "it goes on")
	_me.golem.on = true
	_brain._run_clocks(0.1)
	assert_true(_brain.route.done(), "it is still on a wizard's way")
	assert_eq(_brain.go.ask(Vector2i(12, 29)), "none", "a golem draws nothing")
	_me.golem.on = false
