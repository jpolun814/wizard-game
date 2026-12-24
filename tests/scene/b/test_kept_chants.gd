extends GutTest

## A chant that holds for the match goes on in its later worlds, for an AI wizard as for a person.

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	remove_child(_host)
	_host.free()


func test_darkvision_said_in_one_world_still_shows_the_dark_in_the_next() -> void:
	_host.state.first_biome = "graveyard"
	_host.go(TestWorlds.WORLD_SCENE)
	var world: World = await TestWorlds.built(_host, null)
	for wizard: Wizard in [world.player, world.rivals[0]]:
		world.rituals.grant(wizard, "darkvision")
		assert_true(world.rituals.has_sight(wizard))
	var speaker := String(world.rivals[0].name)
	var silent := String(world.rivals[1].name)
	var next: World = await TestWorlds.next(_host, world, 1, "underground")
	await wait_physics_frames(3)
	var rival := next.get_node(speaker) as Wizard
	assert_not_null(rival.brain, "an AI wizard")
	assert_true(rival.ledger.is_settled("darkvision"), "it holds for the match")
	assert_true(next.rituals.has_sight(next.player), "the person sees by it again")
	assert_true(next.rituals.has_sight(rival), "and so does the AI wizard who said it")
	assert_false(next.rituals.has_sight(next.get_node(silent) as Wizard), "but not one who did not")
	rival.dead = true
	for flare: Flare in get_tree().get_nodes_in_group("flares"):
		if flare.caster == rival:
			flare.free()
	await wait_physics_frames(3)
	assert_false(next.rituals.has_sight(rival), "nor one who has fallen")
