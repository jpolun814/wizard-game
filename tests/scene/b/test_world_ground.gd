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


## The top of the ground is found from however high, and from on it, just over it and in it, in a
## world with caves under its floor and in one with none.
func test_the_ground_is_found_from_any_height_over_it_and_from_in_it() -> void:
	for biome: String in ["underground", "ashlands"]:
		var world := await _first_world(biome)
		var space := world.get_world_2d()
		var asked := 0
		var wrong := {}
		for column in range(SurfaceGen.MARGIN + 4, world.gen.world_size.x - SurfaceGen.MARGIN - 4, 3):
			var x := (column + 0.5) * World.TILE
			var row: int = world.gen.sky_floor[column - world.gen.sky_xl]
			if biome == "underground":  # (its sky ends at the roof: its ground is lower)
				row = floori(world.floor_under(Vector2(x, (row + 6.0) * World.TILE)).y / World.TILE)
			var top := world.terrain().surface_near(x, row * float(World.TILE))
			for off: float in [-600.0, -30.0, -1.0, 0.0, 1.0, 12.0, 30.0]:
				var at := Vector2(x, top + off)
				if off < 0.0 and world.terrain().solid_at(at):
					continue  # (the roof of a mouth is that near)
				asked += 1
				for found: Vector2 in [SpellTargets.ground_below(space, at),
					SpellTargets.solid_below(space, at), SpellTargets.surface_over(space, at)]:
					if absf(found.y - top) > 4.0:
						wrong[off] = int(wrong.get(off, 0)) + 1
		assert_gt(asked, 300)
		assert_eq(wrong, {}, "%s: answers off the ground, by how far from it was asked" % biome)
		await _leave(world)


## A block of rock in the middle of a cave, larger than a chunk, is not painted as open cave.
func test_a_large_block_of_rock_in_a_cave_is_drawn_as_rock() -> void:
	var world := await _first_world()
	var rock := PaintedAir.new()
	world.add_child(rock)
	var side := RockWorld.CHUNK * float(World.TILE)
	# (air is on the left of the way an outline runs)
	rock.setup([_square(0.0, side * 5.0, true), _square(side * 1.5, side * 3.5, false)])
	for key: Vector2i in [Vector2i(2, 2), Vector2i(0, 2)]:
		rock.painted = 0
		rock.paint(rock, key, false)
		assert_eq(rock.solid_at((Vector2(key) + Vector2(0.5, 0.5)) * side), key == Vector2i(2, 2))
		assert_eq(rock.painted, 0 if key == Vector2i(2, 2) else 1, "%s" % key)


func _square(from: float, to: float, air: bool) -> PackedVector2Array:
	var out := PackedVector2Array([Vector2(from, from), Vector2(to, from), Vector2(to, to),
		Vector2(from, to)])
	if (Contour.area(out) < 0.0) != air:
		out.reverse()
	return out


## What a Sinkhole took away is open air to both of an AI wizard's maps: the ways on foot, and the
## ways by spells.
func test_the_ways_by_spells_know_of_a_pit_that_was_dug() -> void:
	var world := await _first_world("ashlands")
	var at := world.floor_under(world.player.global_position)
	var ground: Terrain = world.get("_ground")
	assert_true(ground.dig(at, 60.0, 110.0))
	await wait_seconds(World.NAV_DELAY + 0.3)
	var tiles: Dictionary = world.get("_dug_tiles")
	assert_gt(tiles.size(), 0)
	var rock := tiles.keys().filter(func(tile: Vector2i) -> bool:
		return world.nav.ground().solid(tile))
	assert_eq(rock, [], "dug, and still rock to the ways by spells")
	_leave(world)


