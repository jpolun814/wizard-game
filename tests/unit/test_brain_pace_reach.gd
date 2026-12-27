extends "res://tests/support/brain_test.gd"

## What the AI's picture knows of how a body moves and of where a spell lands (#393).

# a state -> the field of a wizard that has it on
const FIELD := {"slowed": "slow_time", "mired": "sink_time", "tangled": "tangle_time",
	"hasted": "haste_time", "sturdy": "obsidian_time"}


func _put_on(wizard: Wizard, state: String) -> void:
	match state:
		"bleeding":
			var wound := Hemorrhage.new()
			wound.target = wizard
			_lab.add_child(wound)
			wound.set_physics_process(false)
		"bear":
			wizard.bear.on = true
		"golem":
			wizard.golem.on = true
		_:
			assert_has(FIELD, state, "the test does not know how to put '%s' on" % state)
			wizard.set(FIELD[state], 30.0)


func _take_off(wizard: Wizard) -> void:
	for field: String in FIELD.values():
		wizard.set(field, 0.0)
	wizard.bear.on = false
	wizard.golem.on = false
	for wound: Node in _lab.get_tree().get_nodes_in_group("wounds"):
		wound.free()


func _agree(wizard: Wizard, what: String) -> void:
	var body := _brain.picture.body_of(wizard, wizard.global_position, true)
	assert_almost_eq(BrainPicture.pace_of(body), WizardMotion.walking_speed(wizard), 0.001, what)


func test_the_ai_walks_a_body_as_the_game_does_in_every_state_with_a_pace() -> void:
	var paced := BodyStates.TABLE.keys().filter(
		func(state: String) -> bool: return BodyStates.TABLE[state].has("pace"))
	for state: String in paced + ["bear", "golem"]:
		_put_on(_me, state)
		_agree(_me, state)
		_take_off(_me)
	_me.stamina = 0.0
	_agree(_me, "out of stamina")
	_put_on(_me, "mired")
	_put_on(_me, "bleeding")
	_agree(_me, "several at once")
	_take_off(_me)


func test_a_stroke_of_a_higher_level_reaches_as_far_as_it_says() -> void:
	_me.ledger = Ledger.of(["Stonefall"])
	_rival = _wizard_at(_me.global_position + Vector2(200.0, 0.0))
	_brain._sense(0.1)
	_brain.belief.record(_rival)["copies"]["Stonefall"] = 4
	var spell: Spell = SpellData.spells["Stonefall"]
	var narrow := float(spell.strikes["half"])
	var wide := float(spell.strikes_at(_brain.belief.spell_level(_rival, "Stonefall"))["half"])
	assert_gt(wide, narrow)
	var off := (narrow + wide) * 0.5 + AttackModel.HALF_BODY
	var at := _me.center() + Vector2(off, -100.0)
	_brain.picture.strokes = [{"spell": "Stonefall", "rect": Rect2(at, Vector2.ZERO), "left": 0.5,
		"foe": _brain.picture.foes[0], "id": 1}] as Array[Dictionary]
	var coming := _brain.threat.coming()
	assert_eq(coming.size(), 1, "it is coming down on it")
	if coming.size() == 1:
		assert_almost_eq(float(coming[0]["half"]), wide, 0.01)


## What is on its way is as big and hits as hard as the level it was cast at makes it.
func test_a_grown_shot_and_stone_are_seen_at_their_size() -> void:
	var shot := Fireball.new()
	shot.level = 6
	_lab.add_child(shot)
	shot.setup("Ignite", _me.center() + Vector2(-200.0, 0.0), 0.0)
	shot.set_physics_process(false)
	var stone := Boulder.new()
	stone.level = 6
	_lab.add_child(stone)
	stone.global_position = _me.center() + Vector2(0.0, -200.0)
	stone.freeze = true
	stone.linear_velocity = Vector2(0.0, 300.0)
	await wait_physics_frames(2)
	_brain.picture.refresh()
	_brain.clock += 5.0
	_brain.picture.refresh()
	assert_eq(_brain.picture.shots.size(), 1)
	assert_eq(_brain.picture.stones.size(), 1)
	if _brain.picture.shots.size() == 1 and _brain.picture.stones.size() == 1:
		assert_gt(shot.scale.x, 1.0)
		assert_almost_eq(float(_brain.picture.shots[0]["thick"]),
			6.0 * shot.scale.x, 0.01)  # (a fireball's box is 22 by 12)
		assert_eq(float(_brain.picture.stones[0]["harm"]), float(stone.blow_at(300.0)))
		assert_gt(float(_brain.picture.stones[0]["harm"]), 300.0 / Boulder.SPEED_PER_DAMAGE)
	shot.free()
	stone.free()


