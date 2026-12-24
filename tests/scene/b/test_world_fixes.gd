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
	Net.netserver = false
	Net.dedicated = false
	Net.leave()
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
	for field: PortalField in world.scenery.timed.filter(
			func(n: Node) -> bool: return n is PortalField):
		assert_true(field.walls != null, "the portals do not know of the closing walls")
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


func test_alone_the_person_and_the_last_rivals_falling_together_ends_in_the_waiting_room() -> void:
	var world := await _first_world()
	for rival: Wizard in world.rivals:
		rival.take_damage(100000)
	world.player.take_damage(100000)
	await _the_match_ends_in_the_waiting_room(world)


func test_alone_the_last_two_rivals_falling_together_ends_in_the_waiting_room() -> void:
	var world := await _first_world()
	var rivals := world.living()
	for rival: Wizard in rivals.slice(2):
		rival.take_damage(100000)
	world.player.take_damage(100000)
	world.match_end.stats.visible = false  # put away, to watch the other two
	await wait_physics_frames(40)
	for rival: Wizard in rivals.slice(0, 2):
		rival.take_damage(100000)
	await _the_match_ends_in_the_waiting_room(world)


func _the_match_ends_in_the_waiting_room(world: World) -> void:
	Engine.time_scale = 10.0
	await get_tree().create_timer(10.0).timeout
	assert_true(_host.current == world, "it left before the stats were put away")
	assert_true(world.match_end.stats.visible, "no stats to read")
	await _press("pause")
	assert_true(world.hud.is_paused(), "Esc is dead")
	assert_gt(world.hud.get_node("Pause").get_index(), world.match_end.stats.get_index(),
		"the menu is under the stats")
	await _press("pause")
	assert_false(world.hud.is_paused())
	world.match_end.stats.visible = false  # the person puts the stats away
	await get_tree().create_timer(5.0).timeout
	assert_true(_host.current is Lab, "stuck on the fallen screen")


func test_the_place_shown_is_the_one_taken_at_the_fall() -> void:
	var world := await _first_world()
	var rivals := world.living()
	for rival: Wizard in rivals.slice(5):
		rival.take_damage(100000)
	world.player.take_damage(100000)
	assert_eq(world.match_end.stats.placement, 6)
	for rival: Wizard in rivals.slice(0, 3):
		rival.take_damage(100000)
	world.hud.stats_requested.emit()
	assert_eq(world.match_end.stats.placement, 6, "looking again")
	var next := await _next_world(world, 1, "graveyard")
	assert_eq(next.match_end.stats.placement, 6, "in the next world")


func test_a_match_won_as_the_portal_pulls_ends_in_that_world() -> void:
	var world := await _first_world()
	var wins := int(Library.stats()["wins"])
	world.stage_time = float(world.state.plan()["seconds"]) - MatchState.WARNING
	Engine.time_scale = 10.0
	await get_tree().create_timer(MatchState.WARNING - World.PortalCollapse.PULL + 4.0, false).timeout
	assert_true(world.player.drawn, "nobody was pulled")
	world.match_end.debug_win()
	await get_tree().create_timer(MatchState.WARNING * 2.0, false).timeout
	assert_true(_host.current == world, "the won world gave way behind the stats")
	assert_true(world.match_end.stats.visible, "no stats to read")
	assert_false(world.player.drawn, "still held by the portal")
	assert_true(world.player.is_on_floor(), "the winner was not put down")
	assert_eq(int(Library.stats()["wins"]), wins + 1)
	world.match_end.stats.visible = false  # the person puts the stats away
	await get_tree().create_timer(3.0, false).timeout
	assert_true(_host.current is Epilogue, "the ending did not come")


## The host's word that it is over reaches a person who is reading their stats.
func test_the_end_from_another_machine_waits_for_this_persons_stats() -> void:
	for ending: Array in [[&"_end_with_epilogue", ["wizard", 0]], [&"_back_to_room", []]]:
		var world := await _first_world()
		world.player.take_damage(100000)
		world.callv(ending[0], ending[1])
		await wait_physics_frames(90)
		assert_true(_host.current == world and not world.leaving, "%s cut in" % ending[0])
		world.match_end.stats.visible = false  # the person puts the stats away
		await wait_physics_frames(120)
		assert_false(_host.current is World, "%s never came" % ending[0])
		_host.state.next_seed = 11


