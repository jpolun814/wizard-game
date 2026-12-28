class_name PondQueries
extends RefCounted

## The questions the world asks of ponds: which pool is at a point, the surface below a height,
## the liquid in a column, and a spill that joins a pool or makes a puddle. They read a pond's
## public state and the "ponds" group, so they live here and not in Pond, which keeps what a
## pool does to itself (pouring, freezing, its peril).

const LEAST_ICE := 12.0  # the narrowest slab of ice worth making
const WASH := 8.0  # how finely a flame is asked against the water (see `washes`)

## Whether a pool's liquid, as it lies, touches a hitbox.
static func touches(pond: Pond, hitbox: Touching) -> bool:
	for run in _lying_in(pond, hitbox.bounds):
		if hitbox.meets_box(run):
			return true
	return false


## Whether a wizard standing where the AI asks of `point` would be touched by a pool's liquid.
static func would_touch(pond: Pond, point: Vector2) -> bool:
	var round_point := SupposedWizard.asked_box(Rect2(point, Vector2.ZERO))
	# (the same box the other way about: what lies here can reach a body asked of the point)
	var near := Rect2(point * 2.0 - round_point.end, round_point.size)
	for run in _lying_in(pond, near):
		if SupposedWizard.would_touch_box(run, point):
			return true
	return false


