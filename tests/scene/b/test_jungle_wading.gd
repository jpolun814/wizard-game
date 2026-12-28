extends GutTest

## A wizard walks through the widest pool with its piranhas alive and comes out on the other side:
## the jungle's water is a way, not a trap (#250).

var _host: MatchHost


func after_each() -> void:
	remove_child(_host)
	_host.free()


func test_a_wizard_wades_the_widest_pool_of_a_two_tree_jungle() -> void:
	await _wade(86)


func test_a_wizard_wades_the_widest_pool_of_a_one_tree_jungle() -> void:
	await _wade(56)


## The seed, of the first few dozen, whose jungle of this width has the widest of the deepest
## pools.
func _worst_seed(width: int) -> int:
	var best := 0
	var most := 0
	for seed_value in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for pond: Dictionary in SurfaceGen.build(width, "jungle", rng)["ponds"]:
			var size: int = (pond["b"] - pond["a"] + 1) * pond["depth"]
			if size > most:
				most = size
				best = seed_value
	return best


func _wade(width: int) -> void:
	var chosen := _worst_seed(width)
	_host = TestWorlds.host(self)
	_host.state.width_scale = 1.0
	_host.state.next_seed = chosen
	_host.state.first_biome = "jungle"
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	if width != world.graph.size.x:
		_host.state.next_seed = chosen
		world = await TestWorlds.next(_host, world, 1, "jungle")
	assert_eq(world.graph.size.x, width)
	var widest: Dictionary = world.graph.surface["ponds"][0]
	for pond: Dictionary in world.graph.surface["ponds"]:
		if (pond["b"] - pond["a"]) * pond["depth"] > (widest["b"] - widest["a"]) * widest["depth"]:
			widest = pond
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		pond.ensure_grid()
	var wizard: Wizard = null
	for seat: Wizard in world.seats:
		if wizard == null and seat != world.player:
			wizard = seat
		else:
			seat.untouchable = 1.0e9
	var tile := float(ArenaGen.TILE)
	var shore: float = widest["surface"] * tile
	wizard.global_position = Vector2((widest["a"] - 1.5) * tile, shore - 2.0)
	wizard.velocity = Vector2.ZERO
	await wait_physics_frames(30)
	var health := wizard.stamina
	var far: float = (widest["b"] + 2.0) * tile
	var frames := 0
	while wizard.global_position.x < far and frames < 900 and not wizard.dead:
		wizard.pad.walk = 1.0
		await get_tree().physics_frame
		frames += 1
	gut.p("width %d seed %d: pool %d wide %d deep, crossed in %d frames, %.0f stamina lost" % [width,
		world.seed_value, widest["b"] - widest["a"] + 1, widest["depth"], frames,
		health - wizard.stamina])
	assert_false(wizard.dead, "it lives")
	assert_gte(wizard.global_position.x, far, "it is out on the far side")
	assert_lt(wizard.global_position.y, shore + 4.0, "on the shore")
