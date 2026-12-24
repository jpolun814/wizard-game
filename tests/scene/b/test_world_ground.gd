extends GutTest

## The ground and the liquid of a built world: what a pit leaves, and lava that cools.

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	remove_child(_host)
	_host.free()


## Lava that has come to rest goes on dulling: its body is colored again as it cools.
func test_lava_lying_still_goes_on_darkening() -> void:
	var world := await _first_world()
	world.player.untouchable = 1.0e9
	var pool := PondQueries.spill(world, world.get("_ground"),
		world.player.global_position + Vector2(0.0, -8.0), 40.0, true)
	pool.cools = true
	pool.ensure_grid()
	await wait_physics_frames(5)
	# (stopped where it is, as liquid at rest is, without the half minute it takes to get there)
	pool.set_physics_process(false)
	pool.grid.settle()
	pool.queue_redraw()
	await wait_physics_frames(20)
	var fresh := _first_color(pool)
	pool.set("_heat", 0.2)
	pool.queue_redraw()
	await wait_physics_frames(5)
	assert_lt(_first_color(pool).r, fresh.r, "no darker than when it came to rest")


func _first_color(pool: Pond) -> Color:
	var mesh: ArrayMesh = pool.get("_mesh")
	var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	return colors[0]


## What the ground says by point (water and the AI's map ask it) is the pit that was cut: up into a
## roof, and across to a pit beside it.
func test_the_ground_by_point_knows_the_whole_of_a_pit() -> void:
	var world := await _first_world()
	var ground: Terrain = world.get("_ground")
	var roofs := _edges_facing(ground, -1.0)
	var floors := _edges_facing(ground, 1.0)
	var wrong := 0
	var dug := 0
	for i in range(0, roofs.size(), maxi(roofs.size() / 8, 1)):
		var box := Rect2(roofs[i] - Vector2(200.0, 200.0), Vector2(400.0, 320.0))
		var before := _told_wrong(ground, box)
		if ground.dig(roofs[i], 60.0, 110.0):
			dug += 1
			wrong += _new_among(_told_wrong(ground, box), before)
	for i in range(0, floors.size(), maxi(floors.size() / 8, 1)):
		var box := Rect2(floors[i] - Vector2(200.0, 100.0), Vector2(520.0, 260.0))
		var before := _told_wrong(ground, box)
		# two pits with less rock between them than may stand
		var one := ground.dig(floors[i], 40.0, 80.0)
		if ground.dig(floors[i] + Vector2(125.0, 0.0), 40.0, 80.0) and one:
			dug += 1
			wrong += _new_among(_told_wrong(ground, box), before)
	assert_gt(dug, 4, "too few pits dug to tell")
	assert_eq(wrong, 0, "points where the ground says other than its outlines")


## The middles of long stretches of the outlines that face down (-1, a roof) or up (1, a floor).
func _edges_facing(ground: Terrain, way: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for outline: PackedVector2Array in ground.air_in(Rect2(-1e6, -1e6, 2e6, 2e6)):
		for k in outline.size():
			var a := outline[k]
			var b := outline[(k + 1) % outline.size()]
			if (b.x - a.x) * way > 0.9 * a.distance_to(b) and a.distance_to(b) > 40.0 and a.y > 400.0:
				out.append((a + b) * 0.5)
	return out


## The points of a box where the ground by point differs from its outlines.
func _told_wrong(ground: Terrain, box: Rect2) -> Array:
	var rock: RockWorld = ground.get("_rock_world")
	var out := []
	for y in range(int(box.position.y), int(box.end.y), 4):
		for x in range(int(box.position.x), int(box.end.x), 4):
			var at := Vector2(x, y)
			if ground.solid_at(at) != rock.solid_at(at):
				out.append(at)
	return out


## How many of these points were not among those before.
func _new_among(points: Array, before: Array) -> int:
	return points.filter(func(at: Vector2) -> bool: return not before.has(at)).size()


## The first world of a match, once it stands.
func _first_world() -> World:
	_host.state.first_biome = "graveyard"
	_host.go(TestWorlds.WORLD_SCENE)
	return await TestWorlds.built(_host)