func test_a_vacuum_is_worth_the_breathing_it_is_likely_to_take() -> void:
	var spell: Spell = SpellData.spells["Vacuum"]
	assert_eq(float(spell.strikes["lasts"]), Vacuum.LONGEST)
	var body := _brain.picture.body_of(_me, _me.global_position, true)
	var rate := BrainPriors.num("cast_rate")
	# it lasts until its caster casts again, or so long, and takes nothing while there is air
	var seconds := (exp(-rate * Lungs.BREATH) - exp(-rate * Vacuum.LONGEST)) / rate
	assert_almost_eq(AttackModel.harm_to(spell, body, 80.0), Lungs.DROWN_RATE * seconds, 0.001)
	assert_almost_eq(AttackModel.harm_to(spell, body, 80.0, 3),
		float(spell.strikes_at(3)["harm"]) * seconds, 0.001)
	_me.golem.on = true
	body = _brain.picture.body_of(_me, _me.global_position, true)
	assert_eq(AttackModel.harm_to(spell, body, 80.0), 0.0, "stone does not breathe")
	_me.golem.on = false


## A bough of the test's own, over the floor at a spot.
func _bough(over: Vector2) -> StaticBody2D:
	var bough := StaticBody2D.new()
	bough.collision_layer = 16
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(200.0, 16.0)
	shape.shape = box
	bough.add_child(shape)
	_lab.add_child(bough)
	bough.global_position = over + Vector2(0.0, 8.0)
	return bough


func _standing_at(feet: Vector2) -> Dictionary:
	return {"seen": true, "shield": false, "grounded": true, "feet": feet,
		"center": feet + WizardShow.center_offset(), "dist": 150.0}


func test_a_sinkhole_is_no_blow_at_someone_on_a_bough() -> void:
	var floor_at := _me.global_position + Vector2(150.0, 0.0)
	var up := floor_at + Vector2(0.0, -120.0)
	var bough := _bough(up)
	await wait_physics_frames(3)
	assert_true(_brain.attack.possible("Sinkhole", _standing_at(floor_at + Vector2(200.0, 0.0))),
		"on the rock")
	assert_false(_brain.attack.possible("Sinkhole", _standing_at(up)), "on a bough")
	assert_true(_brain.attack.possible("Stalagmite", _standing_at(up)), "it rises from a bough")
	bough.free()


func test_a_sinkhole_digs_under_someone_on_a_ridge_of_the_peaks() -> void:
	var up := _me.global_position + Vector2(150.0, -120.0)
	var ridges := MountainRidges.new()
	ridges.ridges = [PackedVector2Array([up + Vector2(-100.0, 0.0), up + Vector2(100.0, 0.0)])]
	_lab.add_child(ridges)
	ridges._rebuild_body()
	await wait_physics_frames(3)
	assert_true(_brain.attack.possible("Sinkhole", _standing_at(up)), "the pit sinks the ridge")
	ridges.free()


func test_a_rivals_sinkhole_is_no_threat_on_a_bough() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(200.0, 0.0))
	var bough := _bough(_me.global_position + Vector2(0.0, -120.0))
	await wait_physics_frames(3)
	_brain._sense(0.1)
	var floor_at := _me.global_position
	var up := floor_at + Vector2(0.0, -120.0)
	var spell: Spell = SpellData.spells["Sinkhole"]
	_brain.threat.refresh()
	_brain.threat._digging = true
	_brain.threat._tables[_rival.get_instance_id()] = [{"spell": spell, "does": spell.strikes,
		"falls": 0, "digs": true, "p": 1.0, "points": 10.0, "draw": 0.5}]
	var foe: Dictionary = _brain.picture.foes[0]
	assert_gt(_brain.threat.rate_from(foe, floor_at), 0.0, "on the rock")
	assert_eq(_brain.threat.rate_from(foe, up), 0.0, "on a bough")
	# open rock and the bough's top, as far off as each other and with nothing over either: only what
	# is underfoot can tell the two answers apart
	var between := foe.duplicate()
	between["feet"] = floor_at + Vector2(200.0, -60.0)
	var open_rock := floor_at + Vector2(400.0, 0.0)
	assert_gt(_brain.threat.rate_from(between, open_rock), 0.0, "rock, asked from between them")
	assert_eq(_brain.threat.rate_from(between, up), 0.0, "bough, as far off")
	bough.free()


