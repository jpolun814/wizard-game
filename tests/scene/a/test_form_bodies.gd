extends CreatureStage

## A bear and a golem have the body they are drawn with (#405): for walking and for being hit, on
## every machine, and "Too big" where it does not fit.

const FormPictures := preload("res://tests/form_pictures.gd")
const TICK := 1.0 / 60.0
const DOT := 1.5  # a spark this big, to find the edge of a body with

var _built: Array[Node] = []


func after_each() -> void:
	for node in _built:
		if is_instance_valid(node):
			node.free()
	_built.clear()
	await super.after_each()


## A wizard standing on the floor, a few ticks settled.
func _stood(off := Vector2.ZERO) -> Wizard:
	var wizard := _wizard(off)
	_built.append(wizard)
	_step(wizard, 0.2)
	return wizard


func _step(wizard: Wizard, seconds: float, walk := 0.0) -> void:
	for k in roundi(seconds / TICK):
		var record := InputRecord.new()
		record.walk = walk
		WizardStep.tick(wizard, record, TICK)
		wizard.status.advance(TICK)


func _as(form: String, wizard: Wizard) -> void:
	if form == "bear":
		wizard.bear.begin()
	else:
		wizard.golem.begin()
		_step(wizard, GolemForm.RISE_TIME + GolemForm.STAND_TIME + 0.1)


## Solid rock of this outline, in the world.
func _rock(points: PackedVector2Array) -> StaticBody2D:
	var rock := StaticBody2D.new()
	var outline := CollisionPolygon2D.new()
	outline.polygon = points
	rock.add_child(outline)
	_lab.add_child(rock)
	_built.append(rock)
	return rock


func _box(rect: Rect2) -> StaticBody2D:
	return _rock(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
		Vector2(rect.position.x, rect.end.y)]))


func _size_of(wizard: Wizard) -> Vector2:
	return (wizard.get_node(^"CollisionShape2D") as CollisionShape2D).shape.get_rect().size


func _touched(wizard: Wizard, off: Vector2) -> bool:
	return Touching.of(wizard).meets_circle(wizard.global_position + off, DOT)


func test_each_form_is_as_big_as_its_standing_picture() -> void:
	for form: String in ["bear", "golem"]:
		var drawn := FormPictures.drawn(form, "idle")
		var wizard := _stood()
		_as(form, wizard)
		assert_eq(_size_of(wizard), drawn.size, form)
		assert_almost_eq(Touching.of(wizard).bounds.get_center().x, wizard.global_position.x, 0.01,
			"even about the middle")
		assert_almost_eq(Touching.of(wizard).bounds.end.y, wizard.global_position.y, 0.01)
		assert_almost_eq(wizard.center().y, wizard.global_position.y - drawn.size.y * 0.5, 0.01)
		wizard.get(form).call("end")
		assert_eq(_size_of(wizard), Vector2(24.0, 74.0), "a wizard again")
		assert_eq(wizard.center(), wizard.global_position + Vector2(0.0, -39.0))
		wizard.free()
	assert_eq(FormBody.size("bear"), Vector2(96.0, 61.0))
	assert_eq(FormBody.size("golem"), Vector2(89.0, 105.0))


func test_hits_land_on_all_that_is_drawn_and_not_past_it() -> void:
	var golem := _stood()
	_as("golem", golem)
	for at: Vector2 in [Vector2(40.0, -85.0), Vector2(-40.0, -85.0), Vector2(0.0, -102.0),
		Vector2(30.0, -3.0), Vector2(-30.0, -3.0)]:
		assert_true(_touched(golem, at), "the golem at %s" % at)
	for at: Vector2 in [Vector2(48.0, -60.0), Vector2(-48.0, -60.0), Vector2(0.0, -109.0)]:
		assert_false(_touched(golem, at), "past the golem at %s" % at)
	var before := golem.max_stamina
	var shoulder := golem.global_position + Vector2(36.0, -92.0)
	SpellTargets.hurt_within(get_tree(), shoulder, DOT, 10, "Earth")
	assert_lt(golem.max_stamina, before, "a blow at the shoulder")
	golem.free()
	var bear := _stood()
	_as("bear", bear)
	assert_true(_touched(bear, Vector2(-43.0, -30.0)), "the back end")
	assert_true(_touched(bear, Vector2(46.0, -30.0)), "the nose")
	assert_false(_touched(bear, Vector2(-51.0, -30.0)), "past the back end")
	assert_false(_touched(bear, Vector2(0.0, -66.0)), "over its back")
	bear.free()


