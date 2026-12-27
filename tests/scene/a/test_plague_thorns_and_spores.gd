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


## What the insects take from a body that stands still in the swarm, a second, over all the time a
## swarm lasts. A swarm that has come after someone stops a few pixels off their middle, on the side
## it came from, so it is taken from either side and from the middle.
func _taken_a_second(level: int, victim: Wizard) -> float:
	var total := 0.0
	for off: float in [-5.0, 0.0, 5.0]:
		var swarm := _swarm(victim.center() + Vector2(off, 0.0), level)
		for k in int(InsectPlague.HARD_LIMIT * 60.0):
			swarm._age = InsectPlague.IGNORES_CASTER + k / 60.0
			swarm._touch(1.0 / 60.0)
		total += float(swarm._stung.get(victim.get_instance_id(), 0.0))
		swarm.free()
	return total / (3.0 * InsectPlague.HARD_LIMIT)


## An insect stings the body its picture touches, and none that it is just beside: what is drawn
## (`insect_box`) is what stings.
func test_an_insect_stings_only_what_its_picture_touches() -> void:
	var victim := _wizard(Vector2.ZERO)
	var swarm := _swarm(_spot + Vector2(0.0, -200.0))
	swarm.insects = 1
	var half := Touching.of(victim).bounds.size.x * 0.5
	for age: float in [4.0, 4.7, 5.9, 8.2]:
		swarm._age = age
		var box := swarm.insect_box(0, age)
		var picture := Rect2(swarm.global_position + box.position, box.size)
		for into: float in [1.0, -1.0]:
			victim.global_position = Vector2(picture.end.x + half - into,
				picture.get_center().y + 37.0)
			swarm._stung.clear()
			swarm._touch(1.0)
			assert_eq(swarm._stung.has(victim.get_instance_id()), into > 0.0,
				"%d px into the picture at age %.1f" % [into, age])
	swarm.free()
	victim.free()


## The corners of an insect's box that its picture leaves empty do not sting: the shape is the hull
## round the pixels.
func test_an_insects_shape_is_its_picture_and_not_its_box() -> void:
	var corner := Vector2(InsectPlague.ART.get_width() / 2 - 0.5, 0.5)
	var mirrored := Vector2(InsectPlague.ART.get_width() / 2 - corner.x, corner.y)
	for frame in 2:
		for left: bool in [false, true]:
			var shape := InsectPlague.frame_shape(frame, left)
			assert_false(Geometry2D.is_point_in_polygon(mirrored if left else corner, shape.points),
				"frame %d" % frame)
			assert_eq(shape.get_rect(), Rect2(0.0, 0.0, 10.0, 8.0) if frame == 0
				else Rect2(0.0, 2.0, 10.0, 6.0))


## Each body takes only what touches it, in whole points, and a body clear of them all takes none.
func test_each_body_takes_only_its_own_stings() -> void:
	var near := _wizard(Vector2.ZERO)
	var far := _wizard(Vector2(30.0, 0.0))
	var clear := _wizard(Vector2(200.0, 0.0))
	var swarm := _swarm(near.center())
	for k in 600:
		swarm._age = InsectPlague.IGNORES_CASTER + k / 60.0
		swarm._touch(1.0 / 60.0)
	var on_near := int(swarm._stung[near.get_instance_id()])
	var on_far := int(swarm._stung[far.get_instance_id()])
	swarm._sting()
	assert_eq(int(Wizard.MAX_STAMINA - near.max_stamina), on_near, "the one in the middle")
	assert_eq(int(Wizard.MAX_STAMINA - far.max_stamina), on_far, "the one at the edge")
	assert_between(on_far, 1, on_near - 1, "the edge is thinner than the middle")
	assert_eq(clear.max_stamina, Wizard.MAX_STAMINA)
	swarm.free()
	for wizard: Wizard in [near, far, clear]:
		wizard.free()


## Each level brings more insects and more harm, and the page and the AI are told what they do.
func test_each_level_adds_insects_and_the_data_says_what_they_do() -> void:
	var data: Spell = SpellData.spells["Insect Plague"]
	var victim := _wizard(Vector2.ZERO)
	var before := 0.0
	for level: int in range(1, 9):
		var swarm := _swarm(victim.center(), level)
		assert_eq(swarm.insects, InsectPlague.INSECTS + level - 1, "insects at level %d" % level)
		swarm.free()
		var measured := _taken_a_second(level, victim)
		assert_gt(measured, before, "more at level %d" % level)
		before = measured
		var facts := data.strikes_at(level)
		assert_almost_eq(float(facts["harm"]) / float(facts["every"]), measured, 0.35,
			"what the AI is told at level %d" % level)
		assert_almost_eq(data.damage_line(level).to_float(), measured, 0.6,
			"what the page says at level %d" % level)
	victim.free()


## The AI is told of danger wherever an insect can be.
func test_the_danger_covers_where_the_insects_fly() -> void:
	var swarm := _swarm(_spot + Vector2(0.0, -200.0))
	for k in 600:
		var box := swarm.insect_box(k % swarm.insects, k / 60.0)
		assert_true(swarm.danger_at(swarm.global_position + box.get_center()))
	assert_false(swarm.danger_at(swarm.global_position + Vector2(100.0, 0.0)))
	swarm.free()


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
	assert_true(swarm._struck_in_the_air(swarm._shapes()), "among the spores")
	for off: float in [-150.0, 150.0]:
		swarm.global_position.y = box.get_center().y + off
		assert_false(swarm._struck_in_the_air(swarm._shapes()), "%d from them" % off)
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
	assert_true(swarm._struck_in_the_air(swarm._shapes()))
	swarm.free()
	hail.free()
