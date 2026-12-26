extends CreatureStage

## The air in a wreck is not under water: whatever asks the sea whether a point is wet hears no
## there, so fire burns in it and nobody in it gets wet.

var _sea: Pond
var _pocket: AirPocket


func before_each() -> void:
	super()
	_sea = Pond.new()
	_sea.deep = true  # a sea, as WorldScenery.lay_sea makes it: fixed water with no grid
	_sea.width = 1200.0
	_sea.depth = 360.0
	_sea.position = _spot + Vector2(-600.0, -300.0)
	_lab.add_child(_sea)
	_pocket = AirPocket.new()
	_pocket.size = Vector2(300.0, 110.0)
	_pocket.position = _spot
	_lab.add_child(_pocket)
	await wait_physics_frames(2)


func after_each() -> void:
	_sea.free()
	_pocket.free()
	await super()


func _sphere(off: Vector2) -> FlamingSphere:
	var ball := FlamingSphere.new()
	ball.position = _spot + off
	_lab.add_child(ball)
	return ball


func test_a_flaming_sphere_burns_on_in_an_air_pocket_and_not_beside_it() -> void:
	var inside := _sphere(Vector2(-60.0, -16.0))
	var outside := _sphere(Vector2(260.0, -16.0))
	await wait_physics_frames(10)
	assert_true(is_instance_valid(inside) and inside.is_in_group("fires"), "it burns on in the air")
	assert_false(is_instance_valid(outside) and outside.is_in_group("fires"), "the sea has it")
	if is_instance_valid(inside):
		inside.free()


func test_the_sea_says_no_in_the_pocket_down_to_its_floor() -> void:
	for height: float in [0.0, -1.0, -60.0]:
		assert_false(_sea.wets(_spot + Vector2(0.0, height)), "in the pocket at %d" % height)
		assert_false(Elements.wet_at(get_tree(), _spot + Vector2(0.0, height)), "at %d" % height)
	assert_true(_sea.wets(_spot + Vector2(200.0, -60.0)), "beside it")
	assert_true(_sea.wets(_spot + Vector2(0.0, -150.0)), "over it")
	assert_false(SpellLimits.in_water(get_tree(), _spot + Vector2(0.0, -60.0)))
	assert_true(SpellLimits.in_water(get_tree(), _spot + Vector2(200.0, -60.0)))


func test_only_a_wizard_outside_the_pocket_is_in_the_sea() -> void:
	# (the second stands a little under the pocket's floor, where the floor of a hold dips)
	var dry: Array[Wizard] = [_wizard(Vector2(-60.0, 0.0)), _wizard(Vector2(60.0, 8.0))]
	var swimmer := _wizard(Vector2(220.0, 0.0))
	await wait_physics_frames(6)
	for wizard in dry:
		assert_false(_sea.holds(wizard))
		assert_eq(wizard.wet_time, 0.0, "dry")
		assert_eq(wizard.swim_time, 0.0, "standing")
		wizard.free()
	assert_true(_sea.holds(swimmer))
	assert_gt(swimmer.wet_time, 0.0, "soaked")
	assert_gt(swimmer.swim_time, 0.0, "swimming")
	swimmer.free()


func test_a_spark_in_a_hold_does_not_reach_the_sea_outside_it() -> void:
	var swimmer := _wizard(Vector2(260.0, -150.0))
	await wait_physics_frames(6)
	var before := swimmer.stamina
	_lab.spawn_spell("Spark", "positional", _spot + Vector2(0.0, -30.0), 0.0, {}, _lab.player)
	await wait_physics_frames(20)
	assert_eq(swimmer.stamina, before)
	swimmer.free()
