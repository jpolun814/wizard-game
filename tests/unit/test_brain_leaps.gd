extends "res://tests/support/brain_test.gd"

## A leap comes down on the tile its way goes to, however short it is, and legs that have come down
## somewhere else get back to their way (#422).

const TILE := 32
const ROW := -40  # (well over the room, with nothing else about)
const LONG := 600  # ticks: far more than any of these takes


## A mind that does nothing but walk its route, as BrainTravel presses the pad, and never looks for
## another way.
class Walker extends WizardBrain:
	var came_down := INF  # where its feet first were on the floor again after leaving it
	var _left := false

	func think(delta: float) -> void:
		if not wizard.is_on_floor():
			_left = true
		elif _left and came_down == INF:
			came_down = wizard.global_position.x
		var steer := route.steer(wizard, delta)
		WizardMotion.walk(wizard, float(steer["dir"]) * float(steer["speed"]))
		if steer["jump"] and wizard.is_on_floor():
			wizard.pad.jump()


var _blocks: Array[Node] = []


func after_each() -> void:
	for block: Node in _blocks:
		block.free()
	_blocks.clear()
	super()


## Solid ground over these tiles: from column `left` up to `right`, from row `top` down to `under`.
func _block(left: int, right: int, top: int, under: int) -> void:
	var body := StaticBody2D.new()
	var form := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(right - left, under - top) * TILE
	form.shape = shape
	form.position = Vector2(left + right, top + under) * TILE * 0.5
	body.add_child(form)
	_lab.add_child(body)
	_blocks.append(body)


## A floor that ends with column 0, a pit of so many tiles, a floor so many tiles higher that goes
## on for `long` tiles, and a wall at its end. The way goes from column -2 to the first tile of the
## far floor.
func _setting(gap: int, rise: int, long: int, set_up := Callable()) -> Walker:
	_lab.player.set_physics_process(false)  # (or it falls out of the room while this goes on)
	_block(-20, 1, ROW + 1, ROW + 5)
	_block(1 + gap, 1 + gap + long, ROW + 1 - rise, ROW + 12)
	_block(1 + gap + long, 3 + gap + long, ROW - 12, ROW + 12)
	var body := _wizard_at(Vector2(-1.5 * TILE, (ROW + 1) * TILE))
	body.set_physics_process(true)
	await wait_physics_frames(5)
	if set_up.is_valid():
		set_up.call(body)
	var mind := Walker.new(body)
	var path: Array[Vector2i] = [Vector2i(-2, ROW), Vector2i(-1, ROW), Vector2i(0, ROW),
		Vector2i(1 + gap, ROW - rise)]
	mind.route.set_path(path)
	body.brain = mind
	return mind


func _run(mind: Walker) -> int:
	var ticks := 0
	while ticks < LONG and not mind.route.done():
		await get_tree().physics_frame
		ticks += 1
	return ticks


func _check(gap: int, rise: int, long: int, set_up := Callable()) -> void:
	var said := "over %d, up %d, %d of floor to the wall" % [gap, rise, long]
	var mind: Walker = await _setting(gap, rise, long, set_up)
	var ticks: int = await _run(mind)
	var goal := (1.5 + gap) * TILE
	var down := mind.came_down
	assert_true(mind.route.done(), "it came to the tile: " + said)
	assert_almost_eq(down, goal, float(TILE), "it came down on the tile: " + said)
	gut.p("%s: %d ticks, came down %d px from the middle of the tile" % [said, ticks,
		roundi(down - goal) if down < INF else 9999])
	mind.wizard.free()
	for block: Node in _blocks:
		block.free()
	_blocks.clear()


func test_a_short_leap_beside_a_wall_reaches_its_tile() -> void:
	for gap: int in [2, 3, 5]:
		await _check(gap, 0, 2)


func test_leaps_up_and_down_come_down_on_their_tile() -> void:
	for row: Array in [[0, 2], [0, 3], [1, 2], [2, 2], [4, -3], [3, 3], [7, 0]]:
		await _check(row[0], row[1], 3)


func test_a_slowed_and_a_hurried_body_come_down_on_their_tile() -> void:
	await _check(2, 0, 3, func(body: Wizard) -> void: body.haste_time = 1000.0)
	await _check(2, 0, 3, func(body: Wizard) -> void: body.slow_time = 1000.0)


## Knocked past its landing, it comes down against the wall: it walks back, with no hop.
func test_thrown_past_its_landing_against_a_wall_it_gets_back() -> void:
	var mind: Walker = await _setting(3, 0, 4)
	var body := mind.wizard
	for _k in LONG:
		await get_tree().physics_frame
		if not body.is_on_floor() and body.global_position.x > TILE * 2.0:
			break
	body.global_position.x = TILE * 7.6  # (the wall is at 8)
	var ticks: int = await _run(mind)
	assert_true(mind.route.done(), "it came to the tile")
	gut.p("back from the wall in %d ticks" % ticks)
	body.free()
