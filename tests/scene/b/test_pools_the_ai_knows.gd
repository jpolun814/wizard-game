extends GutTest

## What a way is planned with of a pool that has run into a pit beside its middle: it harms or slows
## there as any other does.

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	remove_child(_host)
	_host.free()


## (#286: the middle of the box round such a pool is rock, and nothing harms there)
func test_piranhas_in_a_pool_with_a_pit_off_its_middle_are_not_taken_for_harmless() -> void:
	var world := await _world()
	var pool := await _pool_with_a_pit(world)
	var shoal := Piranhas.new()
	shoal.water = Rect2(pool.position, Vector2(pool.width, pool.depth))
	shoal.pond = pool
	world.add_child(shoal)
	await wait_physics_frames(2)
	assert_true(shoal.peril_at(shoal.peril_box().get_center()).is_empty(), "no case")
	_check_known(world, shoal)


## The plan strikes a shoal where there is water to carry the lightning, even where the middle of
## its pool is dry ground: the strike would else do nothing, and be taken to have ended them.
func test_a_shoal_is_struck_where_its_water_is() -> void:
	var world := await _world()
	var ground: Terrain = world.get("_ground")
	var at: Vector2 = world.player.global_position
	for side: float in [-1.0, 1.0]:
		ground.dig(at + Vector2(side * 70.0, 0.0), 40.0, 80.0)
	var pool: Pond = null
	for side: float in [-1.0, 1.0]:
		pool = PondQueries.spill(world, ground, at + Vector2(side * 70.0, 20.0), 6.0, false)
		pool.ensure_grid()
	await wait_physics_frames(90)
	var shoal := Piranhas.new()
	shoal.water = Rect2(pool.position, Vector2(pool.width, pool.depth))
	shoal.pond = pool
	world.add_child(shoal)
	await wait_physics_frames(2)
	var middle := shoal.peril_box().get_center().x
	assert_eq(pool.grid.surface_at(middle), INF, "no case: water in the middle")
	var peril := PlanPerils.new([])
	peril.bear_in_mind([shoal], Vector2i.ZERO, Vector2i.ONE)
	for k in peril.items.size():
		if peril.items[k]["does"].is_empty():
			continue
		var struck := peril.strike_at(k, shoal.peril_box().position + Vector2(-80.0, -10.0))
		assert_false(shoal.peril_at(struck).is_empty(), "struck where it does not harm")
		var fish: int = shoal.get("_fish").size()
		shoal.shock(struck)
		assert_true(not shoal.alive() or shoal.get("_fish").size() < fish, "the strike did nothing")


## (and the middle of the whole space a flowing pool of lava has lies under its bed)
func test_a_flow_of_lava_is_not_taken_for_harmless() -> void:
	var world := await _world()
	var pool := PondQueries.spill(world, world.get("_ground"),
		world.player.global_position + Vector2(0.0, -8.0), 12.0, true)
	pool.ensure_grid()
	await wait_physics_frames(60)
	assert_true(pool.peril_at(pool.region().get_center()).is_empty(), "no case: lava in the middle")
	_check_known(world, pool)


func _world() -> World:
	_host.state.first_biome = "graveyard"
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	world.player.untouchable = 1.0e9
	return world


## The plan and the memory both have the harm of a danger.
func _check_known(world: World, danger: Node) -> void:
	var box: Rect2 = danger.peril_box()
	var peril := PlanPerils.new([])
	peril.bear_in_mind([danger], Vector2i.ZERO, Vector2i.ONE)
	assert_true(peril.items.any(func(item: Dictionary) -> bool: return not item["does"].is_empty()),
		"planned with as harmless")
	var known := BrainNotice.Remembered.new()
	known.node = danger
	known.eyes = world.player.eyes
	known.look(box.get_center())
	assert_false(known.does.is_empty(), "remembered as harmless")
	assert_eq(_outside(danger).size(), 0, "places it harms outside the box it gives")


## A shallow pool on level ground, with a pit 120 px deep dug 70 px off its middle.
func _pool_with_a_pit(world: World) -> Pond:
	var ground: Terrain = world.get("_ground")
	var at: Vector2 = world.player.global_position
	var pool := PondQueries.spill(world, ground, at + Vector2(0.0, -8.0), 60.0, false)
	pool.ensure_grid()
	ground.dig(at + Vector2(70.0, 0.0), 40.0, 120.0)
	await wait_physics_frames(90)
	return pool


## The places round a danger where it harms, but which are not in the box it gives.
func _outside(danger: Node) -> Array:
	var box: Rect2 = danger.peril_box()
	var out := []
	for x in range(int(box.position.x) - 60, int(box.end.x) + 60, 6):
		for y in range(int(box.position.y) - 60, int(box.end.y) + 60, 6):
			var at := Vector2(x, y)
			if not box.has_point(at) and not danger.peril_at(at).is_empty():
				out.append(at)
	return out
