extends CreatureStage

## A spell that lasts does what its own cast said, for as long as it said, and lets go of what it
## held when it ends early.

const UP := Vector2(0.0, -2000.0)  # out in the open air, well away from every wall


## A pull bends a thrown Lodestone's flight and no more: once the pull is gone the magnet brings it
## home.
func test_lodestone_comes_home_from_a_supernova() -> void:
	var caster := _wizard(UP)
	for far: float in [500.0, 600.0]:
		var sun := Supernova.new()
		sun.position = caster.center() + Vector2(far, 0.0)
		_lab.add_child(sun)
		await wait_physics_frames(150)
		var stone := Lodestone.new()
		stone.caster = caster
		_lab.add_child(stone)
		stone.setup("Lodestone", caster.center(), 0.0)
		await wait_physics_frames(720)
		assert_false(Lodestone.out(caster), "a Supernova %d px off" % far)
		if is_instance_valid(stone):
			stone.free()
	caster.free()
