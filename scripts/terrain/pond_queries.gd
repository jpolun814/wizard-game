class_name PondQueries
extends RefCounted

## The questions the world asks of ponds: which pool is at a point, the surface below a height,
## the liquid in a column, and a spill that joins a pool or makes a puddle. They read a pond's
## public state and the "ponds" group, so they live here and not in Pond, which keeps what a
## pool does to itself (pouring, freezing, its peril).

## The pool whose liquid has room at a point of the world, or null if there is none.
static func water_near(tree: SceneTree, point: Vector2) -> Pond:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		if not pond.lava and pond.region().has_point(point):
			return pond
	return null

## The surface of water at this x that lies at the height `y` or below it, no further below than
## `reach` (INF when there is none): what a thing drawn over
## a pool settles on. Water above `y` does not count, so nothing floats on a pool that lies over its
## head.
static func surface_below(tree: SceneTree, x: float, y: float, reach: float) -> float:
	var best := INF
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		var level := pond.level_at(x)
		if level < INF and level >= y - 6.0 and level - y <= reach and level < best:
			best = level
	return best


## The height of the water's surface at an x, when there is water within `reach` of a height `near`
## (a pad drawn there floats on it); INF if not.
static func surface_near(tree: SceneTree, x: float, near: float, reach: float) -> float:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		var level := pond.level_at(x)
		if level < INF and absf(level - near) <= reach:
			return level
	return INF

## Water (or lava) spilt at a point: it joins the pool there, or, where there is none, makes a
## puddle of its own that runs over the ground.
static func spill(parent: Node, ground: Terrain, point: Vector2, amount: float,
	molten := false) -> Pond:
	var pond := (_lava_near(parent.get_tree(), point) if molten
		else water_near(parent.get_tree(), point))
	if pond == null:
		pond = Pond.new()
		pond.lava = molten
		pond.loose = true
		pond.width = 32.0
		pond.depth = 64.0
		pond.ground = ground
		pond.position = point - Vector2(16.0, 0.0)
		parent.add_child(pond)
	pond.pour(point, amount)
	return pond

## The puddle of lava that has room at a point of the world, or null if there is none. A pool the
## world was dug with is not one
## to join: lava poured beside it makes a puddle of its own, which flows into the pool if the ground
## slopes that way.
static func _lava_near(tree: SceneTree, point: Vector2) -> Pond:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		if pond.lava and pond.loose and pond.region().has_point(point):
			return pond
	return null

## The stretch of liquid in the column at this x, as the heights of its top and bottom (the tallest,
## if there are several); (0, 0) when it is dry.
## Before the liquid flows it is the pool as it was dug.
static func wet_span(pond: Pond, x: float) -> Vector2:
	if pond.grid == null:
		return (
			Vector2(pond.global_position.y, pond.global_position.y + pond.depth)
			if x >= pond.global_position.x and x <= pond.global_position.x + pond.width
			else Vector2.ZERO
		)
	var c := floori((x - pond.grid.origin.x) / LiquidGrid.CELL)
	if c < 0 or c >= pond.grid.cols:
		return Vector2.ZERO
	var best := Vector2.ZERO
	for run: Array in pond.grid.runs_in(c):
		if run[1] - run[0] > best.y - best.x:
			best = Vector2(run[0], run[1])
	return best

## Takes liquid out from the surface down within a rectangle of the world, up to an amount. Returns
## how much came out.
static func draw_off(pond: Pond, area: Rect2, amount: float) -> float:
	if pond.grid == null:
		return 0.0
	return pond.grid.take(area, amount)
