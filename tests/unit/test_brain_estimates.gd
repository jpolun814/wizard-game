extends "res://tests/support/brain_test.gd"

## What an AI wizard works out and keeps for later: each test holds one fault found in reading the
## brain (the issue's number is by it).


# --- an estimate is kept with all it depends on (#213) ---


func test_a_creature_hurt_before_it_was_seen_is_judged_as_tough_as_it_is() -> void:
	var mob := _creature_at(_me.global_position + Vector2(150.0, 0.0))
	mob.set_physics_process(false)
	mob.spawn_left = 0.0
	mob.max_hp = 100
	mob.hp = 50
	_brain.creatures.hp_of(mob)
	mob.take_damage(10, "", false, _me)
	assert_almost_eq(_brain.creatures.hp_of(mob), 40.0, 1.0, "100 in all, and 40 of it left")

	# a blow it did not see is not taken for part of the next one it does
	mob.global_position.x += 3000.0
	mob.take_damage(20, "", false, _me)
	mob.global_position.x -= 3000.0
	mob.take_damage(5, "", false, _me)
	_brain.creatures.hp_of(mob)
	mob.take_damage(5, "", false, _me)
	assert_almost_eq(_brain.creatures.hp_of(mob), 10.0, 1.0)


func test_where_the_walking_ends_is_kept_with_how_near_was_asked() -> void:
	var cells := TileGrid.new(Vector2i(40, 8))
	for x in range(0, 21):
		cells.put(Vector2i(x, 5), ArenaGen.STONE)
	var map := MoveMap.new(cells, 7)
	var tile := Vector2i(15, 4)
	assert_false(map.turns(tile, 3), "the floor goes on for five columns more")
	assert_true(map.turns(tile, 9))
	assert_false(map.turns(tile, 3))


func test_a_line_of_sight_is_kept_with_where_it_is_from() -> void:
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(20.0, 300.0)
	wall.add_child(shape)
	_lab.add_child(wall)
	wall.global_position = _me.center() + Vector2(150.0, 0.0)
	await wait_physics_frames(2)
	var to := _me.center()
	assert_true(_brain.threat._clear(1, to + Vector2(80.0, 0.0), to))
	assert_false(_brain.threat._clear(1, to + Vector2(250.0, 0.0), to), "the wall is between them")
	wall.free()


# --- a search not paid for yet is not a place with no way to it (#192) ---


func test_exploring_waits_for_the_budget_and_forgets_nothing() -> void:
	_lab.map_room(_brain.tile_of(_me.global_position))
	_me.nav = _lab.nav
	_brain.plan_budget = PlanBudget.new(PlanBudget.MATCH_TICK)
	_brain._sense(0.1)
	_brain.explore.sight_timer = 0.0
	_brain.explore.note_sights(0.0)
	# (and somewhere its screen does not show now)
	var before := _brain.explore.square_of(_me.global_position) + Vector2i(0, -6)
	_brain.explore.explored[before] = true
	var looked := _brain.explore.explored.duplicate()
	var start: Vector2i = _me.nav.nearest(_brain.tile_of(_me.global_position))
	assert_ne(start, WorldNav.NONE, "it stands on ground it can find its way over")
	await wait_physics_frames(1)

	_brain.plan_budget.take(_lab, PlanBudget.MATCH_TICK)  # (another wizard has had this tick)
	assert_true(_brain.explore.choose_explore(start), "it goes on thinking of it")
	assert_eq(_brain.explore.explored, looked, "it knows still where it has looked")
	assert_ne(_brain.goal, "explore", "nothing is set out for unpaid")

	# a way found from somewhere else is not taken for one from here, paid for or not
	var spot: Vector2i = _brain.explore._pick["spots"][_brain.explore._pick["at"]]
	_brain.goals.ways._found[spot] = {"from": start + Vector2i(40, 0), "to": spot, "path": []}
	assert_true(_brain.explore.choose_explore(start))
	assert_eq(_brain.explore.explored, looked)

	for k in 60:
		await wait_physics_frames(1)
		if _brain.goal == "explore":
			break
		_brain.explore.choose_explore(start)
	assert_eq(_brain.goal, "explore", "once it is paid for, it sets out")


func test_a_search_that_waits_is_gone_on_with_at_the_next_look() -> void:
	_lab.map_room(_brain.tile_of(_me.global_position))
	_me.nav = _lab.nav
	_brain.plan_budget = PlanBudget.new(PlanBudget.MATCH_TICK)
	_brain._sense(0.1)
	await wait_physics_frames(1)
	_brain.plan_budget.take(_lab, PlanBudget.MATCH_TICK)
	_brain.goals.choose()
	assert_eq(_brain.goal, "", "its search is not paid for")
	_brain.goals.scored[0]["same"] = true
	for k in 4:  # (looks, a tenth of a second apart, well inside the second between errands)
		await wait_physics_frames(1)
		_brain.clock += 0.1
		_brain.goals.tick()
	assert_eq(_brain.goal, "explore")
	assert_true(_brain.goals.scored[0].has("same"), "the errands were not all weighed again for it")


func test_a_search_that_finds_nowhere_leaves_the_next_errand_to_be_taken() -> void:
	_lab.map_room(_brain.tile_of(_me.global_position))
	_me.nav = _lab.nav
	_brain.plan_budget = PlanBudget.new(PlanBudget.MATCH_TICK)
	_brain._sense(0.1)
	await wait_physics_frames(1)
	_brain.plan_budget.take(_lab, PlanBudget.MATCH_TICK)
	_brain.goals.choose()
	assert_true(_brain.explore.weighing)
	var start: Vector2i = _me.nav.nearest(_brain.tile_of(_me.global_position))
	var portal := {"id": 1, "lift": 0.0}
	_brain.goals.scored.append({"kind": "portal", "rate": 0.01, "portal": portal,
		"path": [start] as Array[Vector2i]})
	_brain.explore._job["round"] = 1  # (it has looked everywhere it can get to, twice over)
	_brain.explore._job["out"] = BrainExplore.RINGS
	_brain.goals.tick()
	assert_false(_brain.explore.weighing)
	assert_eq(_brain.goal, "portal")


func test_a_search_that_waits_forgets_nothing_when_it_is_off_the_map_of_ways() -> void:
	_lab.map_room(_brain.tile_of(_me.global_position))
	_me.nav = _lab.nav
	_brain.plan_budget = PlanBudget.new(PlanBudget.MATCH_TICK)
	_brain._sense(0.1)
	await wait_physics_frames(1)
	_brain.plan_budget.take(_lab, PlanBudget.MATCH_TICK)
	_brain.goals.choose()
	assert_true(_brain.explore.weighing)
	_brain.explore.explored[Vector2i(-1, -6)] = true  # (somewhere its screen does not show now)
	var looked := _brain.explore.explored.duplicate()
	_me.nav = WorldNav.new()  # (no ground it could stand on)
	_brain.goals.tick()
	assert_eq(_brain.explore.explored, looked)
	assert_true(_brain.explore.weighing, "it goes on once it stands somewhere")
