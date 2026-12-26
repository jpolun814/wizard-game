extends GutTest

## Faults that only show in a built world: the clock, the duel's rounds, how a match ends.

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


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


## The walls, the creatures and the lava go on round a winner who reads their stats.
func test_nothing_beats_the_winner_of_a_decided_match() -> void:
	var world := await _first_world()
	world.match_end.debug_win()
	await wait_physics_frames(60)
	assert_true(world.match_end.won)
	world.player.take_damage(100000)
	assert_eq(world.player.max_stamina, Wizard.MAX_STAMINA, "a blow landed")
	WizardBody.lose_max(world.player, 100000.0)  # as a long time under water does
	assert_false(world.player.dead, "the winner fell")
	await wait_physics_frames(60)
	assert_eq(world.match_end.stats, null, "stats of a fallen wizard came up")
	assert_eq(world.state.stats.place, 1)


## The F1 panel's win and loss go past every safety a wizard can be in, and both shapes.
func test_the_panels_win_beats_a_rival_in_any_safety() -> void:
	var world := await _first_world()
	var rivals := world.living()
	assert_gt(rivals.size(), 6, "a rival for each safety")
	rivals[0].take_damage(1)  # just struck
	rivals[1].untouchable = 30.0  # as after a second chance
	rivals[2].frozen_time = 30.0
	rivals[3].mending.arm()
	rivals[4].veil = 3
	rivals[5].bear.begin()
	rivals[6].golem.begin()
	world.match_end.debug_win()
	assert_eq(world.living().size(), 0, "one was left standing")


func test_the_panels_loss_beats_a_person_in_any_safety() -> void:
	var world := await _first_world()
	world.player.mending.arm()
	world.player.bear.begin()
	world.player.untouchable = 30.0
	world.match_end.debug_lose()
	assert_true(world.player.dead)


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


## What is asked for a moment later is not asked of a node that has gone by then: a button, a ball
## in an eruption, a decoy whose familiar has not come yet, a world left as it was made.
func test_nothing_is_asked_of_a_node_that_has_gone() -> void:
	var world := await _first_world()
	var button := Button.new()
	add_child(button)
	button.free()
	var ball := LavaBall.new()
	world.add_child(ball)
	ball.free()
	world.player.ledger.set_familiar("Fire")
	var decoy := Decoy.new()
	decoy.state = world.state
	decoy.caster = world.player
	decoy.look = world.player.look
	world.add_child(decoy)
	decoy.free()
	await wait_process_frames(3)
	assert_engine_error_count(0)


func test_a_decoy_stands_on_a_bough_and_a_platform_as_its_wizard_does() -> void:
	var world := await _first_world("jungle")
	var space := world.get_world_2d()
	var at := Vector2.INF
	for body: Node in get_tree().get_nodes_in_group("canopy"):
		for shape: Node2D in body.get_children().filter(
				func(child: Node) -> bool: return child is CollisionShape2D or child is CollisionPolygon2D):
			var top := SpellTargets.ground_below(space, shape.global_position + Vector2(0.0, -40.0))
			if at == Vector2.INF and SpellTargets.solid_below(space, top).y > top.y + 120.0:
				at = top
	assert_ne(at, Vector2.INF, "a bough with air under it")
	var platform := StaticBody2D.new()
	platform.collision_layer = 16
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(120.0, 10.0)
	shape.one_way_collision = true
	platform.add_child(shape)
	platform.position = at + Vector2(2000.0, -600.0)
	world.add_child(platform)
	await wait_physics_frames(2)
	for spot: Vector2 in [at, platform.position + Vector2(0.0, -5.0)]:
		var decoy := Decoy.new()
		decoy.state = world.state
		decoy.caster = world.player
		decoy.look = world.player.look
		decoy.position = spot
		world.add_child(decoy)
		await wait_physics_frames(40)
		assert_almost_eq(decoy.global_position.y, spot.y, 2.0, "it stays where its wizard would")
		# walked far enough to leave it, it drops
		world.player.pad.record.decoy = 1.0
		world.player.set_physics_process(false)
		await wait_physics_frames(150)
		assert_gt(decoy.global_position.y, spot.y + 60.0, "and falls off its end")
		world.player.pad.record.decoy = 0.0
		decoy.free()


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


func _wait_duel(previous: Duel = null) -> Duel:
	for _i in 600:
		await get_tree().process_frame
		if _host.current is Duel and _host.current != previous:
			await wait_physics_frames(2)
			return _host.current
	return null


func _first_world(biome := "graveyard") -> World:
	_host.state.first_biome = biome
	_host.go(TestWorlds.WORLD_SCENE)
	return await _wait_world()


## The fourth world of a match, in this biome, reached as a collapse reaches it.
func _last_world(biome: String) -> World:
	var first := await _first_world()
	return await _next_world(first, MatchState.STAGES.size() - 1, biome)


## The world a collapse of this one leads to, as the stage and biome asked for.
func _next_world(from: World, stage: int, biome: String) -> World:
	return await TestWorlds.next(_host, from, stage, biome)


func _wait_world(previous: World = null) -> World:
	var world := await TestWorlds.built(_host, previous)
	assert_not_null(world, "no world was built")
	return world