func test_someone_who_leaves_a_match_on_the_dedicated_server_falls() -> void:
	var world := await _world_on_the_server([1, 2, 3])
	Net.roster = [1, 0, 3]
	Net.roster_changed.emit()
	assert_true(world.seats[1].dead, "the one who left still stands")
	assert_false(world.seats[2].dead, "the one who stays fell")


func test_a_hurt_person_stays_hurt_in_the_next_world_of_the_dedicated_server() -> void:
	var world := await _world_on_the_server([1, 2])
	world.seats[1].max_stamina = 60.0
	world.seats[1].stamina = 25.0
	var next := await _next_world(world, 1, "graveyard")
	assert_eq(next.seats[1].max_stamina, 60.0)
	assert_eq(next.seats[1].stamina, 25.0)


func test_a_rift_picks_a_dry_standing_place_at_random() -> void:
	var world := await _first_world()
	var found := _rifts(world, world.player.global_position, 40)
	assert_gt(found.size(), 5, "the Rift lands in the same place every time")
	for spot: Vector2 in found:
		assert_true(world.nav.can_stand(Vector2i((spot / World.TILE).floor()) - Vector2i(0, 1)),
			"not a standing place: %s" % spot)
		assert_false(world.in_rock(spot + Vector2(0.0, -24.0)))
		for pond: Pond in get_tree().get_nodes_in_group("ponds"):
			assert_false(pond.wet_at(spot + Vector2(0.0, -4.0)), "in liquid: %s" % spot)
		assert_gt(spot.distance_to(world.player.global_position), 400.0)


func test_a_rift_stays_between_the_closing_walls() -> void:
	var world := await _last_world("graveyard")
	var walls: ClosingWalls = world.get_children().filter(
		func(n: Node) -> bool: return n is ClosingWalls)[0]
	walls.state.hurry = 0.001  # the walls have been closing for a long time
	await wait_physics_frames(2)
	walls.set("_age", 1000.0)
	var found := _rifts(world, Vector2(walls.safe_left() + 100.0, world.player.global_position.y), 40)
	assert_gt(found.size(), 0)
	for spot: Vector2 in found:
		assert_between(spot.x, walls.safe_left(), walls.safe_right(), "past a wall")


func test_a_rift_in_the_sea_or_the_sky_lands_where_wizards_may_start() -> void:
	var first := await _first_world()
	var world := first
	for biome: String in ["ocean", "sky"]:
		world = await _next_world(world, 1, biome)
		var found := _rifts(world, world.player.global_position, 40)
		assert_gt(found.size(), 2, biome)
		var starts := world.spawn_tiles.map(func(t: Vector2i) -> Vector2: return world.stand_at(t))
		for spot: Vector2 in found:
			assert_has(starts, spot, biome)


func test_a_rift_with_nowhere_to_go_costs_nothing() -> void:
	var world := await _first_world()
	world.player.ledger = Ledger.complete()
	world.nav = WorldNav.new()  # no ground to land on
	var most := world.player.max_stamina
	var breath := world.player.stamina
	var at := world.player.global_position
	assert_false(world.rituals.said(world.player, "rift", 1.0, false))
	assert_eq(world.player.max_stamina, most)
	assert_eq(world.player.stamina, breath)
	assert_eq(world.player.global_position, at)


func test_no_rival_starts_on_the_players_own_place_in_a_jungle() -> void:
	var world := await _first_world()
	var shared := 0
	for seed_value in 8:
		_take_the_places_of(world, seed_value, "jungle", 1)
		for start in world.spawn_tiles:
			world.start_tile = start
			var places := world.places()
			shared += 1 if places.slice(1).has(places[0]) else 0
	assert_eq(shared, 0, "starts with a rival on the player's place")


