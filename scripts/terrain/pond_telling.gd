class_name PondTelling
extends RefCounted

## The water spells have moved about, for a machine that comes into the scene after they did (#419).
## A pool nobody has drawn from or poured into lies as the world was built, and the newcomer has it
## already; the sea never flows. Of the others each tells where it began, the box round its liquid
## and what the cells there hold, a byte a cell, packed: a few hundred bytes a pool.

const STEPS := 200.0  # byte steps to a full cell (a cell under a deep column holds a little over 1)
const SQUEEZE := FileAccess.COMPRESSION_DEFLATE


## What is told of the water there is now: [its pool's place, a puddle or not, the box, the cells]
## for each.
static func told(tree: SceneTree) -> Array:
	var said: Array = []
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		if pond.lava or pond.deep or not pond.stirred or pond.grid == null:
			continue
		var grid := pond.grid
		grid.settle()
		var wet := PondQueries.wet_box(pond)
		var first := Vector2i(((wet.position - grid.origin) / LiquidGrid.CELL).floor())
		var size := Vector2i((wet.size / LiquidGrid.CELL).ceil())
		# (a run of liquid begins and ends inside its cells: take the whole of them)
		first = Vector2i(clampi(first.x, 0, grid.cols), clampi(first.y, 0, grid.rows))
		size = Vector2i(clampi(size.x + 1, 0, grid.cols - first.x),
			clampi(size.y + 1, 0, grid.rows - first.y))
		var cells := PackedByteArray()
		cells.resize(size.x * size.y)
		for r in size.y:
			for c in size.x:
				var held := grid.mass[(first.y + r) * grid.cols + first.x + c]
				if held > 0.0:
					cells[r * size.x + c] = clampi(ceili(held * STEPS), 1, 255)
		var box := Rect2(grid.origin + Vector2(first) * LiquidGrid.CELL,
			Vector2(size) * LiquidGrid.CELL)
		said.append([pond.global_position, pond.loose, box,
			cells.compress(SQUEEZE) if not cells.is_empty() else cells])
	return said


## Makes this machine's water as another's was told: a puddle it has not got is made, and a pool is
## set as said. Only a machine whose water still lies as the world was built takes it: one that has
## moved water of its own has the water already (a newcomer tells those here too), and no two
## friends' water lies quite alike, so after the first teller's a second would double the puddles.
static func hear(arena: Arena, said: Array) -> void:
	for pond: Pond in arena.get_tree().get_nodes_in_group("ponds"):
		if pond.stirred and not pond.lava and not pond.deep:
			return
	for word: Array in said:
		var at: Vector2 = word[0]
		var loose: bool = word[1]
		var box: Rect2 = word[2]
		var packed: PackedByteArray = word[3]
		var pond := _pond_at(arena.get_tree(), at, loose)
		if pond == null and loose:
			pond = PondQueries.puddle(arena, arena.terrain(), at)
		if pond == null:
			continue
		var size := Vector2i((box.size / LiquidGrid.CELL).round())
		var cells := PackedByteArray()
		if size.x * size.y > 0 and size.x <= Pond.MOST_COLS and size.y <= Pond.MOST_ROWS:
			cells = packed.decompress(size.x * size.y, SQUEEZE)
		var held := PackedFloat32Array()
		held.resize(cells.size())
		for i in cells.size():
			held[i] = cells[i] / STEPS
		pond.hold_as(box, held)


static func _pond_at(tree: SceneTree, at: Vector2, loose: bool) -> Pond:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		if pond.loose == loose and not pond.lava and pond.global_position.distance_to(at) < 1.0:
			return pond
	return null