func test_a_body_beside_a_wall_is_moved_off_it_and_turns_there() -> void:
	for form: String in ["bear", "golem"]:
		var wizard := _stood()
		var wall_at := wizard.global_position.x + 16.0
		_box(Rect2(wall_at, wizard.global_position.y - 200.0, 32.0, 200.0))
		await wait_physics_frames(2)
		var was := wizard.global_position.x
		_as(form, wizard)
		assert_eq(FormBody.of(wizard), form, "there is room on the other side")
		assert_lt(wizard.global_position.x, was, "moved off the wall")
		assert_lte(Touching.of(wizard).bounds.end.x, wall_at + 0.1)
		for way: float in [1.0, -1.0, 1.0]:
			wizard.facing = way
			_step(wizard, 0.2)
			assert_lte(Touching.of(wizard).bounds.end.x, wall_at + 0.1, "turned %d" % way)
		wizard.free()
		_built.pop_back().free()
		await wait_physics_frames(2)


func test_a_slope_is_room_enough() -> void:
	for form: String in ["bear", "golem"]:
		var at := _spot + Vector2(0.0, -200.0)
		# a ramp of 45 degrees up to the right, through `at`
		var ramp := _rock(PackedVector2Array([at + Vector2(-150.0, 150.0), at + Vector2(150.0, -150.0),
			at + Vector2(150.0, 150.0)]))
		var wizard := _wizard(Vector2.ZERO)
		_built.append(wizard)
		wizard.global_position = at + Vector2(0.0, -20.0)
		await wait_physics_frames(2)
		_step(wizard, 0.5)
		assert_true(wizard.is_on_floor(), "standing on the ramp")
		var was := wizard.global_position.x
		_as(form, wizard)
		_step(wizard, 0.3)
		assert_eq(FormBody.of(wizard), form, "a wide foot on a slope is no failure")
		assert_true(wizard.is_on_floor(), "and it stands on it")
		assert_false(wizard.test_move(wizard.global_transform, Vector2.ZERO))
		assert_almost_eq(wizard.global_position.x, was, 0.5, "where it stood, not moved aside")
		for way: float in [1.0, -1.0]:
			var from := wizard.global_position
			_step(wizard, 0.3, way)
			assert_gt((wizard.global_position.x - from.x) * way, 20.0, "%s walks %d" % [form, way])
			assert_gt((from.y - wizard.global_position.y) * way, 20.0, "up or down the ramp")
			_step(wizard, 0.5)  # (a bear running down so steep a ramp leaves it between steps)
			assert_true(wizard.is_on_floor())
		wizard.get(form).call("end")
		_step(wizard, 0.1)
		assert_true(wizard.is_on_floor(), "the feet are on the ground again")
		wizard.free()
		ramp.free()
		await wait_physics_frames(2)


func test_under_a_low_ceiling_it_is_too_big_and_paid_for_as_a_misfire() -> void:
	var wizard := _stood()
	_box(Rect2(wizard.global_position + Vector2(-200.0, -112.0), Vector2(400.0, 16.0)))
	await wait_physics_frames(2)
	assert_eq(SpellLimits.refusal(wizard, "Golem"), "Too big", "96 px of air, and the golem is 105")
	assert_eq(SpellLimits.refusal(wizard, "Wild Shape"), "", "the bear is 61")
	wizard.golem.begin()
	assert_false(wizard.golem.on)
	assert_eq(_size_of(wizard), Vector2(24.0, 74.0))
	wizard.ledger = Ledger.complete()
	var stamina := wizard.stamina
	_lab.casting.by("Golem", "self", wizard.center(), 0.0, {}, wizard)
	assert_false(wizard.golem.on)
	assert_eq(wizard.stamina, stamina - Casting.MISFIRE_COST)