## A cave's outline is a closed loop, and a pit dug where its list of points begins is as whole as
## one dug anywhere else along it.
func test_a_pit_where_an_outline_begins_is_whole() -> void:
	var round := PackedVector2Array([Vector2(400.0, 200.0), Vector2(720.0, 200.0),
		Vector2(720.0, 440.0), Vector2(80.0, 440.0), Vector2(80.0, 200.0)])
	if Contour.area(round) > 0.0:
		round.reverse()  # (air is on the left of the way an outline runs)
	var begins := round.find(Vector2(400.0, 200.0))
	var boxes: Array[Rect2] = []
	for start: int in [begins, (begins + 2) % round.size()]:
		var rock := RockWorld.new()
		add_child_autofree(rock)
		rock.setup([round.slice(start) + round.slice(0, start)])
		boxes.append(rock.dig(Vector2(400.0, 200.0), 80.0, 96.0))
	assert_true(boxes[0].has_area(), "it opens")
	assert_almost_eq(boxes[0].position.x, boxes[1].position.x, 8.0, "from the same left side")
	assert_almost_eq(boxes[0].size.x, boxes[1].size.x, 8.0, "and as wide")


## Counts the pieces of open cave that would be painted.
class PaintedAir extends RockWorld:
	var painted := 0

	func _paint_air(_canvas: CanvasItem, _piece: PackedVector2Array, _rect: Rect2) -> void:
		painted += 1


## A spell set down again where it already lies stays there, on a wall as on the ground.
func test_what_lies_on_a_stone_wall_is_not_put_under_it() -> void:
	var world := await _first_world()
	var space := world.get_world_2d()
	var at := world.floor_under(world.player.global_position + Vector2(300.0, -200.0))
	var wall := StaticBody2D.new()
	var shape := CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = Vector2(200.0, 100.0)
	wall.add_child(shape)
	wall.position = at
	world.add_child(wall)
	await wait_physics_frames(2)
	for off: float in [-20.0, -1.0, 0.0, 1.0, 20.0]:
		assert_almost_eq(SpellTargets.surface_over(space, at + Vector2(0.0, off - 50.0)).y,
			at.y - 50.0, 1.0, "asked %d from its top" % off)


## In the jungle a spell from the treetops comes down on the ground, or on a bough if it looks for
## boughs, and never in the sky.
func test_a_spell_from_the_top_of_a_tree_comes_down_in_this_world() -> void:
	var world := await _first_world("jungle")
	var space := world.get_world_2d()
	var floors: PackedInt32Array = world.graph.surface["floor"]
	for tree: Dictionary in world.graph.surface["trees"]:
		var column: int = tree["column"]
		var ground := floors[column] * float(World.TILE)
		var high := Vector2((column + 0.5) * World.TILE, ground - 3000.0)
		assert_almost_eq(SpellTargets.surface_over(space, high).y, ground, 40.0)
		assert_almost_eq(world.landing(high).y, ground, 40.0)
		assert_between(world.ground_below(high).y, ground - 2600.0, ground - 1000.0, "its crown")


## A stalactite falls the whole way from the roof to the floor.
func test_a_rock_that_breaks_loose_falls_to_the_floor() -> void:
	var world := await _first_world("underground")
	var cave: CaveLife = world.scenery.timed.filter(
		func(node: Node) -> bool: return node is CaveLife)[0]
	var rocks: Array[FallingRock] = []
	for hanger: Dictionary in cave.get("_hangers"):
		var rock := FallingRock.new()
		rock.position = hanger["home"] + Vector2(0.0, 20.0)
		world.add_child(rock)
		rocks.append(rock)
	await wait_physics_frames(3)
	var gone := rocks.filter(func(rock: Variant) -> bool: return not is_instance_valid(rock))
	assert_gt(rocks.size(), 8)
	assert_eq(gone.size(), 0, "rocks of %d gone under the roof" % rocks.size())


## The first world of a match, once it stands.
func _first_world(biome := "graveyard") -> World:
	_host.state.first_biome = biome
	_host.go(TestWorlds.WORLD_SCENE)
	return await TestWorlds.built(_host)


## Takes the world down, so that another can be the first.
func _leave(world: World) -> void:
	remove_child(_host)
	_host.free()
	assert_false(is_instance_valid(world))
	_host = TestWorlds.host(self)
