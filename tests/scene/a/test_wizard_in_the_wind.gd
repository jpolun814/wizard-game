extends CreatureStage

## A wind carries a wizard along without their taking a step: it is not moving of their own.

const TICK := 1.0 / 60.0


func _step(wizard: Wizard, seconds: float, record := InputRecord.new()) -> void:
	for k in roundi(seconds / TICK):
		WizardStep.tick(wizard, record.duplicate(), TICK)


func _resting() -> Wizard:
	var wizard := _wizard(Vector2.ZERO)
	wizard.max_stamina = 100.0
	_step(wizard, 0.2)
	wizard.wind = MountainGale.WIND
	wizard.mending.begin("rest")
	return wizard


func test_a_rest_goes_on_in_the_wind_and_ends_with_a_walk() -> void:
	var wizard := _resting()
	var from := wizard.global_position.x
	_step(wizard, 2.0)
	assert_gt(wizard.global_position.x, from + 100.0, "blown along")
	assert_true(wizard.mending.is_on("rest"), "blown on is not moving")
	var walk := InputRecord.new()
	walk.walk = -1.0
	_step(wizard, 0.2, walk)
	assert_false(wizard.mending.is_on("rest"), "a walk against the wind ends it")
	wizard.free()


func test_a_rest_goes_on_against_a_wall_the_wind_holds_them_to() -> void:
	var wall := _wall(Vector2(30.0, 0.0))
	await wait_physics_frames(3)
	var wizard := _resting()
	_step(wizard, 2.0)
	assert_true(wizard.is_on_wall(), "held against it")
	assert_true(wizard.mending.is_on("rest"))
	wizard.free()
	wall.queue_free()


func test_a_firm_place_is_noted_in_the_wind() -> void:
	var wizard := _wizard(Vector2.ZERO)
	wizard.wind = MountainGale.WIND
	_step(wizard, 1.0)
	assert_ne(wizard.firm, Vector2.INF)
	wizard.free()


## The peaks are mostly slopes.
func test_a_rest_goes_on_on_a_slope_in_the_wind() -> void:
	var slope := StaticBody2D.new()
	var shape := CollisionPolygon2D.new()
	shape.polygon = PackedVector2Array([Vector2(-600.0, 0.0), Vector2(600.0, -500.0),
		Vector2(600.0, 0.0)])
	slope.add_child(shape)
	slope.position = _spot + Vector2(0.0, -600.0)
	_lab.add_child(slope)
	await wait_physics_frames(3)
	var wizard := _wizard(Vector2(0.0, -900.0))
	wizard.max_stamina = 100.0
	_step(wizard, 1.5)
	assert_true(wizard.is_on_floor(), "on the slope")
	wizard.wind = MountainGale.WIND
	wizard.mending.begin("rest")
	_step(wizard, 2.0)
	assert_true(wizard.mending.is_on("rest"))
	assert_ne(wizard.firm, Vector2.INF)
	wizard.free()
	slope.free()