func test_stone_that_has_no_room_when_it_has_risen_falls_away() -> void:
	var wizard := _stood()
	wizard.golem.begin()
	assert_true(wizard.golem.on)
	_step(wizard, 0.1)
	_box(Rect2(wizard.global_position + Vector2(-200.0, -112.0), Vector2(400.0, 16.0)))
	await wait_physics_frames(2)
	_step(wizard, GolemForm.RISE_TIME)
	assert_false(wizard.golem.on)
	assert_eq(_size_of(wizard), Vector2(24.0, 74.0))


func test_the_bear_ended_by_a_shot() -> void:
	var wizard := _stood()
	wizard.collision_layer = 4
	_as("bear", wizard)
	EnemyBolt.fire(_lab, wizard.center() + Vector2(120.0, 0.0), wizard.center(), Color.WHITE, 10)
	for k in 30:
		await wait_physics_frames(1)
		if not wizard.bear.on:
			break
	assert_false(wizard.bear.on, "the shot ended it")
	await wait_physics_frames(2)
	assert_eq(_size_of(wizard), Vector2(24.0, 74.0))


func test_one_gone_before_the_callbacks_are_over_is_left_alone() -> void:
	var wizard := _stood()
	_as("bear", wizard)
	wizard.bear.end(true)
	wizard.free()
	await wait_physics_frames(2)
	pass_test("no error from the call that was waiting")


func test_a_machine_that_is_told_has_the_same_body() -> void:
	for form: String in ["bear", "golem"]:
		var driven := _stood()
		_as(form, driven)
		var other := _stood(Vector2(200.0, 0.0))
		# a likeness dresses as the marks say
		other.get(form).call("follow", true)
		assert_eq(_size_of(other), _size_of(driven), "a likeness")
		other.get(form).call("follow", false)
		assert_eq(_size_of(other), Vector2(24.0, 74.0))
		# a snapshot, and the timers kept for a tick, as a correction restores them
		var told := WizardState.snapshot(driven)
		var kept := WizardState.kept(driven)
		var plain := WizardState.kept(other)
		WizardState.restore_parts(other, kept)
		WizardState.restore(other, told)
		assert_eq(_size_of(other), _size_of(driven), "restored")
		WizardState.restore_parts(other, plain)
		told["bear_on"] = false
		told["golem_on"] = false
		WizardState.restore(other, told)
		assert_eq(_size_of(other), Vector2(24.0, 74.0), "and back")
		driven.free()
		other.free()


func test_a_persons_own_machine_takes_the_golem_when_it_has_risen() -> void:
	var server := _stood()
	var own := _stood(Vector2(200.0, 0.0))
	own.peer = Net.my_id()
	own.set_multiplayer_authority(2)
	server.golem.begin()
	var rise := roundi(GolemForm.RISE_TIME / TICK)
	for tick in range(1, rise + 12):
		_step(server, TICK)
		# the server's word for this tick, and the own machine's correction to it
		var told := WizardState.snapshot(server)
		told["position"] = own.global_position
		own.predicted.clear()
		own.unacked.clear()
		WizardPredict.reconcile(own, told, tick)
		_step(own, TICK)
		if absi(tick - rise) > 2:
			assert_eq(_size_of(own), _size_of(server), "tick %d" % tick)
	assert_eq(_size_of(own), FormBody.size("golem"))
	server.golem.end()
	var after := WizardState.snapshot(server)
	after["position"] = own.global_position
	WizardPredict.reconcile(own, after, rise + 20)
	assert_eq(_size_of(own), Vector2(24.0, 74.0), "and back")


func test_the_map_of_ways_knows_where_a_form_has_room() -> void:
	var cells := TileGrid.new(Vector2i(40, 20))
	for x in 40:
		cells.put(Vector2i(x, 15), ArenaGen.STONE)
		if x >= 20:
			cells.put(Vector2i(x, 11), ArenaGen.STONE)  # three rows of air under it
	var map := MoveMap.new(cells, 20)
	assert_true(map.holds(Vector2i(5, 14), "golem"), "in the open")
	assert_false(map.holds(Vector2i(30, 14), "golem"), "under 96 px of air")
	assert_true(map.holds(Vector2i(30, 14), "bear"))
