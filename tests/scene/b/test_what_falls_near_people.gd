extends GutTest

## Cave-ins and the ash storm's embers fall near the people, wherever their wizards are driven. On
## the dedicated server the arena's own wizard is no person: they once fell round it, and what a
## person saw fall on themselves was nowhere on the server and struck nobody.

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	remove_child(_host)
	_host.free()


func test_a_cave_in_comes_down_near_a_person_and_not_near_the_servers_own_wizard() -> void:
	var world := await _world_with_a_far_person("underground")
	world.stage_time = CaveLife.CAVE_IN_FIRST + CaveLife.CAVE_IN_WARNING + 2.0
	_all_near_the_person(world, await _fallen(world), CaveLife.CAVE_IN_STRETCH
		+ CaveLife.CAVE_IN_SPREAD)


func test_embers_fall_near_a_person_and_not_near_the_servers_own_wizard() -> void:
	var world := await _world_with_a_far_person("ashlands")
	world.stage_time = world.scenery.squall.delay + world.scenery.squall.length * 0.5
	_all_near_the_person(world, await _fallen(world), EmberRain.STRETCH)


## A world as the dedicated server has it: its own wizard is no person, and somebody else is.
func _world_with_a_far_person(biome: String) -> World:
	_host.state.first_biome = biome
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	get_tree().paused = false
	world.player.human = false
	world.rivals[0].human = true
	for at: Array in [[world.player, 0.25], [world.rivals[0], 0.75]]:
		var wizard: Wizard = at[0]
		wizard.set_physics_process(false)
		wizard.global_position.x = world.view_limits.size.x * float(at[1])
	return world


## Where each thing that falls in the next moments begins.
func _fallen(world: World) -> Array[float]:
	var out: Array[float] = []
	world.child_entered_tree.connect(func(node: Node) -> void:
		if node is FallingRock or node is LavaBall:
			out.append((node as Node2D).position.x))
	await wait_physics_frames(20)
	return out


func _all_near_the_person(world: World, fallen: Array[float], reach: float) -> void:
	assert_gt(fallen.size(), 0, "nothing fell")
	for x in fallen:
		assert_lt(absf(x - world.rivals[0].global_position.x), reach)
