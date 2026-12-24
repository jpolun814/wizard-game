extends "res://tests/support/brain_test.gd"

## How far an AI wizard expects a wave to carry it, against the ride itself (#330).

const TILE := 32
const ROWS := 40
const COLUMNS := 60
const UP := -70  # the row the ground's map begins at: well over the room
const START := 4  # the column it rides from
# (over level ground the plan leaves off the last two columns, and the wave runs out in part of one)
const NEAR := TILE * 2.5

var _body: StaticBody2D
var _limits: Array  # of the room's camera, which every wizard's view keeps to


func after_each() -> void:
	_body.free()
	_limit_view(_limits)
	super.after_each()


func before_each() -> void:
	await super.before_each()
	var camera: Camera2D = _lab.get_tree().get_first_node_in_group("game_camera")
	_limits = [camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom]
	_limit_view([0, UP * TILE, COLUMNS * TILE, (UP + ROWS) * TILE])


func _limit_view(to: Array) -> void:
	var camera: Camera2D = _lab.get_tree().get_first_node_in_group("game_camera")
	camera.limit_left = to[0]
	camera.limit_top = to[1]
	camera.limit_right = to[2]
	camera.limit_bottom = to[3]


## Ground whose top is so many tiles up at each column, as rock and as the map of it.
func _ground(up_at: Callable) -> void:
	var cells := TileGrid.new(Vector2i(COLUMNS, ROWS))
	var outline := PackedVector2Array([Vector2(0.0, (UP + ROWS) * TILE)])
	for x in COLUMNS:
		var up: float = up_at.call(x)
		for y in range(30 - roundi(up), ROWS):
			cells.put(Vector2i(x, y), ArenaGen.STONE)
		outline.append(Vector2((x + 0.5) * TILE, (UP + 30 - up) * TILE))
	outline.append(Vector2(COLUMNS * TILE, (UP + ROWS) * TILE))
	_body = StaticBody2D.new()
	_body.add_to_group("ground_bodies")
	var form := CollisionPolygon2D.new()
	form.polygon = outline
	_body.add_child(form)
	_lab.add_child(_body)
	var nav := WorldNav.new()
	nav.origin = Vector2i(0, UP)
	nav.build(cells, ROWS - 1)
	nav.ground_is(cells, ROWS - 1, {}, [])
	_me.nav = nav
	for x in range(-1, 8):
		for y in range(-12, 0):
			_brain.explore.seen[Vector2i(x, y)] = true
	for x in COLUMNS:
		for y in ROWS:
			_brain.explore.rock[Vector2i(x, y + UP)] = cells.data[y * COLUMNS + x] != 0
	_lab.player.set_physics_process(false)  # (or it falls out of the room while this goes on)
	_me.global_position = Vector2((START + 0.5) * TILE, (UP + 30) * TILE)


## How far the plan has the wave carry it, and how far it does, in pixels.
func _rides() -> Vector2:
	var surf: Spell = SpellData.spells["Tide Surf"]
	var spells := PlanSpells.new()
	spells.learn([surf], func(_s: Spell) -> float: return 0.3, 0.0, 200.0, Wizard.SPEED, {})
	_me.eyes.snap()
	var from := Vector2i(START, UP + 29)
	var map := MoveWorld.ground_seen(_brain.go, from, from + Vector2i(40, 0))
	var end := PlanRide.of(map, [], 0, from, 1, spells.rides[0])
	_me.brain = null
	_me.set_physics_process(true)
	await wait_physics_frames(5)
	var began := _me.global_position.x
	_lab.spawn_spell("Tide Surf", "directional", _me.center(), 0.0, {}, _me)
	await wait_physics_frames(2)
	var most := 0.0
	for _k in 200:
		most = maxf(most, _me.global_position.x - began)
		if _me.surf_time <= 0.0:
			break
		await wait_physics_frames(1)
	return Vector2(float(end.get("k", 0)) * TILE, most)


func test_the_ride_it_expects_is_the_ride_there_is() -> void:
	for row: Array in [["the level", func(_x: int) -> float: return 0.0],
			["a gentle climb", func(x: int) -> float: return maxf(x - 8, 0.0) * 0.25],
			["a steeper one", func(x: int) -> float: return maxf(x - 8, 0.0) * 0.5],
			["a step up", func(x: int) -> float: return 1.0 if x > 14 else 0.0],
			["the way down", func(x: int) -> float: return -maxf(x - 8, 0.0) * 0.2]]:
		_ground(row[1])
		var went: Vector2 = await _rides()
		gut.p("over %s: expected %.0f, rode %.0f" % [row[0], went.x, went.y])
		assert_almost_eq(went.x, went.y, NEAR, "over " + row[0])
		_body.free()
		_me.free()
		await before_each()
	_ground(func(_x: int) -> float: return 0.0)


func test_it_expects_a_wall_it_sees_to_end_the_ride() -> void:
	_ground(func(_x: int) -> float: return 0.0)
	var wall := StoneWall.new()
	wall.wall_length = 120.0
	wall.wall_texture = _lab.earth_texture()
	_lab.add_child(wall)
	wall.setup("Stone Wall", _me.global_position + Vector2(300.0, 4.0), -PI * 0.5)
	await wait_seconds(0.8)
	var went: Vector2 = await _rides()
	gut.p("against a wall: expected %.0f, rode %.0f" % [went.x, went.y])
	assert_almost_eq(went.x, went.y, NEAR)
	wall.free()
