extends CreatureStage

## Insect Plague, Bramble and Spore Puff do what their data says they do.


func _swarm(at: Vector2, level := 1) -> InsectPlague:
	var swarm := InsectPlague.new()
	swarm.level = level
	swarm.caster = _lab.player
	_lab.add_child(swarm)
	swarm.setup("Insect Plague", at + Vector2(0.0, 30.0), 0.0)  # (it forms that far over the cast)
	swarm.set_physics_process(false)
	return swarm


## A level makes the cloud wider: what stings, what is stepped out of, and what the AI is told.
func test_a_higher_level_makes_the_plague_wider() -> void:
	var data: Spell = SpellData.spells["Insect Plague"]
	var victim := _wizard(Vector2.ZERO)
	for level: int in [1, 3]:
		var swarm := _swarm(victim.center() + Vector2(44.0, 0.0), level)
		var wide: float = InsectPlague.RADIUS * (1.0 + 0.2 * (level - 1))
		var shape: CircleShape2D = (swarm.get_child(0) as CollisionShape2D).shape
		assert_almost_eq(shape.radius, wide, 0.01, "the cloud at level %d" % level)
		assert_almost_eq(float(data.strikes_at(level).get("half", 0.0)), wide, 0.01,
			"what the AI is told at level %d" % level)
		assert_true(swarm.danger_at(swarm.global_position + Vector2(wide + 9.0, 0.0)))
		await wait_physics_frames(3)
		TestStage.reset_wizard(victim, _spot)
		swarm._age = InsectPlague.IGNORES_CASTER
		swarm._sting()
		assert_eq(victim.max_stamina < Wizard.MAX_STAMINA, level == 3,
			"a body just clear of the small cloud, at level %d" % level)
		swarm.free()
	victim.free()
