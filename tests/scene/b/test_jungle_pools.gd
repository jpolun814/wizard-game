extends GutTest

## The jungle's pools as a world has them: water, a shoal that lives in it, and nobody starting in
## it (#250).

var _host: MatchHost


func after_each() -> void:
	remove_child(_host)
	_host.free()


func test_piranhas_live_in_the_jungle_and_no_one_starts_in_the_water() -> void:
	_host = TestWorlds.host(self)
	_host.state.width_scale = 1.0
	_host.state.first_biome = "jungle"
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	var ponds := get_tree().get_nodes_in_group("ponds")
	assert_gt(ponds.size(), 0, "the jungle has water")
	# the banks as they were dug, a row to a column, in the world as it is built
	var floors: PackedInt32Array = world.graph.surface["floor"]
	for span: Dictionary in world.graph.surface["ponds"]:
		for c in range(span["a"], span["b"] + 1):
			assert_eq(floors[c], span["surface"] + clampi(mini(c - span["a"] + 1, span["b"] - c + 1), 0,
				span["depth"]), "the pool's bed at column %d" % c)
	for wizard: Wizard in world.seats:
		assert_false(ponds.any(func(pond: Pond) -> bool: return pond.wet_at(wizard.global_position
			- Vector2(0.0, 4.0))), "%s starts in the water" % wizard.name)
	for pickup: PagePickup in get_tree().get_nodes_in_group("pages"):
		assert_false(world.graph.surface["ponds"].any(func(span: Dictionary) -> bool:
			return (pickup.position.x >= span["a"] * ArenaGen.TILE
				and pickup.position.x < (span["b"] + 1) * ArenaGen.TILE
				and pickup.position.y > span["surface"] * ArenaGen.TILE + 8.0)),
			"%s lies in the water" % pickup.name)
	for pond: Pond in ponds:
		pond.ensure_grid()  # (the fish keep to the water as it lies only once it flows)
	# longer than the fish last out of water
	await wait_seconds(Piranhas.STRANDED + 2.0)
	assert_eq(get_tree().get_nodes_in_group("shoals").size(), ponds.size(), "a shoal in each pool")