func test_eight_wizards_have_eight_places_to_stand_in_every_castle() -> void:
	# (the last stage's width holds one castle: only the debug panel builds it)
	for stage in MatchState.STAGES.size():
		var state := MatchState.new()
		state.stage = stage
		state.forced_biome = "castle"
		var plan := state.plan()
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		var built := WorldBuilder.make(rng, "castle", plan["caves"],
			Vector2i(plan["width"], MatchState.HEIGHT))
		var spawns: Array[Vector2i] = built["spawns"]
		var shut := WorldBuilder.shut(built)
		var nav := WorldNav.new()
		nav.build(shut["cells"], built["size"].y, shut["barred"], spawns[0], shut["climbs"],
			spawns.slice(1))
		var distinct := {}
		for tile in spawns:
			distinct[tile] = true
			assert_true(nav.can_stand(tile), "stage %d: nowhere to stand at %s" % [stage, tile])
		assert_eq(distinct.size(), World.WIZARDS, "stage %d: places given twice" % stage)


## Gives a world the ground plan and starting places of another, with nothing built from them.
func _take_the_places_of(world: World, seed_value: int, biome: String, stage: int) -> void:
	var state := MatchState.new()
	state.stage = stage
	state.forced_biome = biome
	var plan := state.plan()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var built := WorldBuilder.make(rng, biome, plan["caves"],
		Vector2i(plan["width"], MatchState.HEIGHT))
	world.graph = built["graph"]
	world.spawn_tiles = built["spawns"]
	world.seed_value = seed_value


func _rifts(world: World, from: Vector2, times: int) -> Array:
	var found := {}
	for i in times:
		found[world.rift_spot(from, world.player)] = true
	return found.keys()


func _press(action: String) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = pressed
		Input.parse_input_event(event)
		await get_tree().process_frame
		await get_tree().process_frame


func test_a_network_matchs_ai_level_is_forgotten_at_the_menu() -> void:
	_host.state.level = 2  # as the lobby sets it from its players' ratings
	_host.go(Net.MENU)
	await wait_physics_frames(3)
	_host.go("res://scenes/duel.tscn")
	var duel: Duel = await _wait_duel()
	assert_eq(duel.rival.brain.level, BrainLevel.LEVELS, "the duel plays at the old match's level")


func test_insight_names_schools_as_players_know_them() -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(2)  # the room's buttons are dressed a frame after they are made
	var mob := Mob.new()
	var named := 0
	for kind: String in Mob.kinds:
		var data: MobKind = Mob.kinds[kind]
		mob.kind = kind
		var text: String = lab.insight.call("_about_creature", mob)
		for school: String in [data.weak, data.resist]:
			if school != "":
				named += 1
				assert_string_contains(text, "]%s[/color]" % SpellData.school_name(school), kind)
	assert_gt(named, 0)
	mob.free()
	TestStage.close(lab)


func test_someone_who_left_the_lobby_no_longer_counts_toward_the_ai_level() -> void:
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_server(0), OK)
	multiplayer.multiplayer_peer = peer
	Net.roster = [1, 2]
	var lab := TestStage.open(self)
	await wait_physics_frames(2)
	lab.get("_touched")[2] = true  # they touched the book, rated 9
	lab.get("_ratings")[2] = 9.0
	Net.roster = [1]
	Net.roster_changed.emit()
	await wait_physics_frames(2)
	lab.call("_stepped_in", 1.0)  # the host touches it: the match begins
	assert_eq(lab.state.level, 1)
	TestStage.close(lab)
	Net.leave()


## The first world of a match as the dedicated server has it, with these people in its seats.
func _world_on_the_server(people: Array[int]) -> World:
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_server(0), OK)
	multiplayer.multiplayer_peer = peer
	Net.roster = people
	Net.netserver = true
	Net.server_drives = true
	Net.dedicated = true
	return await _first_world()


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
		if seat == from.player:
			vitals.append({"alive": not seat.dead, "max": seat.max_stamina, "stamina": seat.stamina})
		elif is_instance_valid(seat) and not seat.dead:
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
