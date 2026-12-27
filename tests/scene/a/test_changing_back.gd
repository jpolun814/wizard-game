extends CreatureStage

## A bear is lower than a wizard and can be where one does not fit (#405): however the shape ends,
## the wizard comes back clear of the rock, and every machine has them in the same place.

const TICK := 1.0 / 60.0
const WAYS: Array[String] = ["time", "beaten in a tick", "shot", "faint", "sleep", "golem"]
const GAP := 64.0     # two tiles: the bear is 61 high, the wizard 74
const OUT := 18.0     # how far past the bear's middle the low roof ends

var _built: Array[Node] = []


func after_each() -> void:
	for node in _built:
		if is_instance_valid(node):
			node.free()
	_built.clear()
	await super.after_each()


func _bear(off := Vector2.ZERO) -> Wizard:
	var wizard := _wizard(off)
	_built.append(wizard)
	_step(wizard, 0.2)
	wizard.bear.begin()
	_step(wizard, 0.1)
	return wizard


func _step(wizard: Wizard, seconds: float) -> void:
	for k in roundi(seconds / TICK):
		WizardStep.tick(wizard, InputRecord.new(), TICK)
		wizard.status.advance(TICK)


func _rock(points: PackedVector2Array) -> void:
	var rock := StaticBody2D.new()
	var outline := CollisionPolygon2D.new()
	outline.polygon = points
	rock.add_child(outline)
	_lab.add_child(rock)
	_built.append(rock)


func _box(left: float, top: float, right: float, bottom: float) -> void:
	_rock(PackedVector2Array([Vector2(left, top), Vector2(right, top), Vector2(right, bottom),
		Vector2(left, bottom)]))


## A roof GAP over the floor the wizard stands on, over the bear's middle and `out` pixels past it
## toward `way`, with a wall close against its other end.
func _roof(wizard: Wizard, way: float, out := OUT) -> void:
	var at := wizard.global_position
	var low := at.y - GAP
	var ends := [at.x + way * out, at.x - way * 300.0]
	_box(ends.min(), low - 200.0, ends.max(), low)
	var wall := [at.x - way * 49.0, at.x - way * 90.0]
	_box(wall.min(), low, wall.max(), at.y)
	await wait_physics_frames(2)


func _clear(wizard: Wizard) -> bool:
	return ChangeBack._clear(wizard, "", wizard.global_position + Vector2.UP)


func _end(way: String, wizard: Wizard) -> void:
	match way:
		"time":
			wizard.bear.end()
		"beaten in a tick":
			WizardBody.lose_max(wizard, 5.0)
		"shot":
			wizard.collision_layer = 4
			EnemyBolt.fire(_lab, wizard.center() + Vector2(120.0 * wizard.facing, 0.0),
				wizard.center(), Color.WHITE, 10)
			for k in 40:
				await wait_physics_frames(1)
				if not wizard.bear.on:
					break
		"faint":
			wizard.faint()
		"sleep":
			WizardBody.fall_asleep(wizard)
		"golem":
			wizard.golem.begin()
	_step(wizard, TICK)


func test_every_way_back_finds_the_end_that_is_out() -> void:
	for way: String in WAYS:
		for out: float in [1.0, -1.0]:
			var wizard := _bear()
			await _roof(wizard, out)
			wizard.facing = out
			var from := wizard.global_position
			await _end(way, wizard)
			assert_false(wizard.bear.on, way)
			assert_true(_clear(wizard), "%s %d: clear of the rock" % [way, out])
			var moved := (wizard.global_position.x - from.x) * out
			assert_between(moved, OUT + 11.0, 37.0, "%s %d: under the end that is out" % [way, out])
			assert_almost_eq(wizard.global_position.y, from.y, 1.5, "%s: on the same floor" % way)
			_clear_away()
			await wait_physics_frames(2)


func _clear_away() -> void:
	for node in _built:
		if is_instance_valid(node):
			node.free()
	_built.clear()


func test_in_a_long_low_tunnel_they_come_out_at_the_nearer_mouth() -> void:
	for mouth: float in [1.0, -1.0]:
		var wizard := _bear()
		var at := wizard.global_position
		await _roof(wizard, mouth, 220.0)
		wizard.velocity = Vector2(90.0, 0.0)
		await _end("time", wizard)
		assert_true(_clear(wizard), "clear of the rock")
		assert_between((wizard.global_position.x - at.x) * mouth, 231.0, 260.0, "at the mouth")
		assert_almost_eq(wizard.global_position.y, at.y, 1.5)
		_clear_away()
		await wait_physics_frames(2)


func test_in_a_low_sloping_tunnel_they_come_out_of_it() -> void:
	# a floor that climbs one in sixteen and a roof 70 over it, both 260 long, shut at the low end
	var wizard := _bear()
	var at := wizard.global_position + Vector2(0.0, -200.0)
	var a := at + Vector2(-60.0, 3.75)
	var b := at + Vector2(200.0, -12.5)
	_rock(PackedVector2Array([a, b, b + Vector2(0.0, 80.0), a + Vector2(0.0, 80.0)]))
	_rock(PackedVector2Array([a + Vector2(0.0, -70.0), b + Vector2(0.0, -70.0),
		b + Vector2(0.0, -200.0), a + Vector2(0.0, -200.0)]))
	_box(a.x - 40.0, a.y - 200.0, a.x, a.y + 80.0)
	_box(b.x, b.y, b.x + 200.0, b.y + 80.0)  # level ground past the mouth
	await wait_physics_frames(2)
	wizard.global_position = at + Vector2(0.0, -6.0)
	_step(wizard, 0.3)
	assert_true(wizard.is_on_floor() and wizard.bear.on, "a bear in the tunnel")
	wizard.bear.end()
	_step(wizard, TICK)
	assert_true(_clear(wizard), "clear of the rock")
	assert_gt(wizard.global_position.x, b.x, "out of the mouth")


