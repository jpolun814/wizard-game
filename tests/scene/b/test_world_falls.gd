extends GutTest

## What falls out of a world's own sky or roof: the same for everyone, wherever they stand.

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	remove_child(_host)
	_host.free()


func test_a_cave_in_is_the_same_wherever_this_machines_wizard_stands() -> void:
	var world := await _world_of("underground")
	var cave: CaveLife = world.scenery.timed.filter(
		func(node: Node) -> bool: return node is CaveLife)[0]
	# (a stalactite falls on whoever is under it, once, and is a rock of the same kind)
	(cave.get("_hangers") as Array).clear()
	var began := func() -> void: cave.set("_slot", -1)
	await _falls_do_not_follow_the_player(world, 32.5, 110, began)


func test_an_ash_storm_is_the_same_wherever_this_machines_wizard_stands() -> void:
	var world := await _world_of("ashlands")
	await _falls_do_not_follow_the_player(world, 40.0, 150, func() -> void: pass)


## Lets the same stretch of the world's age pass twice, the player at either end of the world, and
## looks at what comes down round a wizard in the middle.
func _falls_do_not_follow_the_player(world: World, age: float, ticks: int,
	begin: Callable) -> void:
	var tile := float(World.TILE)
	var other := world.living()[3]
	other.global_position = world.floor_under(Vector2(world.gen.world_size.x * 0.5 * tile, 3000.0))
	var seen: Array[Array] = []
	for column: int in [12, world.gen.world_size.x - 12]:
		world.player.global_position = world.floor_under(Vector2(column * tile, 3000.0))
		begin.call()
		world.stage_time = age
		seen.append(await _falls_near(world, other.global_position.x, ticks))
	assert_gt(seen[0].size(), 0, "nothing came down near them")
	assert_eq(seen[0], seen[1], "it came down in other places")


func _falls_near(world: World, x: float, ticks: int) -> Array:
	var known := {}
	var out := []
	var note := func(node: Node) -> void: known[node] = true
	for node in world.get_children():
		note.call(node)
	for _i in ticks:
		await get_tree().physics_frame
		for node in world.get_children():
			if not known.has(node) and (node is FallingRock or node is LavaBall):
				if absf(node.global_position.x - x) < 600.0:
					out.append(roundi(node.global_position.x))
			note.call(node)
	return out


func _world_of(biome: String) -> World:
	_host.state.first_biome = biome
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	for wizard: Wizard in world.seats:
		wizard.untouchable = 1.0e9
	return world
