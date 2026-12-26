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


## Thorns tangle (the state that slows to a crawl and stops a jump), and let go soon after.
func test_bramble_tangles() -> void:
	var walker := _wizard(Vector2.ZERO)
	var thorns := Bramble.new()
	thorns.planted_ground = PackedVector2Array([_spot + Vector2(-60.0, 0.0), _spot,
		_spot + Vector2(60.0, 0.0)])
	_lab.add_child(thorns)
	thorns.set_physics_process(false)
	thorns.touch(walker)
	assert_gt(walker.tangle_time, 0.0, "the thorns hold it")
	assert_eq(walker.slow_time, 0.0, "a tangle is its own state")
	assert_almost_eq(WizardMotion.walking_speed(walker),
		Wizard.SPEED * BodyStates.pace("tangled"), 0.01)
	var data: Spell = SpellData.spells["Bramble"]
	assert_has(data.applies, "tangled", "what its page shows")
	assert_has(data.strikes["states"], "tangled", "what the AI is told")
	assert_eq(float(data.strikes["states"]["tangled"]), Bramble.HOLD_FOR, "for how long")
	assert_almost_eq(BrainPicture.walk_of({"stamina": 1.0, "bear": false, "stone": false,
		"left": {"tangled": 1.0}}),
		Wizard.SPEED * BodyStates.pace("tangled"), 0.01, "how fast the AI thinks it can get away")
	walker.set_physics_process(true)
	walker.global_position = _spot + Vector2(400.0, 0.0)
	await wait_physics_frames(40)
	assert_eq(walker.tangle_time, 0.0, "it lets go once out of them")
	thorns.free()
	walker.free()


## Spores only slow, and the AI is told no more than that.
func test_spore_puff_only_slows() -> void:
	var states: Dictionary = SpellData.spells["Spore Puff"].strikes["states"]
	assert_eq(states.keys(), ["slowed"])


## A swarm scatters in what hangs in the air where it is, not at the height of the cloud's node.
func test_spores_scatter_the_swarm_that_meets_them() -> void:
	_put_player(Vector2(0.0, 2000.0))  # (far from the top of the world, where the node is)
	var puff := SporePuff.new()
	puff.dice = _lab.state.dice.branch()
	puff.caster = _lab.player
	_lab.add_child(puff)
	puff.set_physics_process(false)
	var box := puff.extent()
	var swarm := _swarm(box.get_center())
	assert_true(swarm._struck_in_the_air(), "among the spores")
	for off: float in [-150.0, 150.0]:
		swarm.global_position.y = box.get_center().y + off
		assert_false(swarm._struck_in_the_air(), "%d from them" % off)
	swarm.free()
	puff.free()


## Falling weather scatters a swarm well under the cloud it falls from.
func test_hail_scatters_the_swarm_under_it() -> void:
	var hail := Hailstorm.new()
	hail.line = PackedVector2Array([_spot + Vector2(-60.0, -200.0), _spot + Vector2(60.0, -200.0)])
	_lab.add_child(hail)
	hail.setup("Hailstorm", _spot, 0.0)
	hail.set_physics_process(false)
	var swarm := _swarm(_spot + Vector2(0.0, -60.0))
	assert_true(swarm._struck_in_the_air())
	swarm.free()
	hail.free()
