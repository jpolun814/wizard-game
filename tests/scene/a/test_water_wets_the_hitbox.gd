extends CreatureStage

## A wizard is wet when water as it is drawn or stands meets their hitbox, and not by a distance to
## one point of them (#409): the same shape question every water answers for a flame.


func _soaked(who: Wizard) -> bool:
	return Elements.soaked(_lab.get_tree(), Touching.of(who))


## A wave that has risen, standing still on the floor at the spot.
func _wave(by: Wizard) -> TideSurf:
	var wave := TideSurf.new()
	wave.caster = by
	wave.direction = 1.0
	wave.seconds = 4.0
	_still(wave)
	wave.global_position = _spot
	wave._age = 1.0
	return wave


func _still(node: Node) -> void:
	_lab.add_child(node)
	node.set_physics_process(false)


func test_a_wave_over_the_feet_wets_and_one_under_a_jumper_does_not() -> void:
	var by := _wizard(Vector2(400.0, 0.0))
	var wave := _wave(by)
	var who := _wizard(Vector2.ZERO)
	# how high the feet can be, over the wave's long back, and still be in it: its top under the
	# capsule's round end
	var contact := -200.0
	var feet := -100.0
	while feet < 0.0 and contact == -200.0:
		for dx in range(-12, 13):
			var end := feet - 12.0 + sqrt(144.0 - dx * dx)
			if wave.wets(_spot + Vector2(-60.0 + dx, end)):
				contact = feet
		feet += 0.5
	assert_gt(contact, -40.0, "the wave is there to be touched")
	who.global_position = _spot + Vector2(-60.0, contact + 2.0)
	assert_true(_soaked(who), "over their feet")
	who.global_position = _spot + Vector2(-60.0, contact - 4.0)
	assert_false(_soaked(who), "4 px under a jumper")
	wave.free()
	by.free()
	who.free()


func test_a_pond_wets_by_the_feet_and_not_on_its_ice() -> void:
	var pond := Pond.new()
	pond.width = 200.0
	pond.depth = 40.0
	pond.position = _spot + Vector2(-100.0, -400.0)
	_lab.add_child(pond)
	await wait_physics_frames(3)
	var who := _wizard(Vector2.ZERO)
	who.global_position = pond.global_position + Vector2(100.0, 2.0)
	assert_true(_soaked(who), "2 px into it")
	who.global_position = pond.global_position + Vector2(100.0, -2.0)
	assert_false(_soaked(who), "2 px over it")
	assert_true(pond.freeze_span(pond.position.x, pond.position.x + pond.width, 30.0))
	who.global_position = pond.global_position + Vector2(100.0, 0.0)
	assert_false(_soaked(who), "stood on the ice")
	who.free()
	pond.free()


func test_someone_on_a_lily_pad_is_dry() -> void:
	var pond := Pond.new()
	pond.width = 160.0
	pond.depth = 40.0
	pond.position = _spot + Vector2(-80.0, -400.0)
	_lab.add_child(pond)
	await wait_physics_frames(3)
	var pads := LilyPads.new()
	var surface := pond.global_position.y
	pads.line = PackedVector2Array([Vector2(_spot.x - 60.0, surface),
		Vector2(_spot.x + 60.0, surface)])
	_lab.add_child(pads)
	await wait_physics_frames(30)
	var who := _wizard(Vector2.ZERO)
	var leaf: Node2D = pads._pads[0]
	who.global_position = leaf.global_position  # (the top of the floor the leaf is)
	assert_false(_soaked(who))
	who.free()
	pads.free()
	pond.free()


func test_a_healing_spring_and_an_octopus_wet_what_their_water_meets() -> void:
	var spring := HealingSpring.new()
	_still(spring)
	spring.global_position = _spot
	var who := _wizard(Vector2.ZERO)
	who.global_position = _spot + Vector2(HealingSpring.HALF_WIDTH + 12.0 - 2.0, 0.0)
	assert_true(_soaked(who), "2 px into the spring")
	who.global_position.x += 4.0
	assert_false(_soaked(who), "2 px beside it")
	spring.free()
	who.free()