func test_a_persons_own_machine_has_them_where_the_server_does() -> void:
	var server := _bear()
	var own := _bear()  # (on the same spot: wizards do not meet each other)
	await _roof(server, 1.0)
	own.peer = Net.my_id()
	own.set_multiplayer_authority(2)
	var places: Array[Vector2] = []
	for run in 2:
		if run == 0:
			WizardBody.lose_max(server, 5.0)
			_step(server, 0.2)
		var told := WizardState.snapshot(server)
		own.predicted.clear()
		own.unacked.clear()
		for tick in range(1, 6):
			var record := InputRecord.new()
			record.tick = tick
			own.unacked.append(record)
		WizardPredict.reconcile(own, told, 0)
		assert_false(own.bear.on)
		assert_true(_clear(own), "clear of the rock")
		places.append(own.global_position)
	assert_almost_eq(places[0], server.global_position, Vector2.ONE, "as the server has them")
	assert_almost_eq(places[1], places[0], Vector2.ONE, "and a replay repeats it")


func test_the_same_state_gives_the_same_place() -> void:
	var places: Array[Vector2] = []
	for run in 2:
		var wizard := _bear()
		var at := wizard.global_position
		await _roof(wizard, 1.0, 220.0)
		await _end("time", wizard)
		places.append(wizard.global_position - at)
		_clear_away()
		await wait_physics_frames(2)
	assert_almost_eq(places[0], places[1], Vector2.ONE * 0.1)


func test_a_bear_that_ends_in_the_open_is_not_moved() -> void:
	var wizard := _bear()
	var at := wizard.global_position
	await _end("time", wizard)
	assert_almost_eq(wizard.global_position, at, Vector2.ONE * 0.1)


func test_under_a_stone_wall_cast_flat_over_a_bear() -> void:
	var wizard := _bear()
	var at := wizard.global_position
	var wall := StoneWall.new()
	wall.wall_length = 140.0
	wall.wall_texture = load("res://art/tiles/earth_cemetery.png")
	_lab.add_child(wall)
	_built.append(wall)
	# (flat, running back from just past the bear's middle, its underside GAP over the floor)
	wall.setup("Stone Wall", at + Vector2(OUT, -GAP - StoneWall.thickness * 0.5), PI)
	await wait_seconds(0.8)
	assert_true(wizard.bear.on, "the bear is under it")
	await _end("time", wizard)
	assert_true(_clear(wizard), "clear of the wall")
	assert_between(wizard.global_position.x - at.x, OUT + 11.0, 37.0, "out past its end")


func test_the_barrier_goes_round_the_body_shown() -> void:
	var wizard := _wizard(Vector2.ZERO)
	_built.append(wizard)
	_step(wizard, 0.2)
	for form: String in ["bear", "golem"]:
		if form == "bear":
			wizard.bear.begin()
		else:
			wizard.golem.begin()
			_step(wizard, GolemForm.RISE_TIME + GolemForm.STAND_TIME + 0.1)
		var box := Touching.of(wizard).bounds
		var middle := wizard.global_position + wizard.barrier.position
		var side: float = PixelArt.FX["shield_" + form]["size"].x
		assert_eq(_bubble_side(wizard), side, "the %s's own strip" % form)
		assert_almost_eq(side, 96.0 + 2.0 * (BarrierBubble.radius_round(form) - 50.0), 1.0,
			"as far round its body as round a wizard's")
		var reach := side * 0.5 - 3.0  # (its rim)
		for corner: Vector2 in [box.position, box.end, Vector2(box.position.x, box.end.y),
			Vector2(box.end.x, box.position.y)]:
			assert_lt(middle.distance_to(corner), reach, "%s: the corner at %s" % [form, corner])
		wizard.get(form).call("end")
		_step(wizard, 0.1)
		assert_eq(_bubble_side(wizard), 96.0, "a wizard's again")
		assert_eq(wizard.barrier.scale, Vector2.ONE, "never enlarged")
		assert_eq(wizard.barrier.position, Vector2(0.0, -39.0))


func test_a_state_asked_for_before_the_next_tick_has_them_placed() -> void:
	# (a shot's blow comes from a physics callback, and the server sends before the wizard's tick)
	var wizard := _bear()
	await _roof(wizard, 1.0)
	wizard.bear.end(true)
	var told := WizardState.snapshot(wizard)
	assert_false(told["bear_on"])
	assert_true(ChangeBack._clear(wizard, "", told["position"] + Vector2.UP), "clear of the rock")


## How wide the bubble drawn now is.
func _bubble_side(wizard: Wizard) -> float:
	var bubble := wizard.barrier.get_child(0) as AnimatedSprite2D
	assert_eq(bubble.scale, Vector2.ONE)
	return bubble.sprite_frames.get_frame_texture("default", 0).get_size().x