func test_hail_harms_no_farther_than_the_first_rock() -> void:
	var col := TestStage.ceiling_center_col()
	var floor_at := TestStage.floor_spot(_lab, col)
	var space := _lab.get_world_2d().direct_space_state
	var roof: float = space.intersect_ray(PhysicsRayQueryParameters2D.create(
		floor_at + Vector2(0.0, -40.0), floor_at + Vector2(0.0, -600.0), 1))["position"].y
	var top: float = space.intersect_ray(PhysicsRayQueryParameters2D.create(
		Vector2(floor_at.x, roof - 300.0), Vector2(floor_at.x, roof), 1))["position"].y
	var hail := Hailstorm.new()
	var from := Vector2(floor_at.x - 30.0, top - 80.0)
	hail.line = PackedVector2Array([from, from + Vector2(60.0, 0.0)])
	hail.dice = _lab.state.dice.branch()
	_lab.add_child(hail)
	hail.setup("Hailstorm", from, 0.0)
	assert_true(hail.danger_at(Vector2(floor_at.x, top - 20.0)), "on the roof")
	assert_false(hail.danger_at(floor_at + Vector2(0.0, -10.0)), "under the roof")
	var lowest := -INF
	for frame in 120:
		await get_tree().physics_frame
		for stone: Node in get_tree().get_nodes_in_group("shots"):
			if stone is HailStone:
				lowest = maxf(lowest, stone.global_position.y)
	assert_gt(lowest, from.y, "stones fell")
	assert_lt(lowest, roof, "and stopped at the rock")
	hail.free()


# --- its own walks and leaps are reckoned at its own pace (#416) ---


## Feeds the picture the body as it is now.
func _look_at_itself() -> void:
	_brain.picture.me = _brain.picture.body_of(_me, _me.global_position, true)


## How hard it pushes to carry out a walk a long way to the right.
func _push_to_walk() -> float:
	_brain.places.choice = {"kind": "walk", "x": _me.global_position.x + 300.0}
	WizardMotion.walk(_me, _brain.places._carry_out(0.0))
	return _me.pad.walk


func test_a_hurried_ai_asks_for_its_hurried_speed() -> void:
	_me.haste_time = 30.0
	_look_at_itself()
	assert_almost_eq(_push_to_walk(), 1.0, 0.001, "a walk it chose")
	# a way on the ground, three tiles on
	var from := _brain.tile_of(_me.global_position)
	var path: Array[Vector2i] = [from, from + Vector2i(1, 0)]
	_brain.route.set_path(path)
	_me.velocity = Vector2(0.0, 200.0)
	_me.move_and_slide()
	assert_true(_me.is_on_floor(), "it stands")
	var steer := _brain.route.steer(_me, 1.0 / 60.0)
	assert_almost_eq(float(steer["speed"]), WizardMotion.walking_speed(_me), 0.001, "a way it walks")


func test_a_walk_longer_than_a_slow_is_reckoned_in_two_parts() -> void:
	_me.slow_time = 1.0
	_look_at_itself()
	var slow := WizardMotion.walking_speed(_me)
	var tiles := (slow * 1.0 + Wizard.SPEED * 2.0) / WizardRoute.TILE
	assert_almost_eq(_brain.goals._seconds(tiles), 3.0, 0.001)
	assert_almost_eq(_brain.picture.paces().covered(3.0), tiles * WizardRoute.TILE, 0.001)
	assert_almost_eq(_brain.goals._seconds(slow * 0.5 / WizardRoute.TILE), 0.5, 0.001)