## The liquid near a box, as boxes: each unbroken run of each column that the box lies over, and
## the whole pool before its liquid has begun to flow.
static func _lying_in(pond: Pond, near: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if pond.grid == null:
		var pool := Rect2(pond.global_position, Vector2(pond.width, pond.depth))
		if pool.intersects(near, true):
			out.append(pool)
		return out
	if not pond.region().intersects(near, true):
		return out
	var grid := pond.grid
	var first := maxi(floori((near.position.x - grid.origin.x) / LiquidGrid.CELL), 0)
	var last := mini(floori((near.end.x - grid.origin.x) / LiquidGrid.CELL), grid.cols - 1)
	for c in range(first, last + 1):
		for run: Array in grid.runs_in(c):
			if run[0] <= near.end.y and run[1] >= near.position.y:
				out.append(Rect2(grid.origin.x + c * LiquidGrid.CELL, run[0], LiquidGrid.CELL,
					run[1] - run[0]))
	return out


## The pool whose liquid has room at a point of the world, or null if there is none.
static func water_near(tree: SceneTree, point: Vector2) -> Pond:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		if not pond.lava and pond.region().has_point(point):
			return pond
	return null

## Whether a pool holds a body that stands, or is thought to stand, with its feet and middle at
## these (not one in the air of a wreck under the sea).
static func holds_at(pond: Pond, feet: Vector2, middle: Vector2) -> bool:
	if pond.deep and AirPocket.holds(pond.get_tree(), middle):
		return false
	return pond.wet_at(feet + Vector2(0.0, -4.0)) or pond.wet_at(middle)

## Whether two bodies stand in the same water, wading or under it, so that what runs through it
## reaches both. Each is {"feet", "center"}: where it stands, or is thought to.
static func shared(tree: SceneTree, one: Dictionary, other: Dictionary) -> bool:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		if (not pond.lava and holds_at(pond, one["feet"], one["center"])
				and holds_at(pond, other["feet"], other["center"])):
			return true
	return false

## The surface of a pool's water at an x that lies over it, or INF: not lava, and nothing at an x
## the pool does not span. A flowing pool answers from its grid, the sea of the
## ocean (fixed water that never flows, so it has no grid) from the top of its box: a wave or a lily
## pad rides the one as it rides the other.
static func level_at(pond: Pond, x: float) -> float:
	if pond.lava:
		return INF
	if pond.grid != null:
		return pond.grid.surface_at(x)
	# nobody has seen it yet, so its liquid has not begun to flow: it lies as it was dug
	if x >= pond.global_position.x and x <= pond.global_position.x + pond.width:
		return pond.global_position.y
	return INF


## The surface of water at this x that lies at the height `y` or below it, no further below than
## `reach` (INF when there is none): what a thing drawn over
## a pool settles on. Water above `y` does not count, so nothing floats on a pool that lies over its
## head.
static func surface_below(tree: SceneTree, x: float, y: float, reach: float) -> float:
	var best := INF
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		var level := level_at(pond, x)
		if level < INF and level >= y - 6.0 and level - y <= reach and level < best:
			best = level
	return best


## The height of the water's surface at an x, when there is water within `reach` of a height `near`
## (a pad drawn there floats on it); INF if not.
static func surface_near(tree: SceneTree, x: float, near: float, reach: float) -> float:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		var level := level_at(pond, x)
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
		pond = puddle(parent, ground, point - Vector2(16.0, 0.0), molten)
	pond.pour(point, amount)
	return pond


## An empty puddle of its own, to begin at a point.
static func puddle(parent: Node, ground: Terrain, at: Vector2, molten := false) -> Pond:
	var pond := Pond.new()
	pond.lava = molten
	pond.loose = true
	pond.width = 32.0
	pond.depth = 64.0
	pond.ground = ground
	pond.position = at
	parent.add_child(pond)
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
	var took := pond.grid.take(area, amount)
	pond.stirred = pond.stirred or took > 0.0
	return took


## The stretch of surface that ice drawn between two x positions would cover, as
## {"left", "right", "level"}: as far as the pond reaches, or, where the liquid flows, as far as the
## surface stays level on from the water nearest the middle of the line. Empty where there is
## nothing to freeze (lava does not freeze).
static func ice_span(pond: Pond, x0: float, x1: float) -> Dictionary:
	if pond.lava:
		return {}
	if pond.grid == null:
		var from := maxf(x0, pond.global_position.x)
		var to := minf(x1, pond.global_position.x + pond.width)
		return ({} if to - from < LEAST_ICE
			else {"left": from, "right": to, "level": pond.global_position.y})
	# (the line's middle may be over the bank: the water is looked for outward from it)
	var middle := (x0 + x1) * 0.5
	var out := 0.0
	while out <= (x1 - x0) * 0.5:
		for x: float in [middle - out, middle + out]:
			var level := pond.grid.surface_at(x)
			if level == INF:
				continue
			var left := x
			var right := x
			while left - 8.0 >= x0 and absf(pond.grid.surface_at(left - 8.0) - level) <= LiquidGrid.CELL:
				left -= 8.0
			while right + 8.0 <= x1 and absf(pond.grid.surface_at(right + 8.0) - level) <= LiquidGrid.CELL:
				right += 8.0
			if right - left >= LEAST_ICE:
				return {"left": left, "right": right, "level": level}
		out += 8.0
	return {}


## The box round all of a flowing pool's liquid where it is now; empty once it has all gone.
static func wet_box(pond: Pond) -> Rect2:
	var box := Rect2()
	var wet := pond.grid.wet_columns()
	for c in range(wet.x, wet.y + 1):
		for run: Array in pond.grid.runs_in(c):
			var column := Rect2(pond.grid.origin.x + c * LiquidGrid.CELL, run[0], LiquidGrid.CELL,
				run[1] - run[0])
			box = column if not box.has_area() else box.merge(column)
	return box


## Whether a pool's water meets a flame (see Elements): asked in squares of `WASH` wherever the
## flame lies over the pool. What is under its ice is shut off: ice is solid, and the flame on it
## reaches no water.
static func washes(pond: Pond, flame: Touching) -> bool:
	var over := pond.region().intersection(flame.bounds)
	if pond.lava or not over.has_area():
		return false
	var y := floorf(over.position.y / WASH) * WASH
	while y < over.end.y:
		var x := floorf(over.position.x / WASH) * WASH
		while x < over.end.x:
			var square := Rect2(x, y, WASH, WASH)
			var level := level_at(pond, square.get_center().x)
			if level > square.position.y and level < square.end.y:  # (no water over its surface)
				square = Rect2(x, level, WASH, square.end.y - level)
			if (pond.wets(square.get_center()) and not _iced_over(pond, square.get_center().x)
					and flame.meets_box(square)):
				return true
			x += WASH
		y += WASH
	return false


static func _iced_over(pond: Pond, x: float) -> bool:
	var level := level_at(pond, x)
	return level < INF and pond.covers(Vector2(x, level))
