extends "res://tests/support/brain_test.gd"

## Which portal an AI wizard takes for the nearest.


## A portal it knows of, standing on the floor of this column.
func _portal_at(col: int) -> void:
	var portal := FieldPortal.new()
	portal.position = TestStage.floor_spot(_lab, col) + Vector2(0.0, -Portal.RY)
	_lab.add_child(portal)
	autofree(portal)
	var id := portal.get_instance_id()
	_brain.notice._portals[id] = {"id": id, "at": portal.global_position, "lift": 0.0}


## It has looked over the whole room.
func _sees_all() -> Vector2i:
	_lab.map_room(_brain.tile_of(_me.global_position))
	_me.nav = _lab.nav
	for x in range(-40, 41):
		for y in range(-20, 21):
			_brain.explore.seen[_brain.explore.square_of(_me.global_position) + Vector2i(x, y)] = true
	return _me.nav.nearest(_brain.tile_of(_me.global_position))


## A way that stops where the ground it knows does is no nearer than the portal itself.
func test_a_way_cut_short_is_not_counted_as_nearer_than_the_portal() -> void:
	var path: Array[Vector2i] = [Vector2i(0, 0), Vector2i(3, 0)]
	assert_eq(BrainExplore.tiles_to(path, Vector2i(3, 0)), 3.0, "a way that gets there")
	assert_eq(BrainExplore.tiles_to(path, Vector2i(20, 0)), 20.0, "one that stops short")


## Looking only for ways that could still win gives what searching every way gives.
func test_the_nearest_is_the_one_every_way_searched_would_give() -> void:
	var start := _sees_all()
	for col in [12, -4, 6, -14, 3]:
		_portal_at(col)
	var best := {}
	var tiles := INF
	for portal: Dictionary in _brain.notice.portals():
		var to: Vector2i = _brain.explore._portal_tile(portal)
		var path: Array[Vector2i] = _brain.travel.find_path(start, to)
		if not path.is_empty() and BrainExplore.tiles_to(path, to) < tiles:
			best = portal
			tiles = BrainExplore.tiles_to(path, to)
	var found: Dictionary = _brain.explore.nearest_portal(start)
	assert_false(best.is_empty(), "there is a way to one")
	assert_eq(found["portal"]["id"], best["id"])
	assert_eq(found["tiles"], tiles)


## Of two as near, the first it knew of is taken, whichever way they lie.
func test_of_two_as_near_the_first_is_taken() -> void:
	var start := _sees_all()
	var here := start.x * WizardRoute.TILE
	for sides: Array in [[1, -1], [-1, 1]]:
		_brain.notice._portals.clear()
		var first := 0
		var lines: Array[float] = []
		for side: int in sides:
			var portal := FieldPortal.new()
			var tile := start + Vector2i(3 * side, 0)
			portal.position = Vector2(here + 3 * side * WizardRoute.TILE + WizardRoute.TILE * 0.5,
				tile.y * WizardRoute.TILE - Portal.RY)
			_lab.add_child(portal)
			autofree(portal)
			var id := portal.get_instance_id()
			first = first if first != 0 else id
			_brain.notice._portals[id] = {"id": id, "at": portal.global_position, "lift": 0.0}
		for portal: Dictionary in _brain.notice.portals():
			var to: Vector2i = _brain.explore._portal_tile(portal)
			lines.append(BrainExplore.tiles_to(_brain.travel.find_path(start, to), to))
		assert_eq(lines[0], lines[1], "as near as each other")
		assert_eq(_brain.explore.nearest_portal(start)["portal"]["id"], first)
