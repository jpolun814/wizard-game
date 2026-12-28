extends GutTest

const WORLD_SCENE := preload("res://scenes/world.tscn")

var _was_silent := MatchRecorder.silent  # (the tests here quiet it, and give it back)


func after_each() -> void:
	MatchRecorder.silent = _was_silent


func test_portal_collapse_carries_ledger_vitals_and_snail() -> void:
	MatchRecorder.silent = true
	var host := MatchHost.new()
	add_child(host)
	var state := host.state
	state.arrive_by_portal = false
	state.random_start = false
	state.width_scale = 0.35
	state.first_biome = "graveyard"
	state.next_seed = 11
	host.go(WORLD_SCENE.resource_path)
	var w1 := await _wait_world(host)
	assert_not_null(w1)

	w1.player.ledger = Ledger.of(["Ignite"])
	w1.player.ledger.learn("Ignite")
	w1.ledgers[w1.my_seat()] = w1.player.ledger
	w1.player.max_stamina = 140.0
	w1.player.stamina = 140.0
	var rival: Wizard = null
	for r: Wizard in w1.rivals:
		if is_instance_valid(r) and not r.dead:
			rival = r
			break
	assert_not_null(rival)
	var snail := InvincibleSnail.conjure(
		w1, rival.global_position + Vector2(96, 0), rival, w1.player, "Snail"
	)
	assert_not_null(snail)
	await wait_physics_frames(3)
	var carried_snails := InvincibleSnail.carry_on(w1)
	assert_eq(carried_snails.size(), 1)
	assert_almost_eq(w1.player.max_stamina, 140.0, 0.5)

	var vitals: Array[Dictionary] = []
	for seat: Wizard in w1.seats:
		if is_instance_valid(seat):
			vitals.append({"alive": not seat.dead, "max": seat.max_stamina, "stamina": seat.stamina})
		else:
			vitals.append({"alive": false, "max": 0.0, "stamina": 0.0})
	state.snails = carried_snails
	state.next_seed = state.advance(w1.ledgers, vitals, Incantation.seed_count())
	host.go(WORLD_SCENE.resource_path)
	var w2 := await _wait_world(host, w1)
	assert_not_null(w2)
	await wait_physics_frames(4)
	assert_true(w2.carried)
	assert_eq(w2.state.stage, 1)
	assert_eq(w2.player.ledger.level("Ignite"), 2)
	assert_false(w2.player.dead, "arriving snail must not kill a starting wizard")
	assert_almost_eq(w2.player.max_stamina, 140.0, 0.5)
	var snails := get_tree().get_nodes_in_group("snails")
	assert_gt(snails.size(), 0)
	assert_eq(String(snails[0].name), "Snail_brought_%d_1" % carried_snails[0]["seat"],
		"named for its quarry, as on every machine")
	assert_eq(MatchStats.owner_of(snails[0]), w2.player, "still the doing of whoever sent it")
	for s: Node2D in snails:
		assert_gt(s.global_position.distance_to(SpellTargets.center_of(w2.player)), 100.0)

	# ClosingWalls shrinks safe zone and marks outside as danger_at.
	var walls := ClosingWalls.new()
	walls.state = state
	w2.add_child(walls)
	w2.stage_time = ClosingWalls.GRACE + 10.0
	walls.call("_physics_process", 0.016)
	var left := walls.safe_left()
	var right := walls.safe_right()
	assert_lt(left, right)
	assert_true(walls.danger_at(Vector2(left - 200.0, 0.0)))
	assert_false(walls.danger_at(Vector2((left + right) * 0.5, 0.0)))
	walls.queue_free()

	# Eyes visibility rules and MovePlan sanity on live world nav.
	var far_spot := w2.player.global_position + Vector2(2000.0, 0.0)
	assert_false(w2.player.eyes.sees_point(far_spot))
	var nav_ground := w2.nav.ground()
	var from := Vector2i(
		floori(w2.player.global_position.x / ArenaGen.TILE),
		floori(w2.player.global_position.y / ArenaGen.TILE) - 1,
	)
	var plan := MovePlan.new(nav_ground, from, from + Vector2i(2, 0), {})
	var _done := plan.work(2000)
	assert_true(plan.cost() >= 0.0)

	remove_child(host)
	host.free()


## The person's machine asks the caster whether a press is the screen's before it is a stroke's.
func test_the_stats_screen_takes_the_presses_over_it() -> void:
	MatchRecorder.silent = true
	var host := MatchHost.new()
	add_child(host)
	host.state.arrive_by_portal = false
	host.state.random_start = false
	host.state.width_scale = 0.35
	host.state.first_biome = "graveyard"
	host.state.next_seed = 11
	host.go(WORLD_SCENE.resource_path)
	var world := await _wait_world(host)
	var middle := get_viewport().get_visible_rect().get_center()
	var taken := func() -> bool:
		return world.caster.blocked_rects.any(func(r: Rect2) -> bool: return r.has_point(middle))
	await wait_process_frames(2)
	assert_false(taken.call(), "the middle of the screen is the world's")
	world.match_end.debug_lose()
	await wait_process_frames(2)
	assert_true(world.match_end.stats.visible)
	assert_true(taken.call(), "and the stats screen's while it is up")
	remove_child(host)
	host.free()


## A person who falls inside a Flytrap watches on unseen: the plant letting go does not draw them.
func test_a_person_who_falls_inside_a_flytrap_stays_unseen() -> void:
	var host := TestWorlds.host(self)
	host.state.first_biome = "graveyard"
	host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(host)
	var trap := Flytrap.new()
	trap.position = world.player.global_position
	world.add_child(trap)
	await wait_until(func() -> bool: return not world.player.visible, 3.0, "swallowed")
	world.match_end.debug_lose()
	assert_true(world.match_end.spectating)
	await wait_process_frames(2)
	trap.free()
	await wait_process_frames(2)
	assert_false(world.player.visible, "watching")
	remove_child(host)
	host.free()


func _wait_world(host: MatchHost, previous: World = null) -> World:
	for _i in 30:
		await get_tree().process_frame
		if host.current is World and host.current != previous:
			await wait_physics_frames(2)
			return host.current as World
	return null