func test_haste_is_worth_the_dodging_it_gives() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(200.0, 0.0))
	_me.eyes.snap()
	_brain._sense(0.1)
	_brain.threat.refresh()
	var now := _brain.picture.paces().at()
	assert_gt(_brain.threat.rate_at(_me.global_position, now),
		_brain.threat.rate_at(_me.global_position, now * BodyStates.pace("hasted")))


## A floor with a gap three tiles wide, too wide to step over.
func _gap() -> MoveMap:
	var cells := TileGrid.new(Vector2i(40, 10))
	for x in 40:
		if x < 12 or x > 16:
			cells.put(Vector2i(x, 8), ArenaGen.STONE)
	return MoveMap.new(cells, 9)


## The plan over the gap, thought out to its end.
func _over_the_gap() -> MovePlan:
	var paces := _brain.picture.paces()
	var plan := MovePlan.new(_gap(), Vector2i(8, 7), Vector2i(20, 7),
		{"stamina": 100.0, "most": 100.0, "second": 1.0, "pace": paces.at(), "paces": paces})
	while not plan.work():
		pass
	return plan


func test_a_slowed_ai_plans_no_leap_it_cannot_make() -> void:
	_look_at_itself()
	assert_true(_over_the_gap().found, "it leaps the gap as it is")
	for state: String in ["tangle_time", "sink_time"]:
		_me.set(state, 30.0)
	_look_at_itself()
	assert_false(_over_the_gap().found, "it does not get across as slow as this")
	_take_off(_me)


func test_a_state_it_has_on_is_not_counted_twice_in_a_plan() -> void:
	_me.haste_time = 30.0
	_look_at_itself()
	var plan := _over_the_gap()
	var here := PlanPlace.new()
	var k := plan._spells.states.size()
	plan._spells.states.append({"state": "hasted"})
	here.buffs = 1 << k
	assert_almost_eq(plan._walk_speed(here), WizardMotion.walking_speed(_me), 0.001)


func test_a_way_thought_of_hurried_is_thought_again_once_the_haste_is_gone() -> void:
	var tile := _brain.tile_of(_me.global_position)
	var plan := MovePlan.new(_gap(), Vector2i(8, 7), Vector2i(10, 7), {})
	while not plan.work():
		pass
	_me.haste_time = 30.0
	_brain.go._planner.plans[tile] = {"plan": plan, "from": tile, "book": _me.ledger.version,
		"pace": WizardMotion.walking_speed(_me)}
	assert_true(_brain.go.has_thought(tile))
	_me.haste_time = 0.0
	assert_false(_brain.go.has_thought(tile))


## A floor with a gap six tiles wide, which a body at half pace does not clear.
func _wide_gap() -> WorldNav:
	var cells := TileGrid.new(Vector2i(60, 40))
	for x in 60:
		if x <= 20 or x > 26:
			for y in range(30, 40):
				cells.data[y * 60 + x] = 1
	var nav := WorldNav.new()
	nav.build(cells, 38)
	return nav


## Whether the search over the ways takes it across.
func _crosses() -> bool:
	_look_at_itself()
	return not _brain.travel.known_path(Vector2i(10, 29), Vector2i(35, 29)).is_empty()


func test_out_of_stamina_it_still_knows_the_leaps_it_waits_to_make() -> void:
	for x in 5:
		for y in 5:
			_brain.explore.seen[Vector2i(x, y)] = true
	_me.nav = _wide_gap()
	assert_true(_crosses(), "rested")
	_me.stamina = 0.0
	assert_true(_crosses(), "it waits for its stamina before it leaps")
	_me.slow_time = 30.0
	assert_false(_crosses(), "slowed it does not get that far")
	_me.stamina = 100.0
	assert_false(_crosses(), "rested and slowed")


func test_a_flight_it_has_grown_too_slow_for_is_not_read_as_arriving() -> void:
	var leg := PlanLeg.new()
	leg.kind = "fly"
	leg.pace = Wizard.SPEED * BodyStates.pace("hasted")
	_brain.go._legs.append(leg)
	_brain.go._stage = "settle"
	_brain.goal = "explore"
	assert_eq(_brain.go.go(1.0 / 60.0), 0.0)
	assert_false(_brain.go.active(), "it gives the way up")
	assert_eq(_brain.goal, "", "and hands the errand back")
	assert_true(_brain.goals.progress.fails.is_empty(), "nothing failed")
