extends GutTest

## The air in a wreck's hold reaches down to the sea floor under it, however that floor dips.

var _host: MatchHost


func after_each() -> void:
	remove_child(_host)
	_host.free()


func test_no_water_lies_between_a_hold_and_the_floor_under_it() -> void:
	var holds := 0
	var dipped := 0
	for seed_value: int in [11, 23, 37, 41, 58, 67]:
		_host = TestWorlds.host(self)
		_host.state.width_scale = 1.0
		_host.state.first_biome = "ocean"
		_host.state.next_seed = seed_value
		_host.go(TestWorlds.WORLD_SCENE)
		var world := await TestWorlds.built(_host)
		for wreck: Wreck in get_tree().get_nodes_in_group("wrecks"):
			var pocket := wreck.pocket
			var under := _water_under(world, pocket)
			assert_eq(under[0], 0, "seed %d, the hold at %s" % [seed_value, pocket.global_position])
			holds += 1
			dipped += 1 if under[1] >= World.TILE else 0
		if seed_value != 67:
			remove_child(_host)
			_host.free()
	assert_gt(holds, 0)
	assert_gt(dipped, 0, "some of these floors dip a row or more")


## [how many points between the pocket's floor line and the ground under it are in water, how far
## down the ground is at the deepest]
func _water_under(world: World, pocket: AirPocket) -> Array:
	var wet := 0
	var deepest := 0.0
	var x := -pocket.size.x * 0.5 + 1.0
	while x < pocket.size.x * 0.5:
		var down := 0.0
		while down < 320.0:
			var point := pocket.global_position + Vector2(x, down)
			if world.terrain().solid_at(point):
				break
			wet += 1 if Elements.wet_at(get_tree(), point) else 0
			down += 3.0
		deepest = maxf(deepest, down)
		x += 3.0
	return [wet, deepest]
