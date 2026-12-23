extends GutTest

## Faults that only show in a built world: the clock, the duel's rounds, how a match ends.

const WORLD_SCENE := "res://scenes/world.tscn"

var _host: MatchHost


func before_each() -> void:
	MatchRecorder.silent = true
	Dice.reset(5)
	_host = MatchHost.new()
	add_child(_host)
	_host.state.arrive_by_portal = false
	_host.state.random_start = false
	_host.state.width_scale = 0.35
	_host.state.next_seed = 11


func after_each() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	remove_child(_host)
	_host.free()


func test_the_clock_runs_in_the_last_world_and_it_never_collapses() -> void:
	var world := await _last_world("portals")
	var before := world.stage_time
	await wait_physics_frames(30)
	assert_gt(world.stage_time, before + 0.3, "the last world's clock stands still")
	assert_false(world.stages.collapsing(), "the last world must never collapse")
	assert_false(world.leaving)


func test_a_duel_paused_between_rounds_does_not_load_the_next_one_behind_the_menu() -> void:
	_host.go("res://scenes/duel.tscn")
	var duel: Duel = await _wait_duel()
	duel.rival.take_damage(100000)
	duel.hud.toggle_pause()
	Engine.time_scale = 10.0
	await get_tree().create_timer(Duel.NEXT_ROUND_IN + 1.0, true).timeout
	assert_true(_host.current == duel, "the next round loaded behind the pause menu")
	assert_true(duel.hud.is_paused())
	duel.hud.toggle_pause()
	var next: Duel = await _wait_duel(duel)
	assert_not_null(next, "the next round still comes once the menu is shut")
	assert_false(get_tree().paused)


func _wait_duel(previous: Duel = null) -> Duel:
	for _i in 600:
		await get_tree().process_frame
		if _host.current is Duel and _host.current != previous:
			await wait_physics_frames(2)
			return _host.current
	return null


func _first_world(biome := "graveyard") -> World:
	_host.state.first_biome = biome
	_host.go(WORLD_SCENE)
	return await _wait_world()


## The fourth world of a match, in this biome, reached as a collapse reaches it.
func _last_world(biome: String) -> World:
	var first := await _first_world()
	return await _next_world(first, MatchState.STAGES.size() - 1, biome)


## The world a collapse of this one leads to, as the stage and biome asked for.
func _next_world(from: World, stage: int, biome: String) -> World:
	var vitals: Array[Dictionary] = []
	for seat: Wizard in from.seats:
		if is_instance_valid(seat) and not seat.dead:
			vitals.append({"alive": true, "max": seat.max_stamina, "stamina": seat.stamina})
		else:
			vitals.append({"alive": false})
	var state := _host.state
	state.stage = stage - 1
	state.next_seed = state.advance(from.ledgers, vitals, Incantation.seed_count())
	state.forced_biome = biome
	_host.go(WORLD_SCENE)
	return await _wait_world(from)


func _wait_world(previous: World = null) -> World:
	for _i in 120:
		await get_tree().process_frame
		if _host.current is World and _host.current != previous:
			var world: World = _host.current
			for rival: Wizard in world.rivals:
				if is_instance_valid(rival) and rival.brain != null:
					rival.brain.dormant = true
			await wait_physics_frames(2)
			return world
	fail_test("no world was built")
	return null
