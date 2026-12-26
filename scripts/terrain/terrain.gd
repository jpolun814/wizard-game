class_name Terrain
extends Node2D

## The arena's ground and rock, drawn and made solid. The ground is one smooth surface of the
## biome's earth with a grass lip; stone is drawn as blocks of stone (see `_draw_stone_cell`).
## The art is pixel art at the same size as the characters.
## Collision is built from long strips, one per run of solid cells in a row, so characters slide
## along the ground
## without catching on the seams between tiles. Platforms are one-way: you jump up through them and
## land on top, and
## S drops you back through. They are drawn as wooden walkways so they never look like solid ground.
##
## It is not a TileMapLayer on purpose: a TileMapLayer makes one collision box per tile, and a
## character walking across the seams between them catches on
## them, which the long strips avoid; and a pit that is dug (see `dig`) cuts the ground in shapes
## that are not whole tiles.

## The ground is about to change in a rectangle (a pit is being dug), and then has changed. Pools
## listen, so they can flow into the new hollow.
signal about_to_change(area: Rect2)
signal changed(area: Rect2)

# how far round a pit the ground may differ from before (the outline is smoothed again)
const DUG_MARGIN := 16.0
const GRASS_BAND := 24.0  # how deep the grass along the top of the ground is, in world pixels
# pixels between two of the waiting room's ground heights: fine enough for a pit to keep the shape
# that was drawn
const EDGE_STEP := 8.0
const HALL_CHUNK := 40  # columns of a castle's inside painted as one piece

## True for a generated world. Its rock is drawn and made solid by following the edges of the tiles
## smoothly (see
## _build_contour), so a staircase of tiles is a slope, rather than the arena's one smooth surface
## over a row of heights.
# the shape of the world it is the ground of (the scene's own: handed over before `build`)
var gen: ArenaGen
var tiled := false
# the traced outlines of the open air, in world pixels; pools are drawn only inside them
var air_loops: Array = []
var outlines := {}  # the outlines of rock and stone, where they were traced ahead (see WorldGen)
var cells: Variant = {}  # a Dictionary of cells (the waiting room) or a TileGrid (a world)
var biome := "cemetery"
# the tile set of the world's first biome, which names its earth and its grassy lip
var earth_tiles := "cemetery"
var snow_lip: Texture2D   # the snow along the ridges of the high ground
var snow_pack: Texture2D  # and the snow over its rock
# the rock of the waiting room's slabs and walls, made like the ground's; kept here because a
# texture loaded in _draw is freed before it is drawn
var stone_earth: Texture2D
# the grassy lip along every surface, kept here because a texture loaded in _draw is freed before it
# is drawn
var lip: Texture2D
var earth_texture: Texture2D  # the biome's plain earth, which repeats under the surface
# the ground's top edge height every EDGE_STEP pixels, left to right
var _edges := PackedFloat32Array()
var _rock_world: RockWorld
# tile -> 1 if it and all its neighbors are rock, 0 if all are air, 2 if an outline runs near it
# (see solid_at)
var _tile_state := {}
# where pits have been dug, so the tiles no longer tell what is ground there
var _changed: Array[Rect2] = []
# every pit dug in this ground, in the order dug, each as `dug` takes it: a machine that comes in
# later is told them (see tell_digs)
var _digs: Array = []
var _solid: StaticBody2D  # the waiting room's solid ground, made again when a pit is dug


## Builds everything from the generated cells. Call once, after adding the terrain to the tree.
func build(map_cells: Variant, biome_name: String) -> void:
	add_to_group(&"terrain")
	cells = map_cells
	biome = biome_name
	var tiles: String = ArenaGen.BIOMES[biome]["tiles"]
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	earth_tiles = gen.biome_spans[0]["tiles"] if tiled and not gen.biome_spans.is_empty() else tiles
	lip = load("res://art/tiles/lip_%s.png" % earth_tiles)
	# stones with dark seams, made for every biome by tools/prepare_earth.py
	earth_texture = load("res://art/tiles/earth_%s.png" % earth_tiles)
	stone_earth = earth_texture  # the waiting room's slabs are the same rock as its ground
	if tiled:
		_build_contour()
	else:
		_build_edges()
	_build_collision()
	queue_redraw()


## The ground's top edge: one height at each column boundary, the average of the columns either
## side. Drawing and
## collision both follow these edges, so a slope between two columns is a straight, smooth ramp.
func _build_edges() -> void:
	var heights := PackedFloat32Array()
	for h in gen.column_heights:
		# the smooth heights, not the rounded ones
		heights.append((ArenaGen.GROUND_ROW + h) * float(ArenaGen.TILE))
	var corners := PackedFloat32Array()  # one height at each column boundary
	corners.append(heights[0])
	for k in range(1, heights.size()):
		corners.append((heights[k - 1] + heights[k]) * 0.5)
	corners.append(heights[heights.size() - 1])
	var per_tile := roundi(ArenaGen.TILE / EDGE_STEP)
	_edges.clear()
	for k in range(corners.size() - 1):
		for s in per_tile:
			_edges.append(lerpf(corners[k], corners[k + 1], float(s) / per_tile))
	_edges.append(corners[corners.size() - 1])


func _draw() -> void:
	if not tiled:
		_draw_ground()
	if tiled:
		return  # a world's rock is drawn along its outlines, see _build_contour
	for cell in cells:
		var material: int = cells[cell]
		if material == ArenaGen.GROUND:
			continue  # the ground is drawn as one smooth surface, see _draw_ground
		if material == ArenaGen.STONE:
			_draw_stone_cell(cell)


## A cell of the waiting room's rock (a slab overhead, the walls): the same stones as the ground,
## with a dark rim on every side that faces the open and a lit
## edge on top, so it reads as rock and not as a floating tile.
func _draw_stone_cell(cell: Vector2i) -> void:
	var t := float(ArenaGen.TILE)
	var at := Vector2(cell) * t
	var uvs := PackedVector2Array()
	var quad := PackedVector2Array([at, at + Vector2(t, 0.0), at + Vector2(t, t),
		at + Vector2(0.0, t)])
	for p in quad:
		uvs.append(p / stone_earth.get_size())
	draw_polygon(quad, PackedColorArray([Color.WHITE]), uvs, stone_earth)
	var rim := Color("#0d0916")
	if not _same(cell + Vector2i.UP, ArenaGen.STONE):
		draw_rect(Rect2(at, Vector2(t, 3.0)), Color("#6a5f8c"))  # lit top
		draw_rect(Rect2(at + Vector2(0.0, 3.0), Vector2(t, 3.0)), rim)
	if not _same(cell + Vector2i.DOWN, ArenaGen.STONE):
		draw_rect(Rect2(at + Vector2(0.0, t - 4.0), Vector2(t, 4.0)), rim)
	if not _same(cell + Vector2i.LEFT, ArenaGen.STONE):
		draw_rect(Rect2(at, Vector2(4.0, t)), rim)
	if not _same(cell + Vector2i.RIGHT, ArenaGen.STONE):
		draw_rect(Rect2(at + Vector2(t - 4.0, 0.0), Vector2(4.0, t)), rim)


func _same(cell: Vector2i, material: int) -> bool:
	return cells.get(cell, -1) == material


## The ground: earth filling everything under the surface, with a band of grass along the top, both
## following the edges.
func _draw_ground() -> void:
	var top := PackedVector2Array()
	for k in _edges.size():
		top.append(Vector2(ArenaGen.FIRST_COL * ArenaGen.TILE + k * EDGE_STEP, _edges[k]))
	var bottom := (ArenaGen.GROUND_ROW + ArenaGen.DEPTH + 1) * float(ArenaGen.TILE)
	var fill := PackedVector2Array(top)
	fill.append(Vector2(top[top.size() - 1].x, bottom))
	fill.append(Vector2(top[0].x, bottom))
	var fill_uvs := PackedVector2Array()
	for p in fill:
		fill_uvs.append(p / earth_texture.get_size())
	# an opaque base, so the earth is never see-through
	draw_polygon(fill, PackedColorArray([Color("#2a1f1a")]))
	draw_polygon(fill, PackedColorArray([Color.WHITE]), fill_uvs, earth_texture)
	var band := PackedVector2Array(top)
	var uvs := PackedVector2Array()
	for p in top:
		uvs.append(Vector2(p.x / lip.get_width(), 0.0))
	for i in range(top.size() - 1, -1, -1):
		band.append(top[i] + Vector2(0, GRASS_BAND))
		uvs.append(Vector2(top[i].x / lip.get_width(), GRASS_BAND / lip.get_height()))
	draw_polygon(band, PackedColorArray([Color.WHITE]), uvs, lip)


## One static body for solid stone. Stone's runs of cells become single strips. The ground is a row
## of sloped blocks under
## its smooth top, one per column, so walking up a slope never catches on a step.
func _build_collision() -> void:
	if tiled:
		return  # a world's rock is solid along its outlines, see _build_contour
	var solid := StaticBody2D.new()
	solid.collision_layer = 1
	add_child(solid)
	_solid = solid
	# the ground itself: whoever has its tiles already need not look for it
	solid.add_to_group(&"ground_bodies")
	var bottom := (ArenaGen.GROUND_ROW + ArenaGen.DEPTH + 1) * float(ArenaGen.TILE)
	for k in range(_edges.size() - 1):
		var x0 := ArenaGen.FIRST_COL * float(ArenaGen.TILE) + k * EDGE_STEP
		var x1 := x0 + EDGE_STEP
		var block := ConvexPolygonShape2D.new()
		block.points = PackedVector2Array([Vector2(x0, _edges[k]), Vector2(x1, _edges[k + 1]),
			Vector2(x1, bottom), Vector2(x0, bottom)])
		var shape := CollisionShape2D.new()
		shape.shape = block
		solid.add_child(shape)
	var rows := {}
	for cell in cells:
		if cells[cell] == ArenaGen.GROUND:
			continue  # the ground's blocks are above
		if not rows.has(cell.y):
			rows[cell.y] = []
		rows[cell.y].append(cell.x)
	for row in rows:
		var cols: Array = rows[row]
		cols.sort()
		var start: int = cols[0]
		for i in range(1, cols.size() + 1):
			# a strip ends at a gap or at the end of the row
			if i == cols.size() or cols[i] != cols[i - 1] + 1:
				_add_strip(solid, start, cols[i - 1], row)
				if i < cols.size():
					start = cols[i]


func _add_strip(body: StaticBody2D, c0: int, c1: int, row: int) -> void:
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	var t := float(ArenaGen.TILE)
	rect.size = Vector2((c1 - c0 + 1) * t, t)
	shape.position = Vector2((c0 + c1 + 1) * t * 0.5, (row + 0.5) * t)
	shape.shape = rect
	body.add_child(shape)


## The height of the smooth ground at an x position, as the terrain draws it.
func _ground_y(x: float) -> float:
	var k := (x - ArenaGen.FIRST_COL * float(ArenaGen.TILE)) / EDGE_STEP
	var i := clampi(int(floor(k)), 0, _edges.size() - 2)
	return lerpf(_edges[i], _edges[i + 1], clampf(k - i, 0.0, 1.0))


## The height of the drawn ground at an x, near a row's height: the outline is rounded off, so it is
## not the same as the row's own top. The
## height given back is the one of the outline's own that lies closest to y (within a couple of
## tiles), or y itself where there is none.
func surface_near(x: float, y: float) -> float:
	var best := y
	var gap := float(ArenaGen.TILE) * 2.0
	for loop: PackedVector2Array in air_loops:
		for k in loop.size():
			var a := loop[k]
			var b := loop[(k + 1) % loop.size()]
			if (a.x <= x) == (b.x <= x) or a.x == b.x:
				continue
			var at := a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)
			if absf(at - y) < gap:
				gap = absf(at - y)
				best = at
	return best


## Turns the world's solid tiles into rock with smooth edges, the way the waiting room ground is one
## smooth line: the
## outlines of the caves are traced and rounded off, then drawn (with a grass band along every
## surface facing up) and made
## solid a chunk at a time, see RockWorld. The castle is stone on top of that, drawn in brick.
func _build_contour() -> void:
	var size := gen.world_size
	var t := float(ArenaGen.TILE)
	var loops: Array = outlines["rock"] if outlines.has("rock") else Contour.trace(cells, false)
	var rock := CaveDraw.new()
	rock.kind = "rock"
	rock.z_index = -11
	rock.earth = earth_texture
	rock.world = Vector2(size) * t
	rock.sky = _sky_polygon()
	add_child(rock)
	air_loops = loops.filter(func(points: PackedVector2Array) -> bool:
		return Contour.area(points) < 0.0)
	_rock_world = RockWorld.new()
	_rock_world.earth = earth_texture
	_rock_world.grass_texture = lip
	var snow_spans := []
	for span: Dictionary in gen.biome_spans:  # each biome's grass is cut from its own tiles
		var entry := {"a": span["a"] * t, "b": (span["b"] + 1) * t,
			"texture": load("res://art/tiles/lip_%s.png" % span["tiles"])}
		if span.has("snow"):  # the high ground of a biome is snowy
			# drifts along the ridges, and a pack of snow over the high rock (see tools/prepare_earth.py)
			snow_lip = load("res://art/tiles/lip_snow.png")
			snow_pack = load("res://art/tiles/earth_snow.png")
			entry["high"] = snow_lip
			entry["line"] = float(WorldGraph.SURFACE_ROW - span["snow"]) * t
			snow_spans.append({"a": entry["a"], "b": entry["b"], "line": entry["line"],
				"texture": snow_pack})
		_rock_world.grass_spans.append(entry)
	rock.snow = snow_spans
	_rock_world.sky = _sky_polygon()
	add_child(_rock_world)
	_rock_world.setup(loops)
	if not gen.castle_hall.is_empty():
		var last_chunk := 0
		for tiles: Rect2i in gen.castle_hall:
			last_chunk = maxi(last_chunk, tiles.position.x / HALL_CHUNK)
		# the dark inside of the castle, over the sky and under the brick: a piece at a time, so the
		# pieces off screen are not drawn
		for chunk in last_chunk + 1:
			var inside := CaveDraw.new()
			inside.z_index = -10
			inside.kind = "hall"
			inside.chunk = chunk
			inside.earth = earth_texture
			add_child(inside)
	var stone_loops: Array = outlines["stone"] if outlines.has("stone") else Contour.trace(cells, true)
	if not stone_loops.is_empty():
		var bricks := CaveDraw.new()  # the castle: the rough stone of the ground, with dark windows
		bricks.z_index = 0  # over the rock's own front, which is drawn over the earth under it
		bricks.kind = "solid"
		bricks.earth = earth_texture
		bricks.loops = stone_loops
		add_child(bricks)
		_rock_world.dug.connect(bricks.cut)  # a pit dug in the castle takes the brick away with the stone


## Digs a pit into the open ground at a point (see RockWorld.dig). False when this ground cannot be
## dug.
## How deep a pit is at a place across it, as a share of its depth: `u` is 0 at its left side and 1
## at its right. A pit with no profile has steep
## walls and a flat floor; one with a profile (see Sinkhole.profile_of) is the shape of what was
## drawn.
static func pit_share(u: float, profile: PackedFloat32Array) -> float:
	if profile.is_empty():
		return clampf(minf(u, 1.0 - u) * 5.0, 0.0, 1.0)
	var at := clampf(u, 0.0, 1.0) * (profile.size() - 1)
	var i := mini(int(at), profile.size() - 2)
	return lerpf(profile[i], profile[i + 1], at - i)


## `heard` is who was told of the cast that digs it: between friends each of them digs for itself,
## and the host tells the pit to whoever has come in since.
func dig(at: Vector2, half_width: float, depth: float, profile := PackedFloat32Array(),
	heard: Array[int] = []) -> bool:
	if not SpellTargets.decides():
		return false  # (a puppet's spell: the server digs, and tells this machine what it dug)
	PerfTimer.begin(&"terrain")
	var dug := _dig(at, half_width, depth, profile)
	PerfTimer.end(&"terrain")
	# (between friends each tells those who were not there for the cast: they have nothing to dig by)
	if dug and Net.online() and (Net.is_host() or not Net.server_drives):
		for peer in Net.peers_here():
			if Net.server_drives or peer not in heard:
				self.dug.rpc_id(peer, at, half_width, depth, profile)
	return dug


## A machine that has come into this scene is told the pits dug before it came: by the host, and
## between friends by each of them, as a pit dug while the host was away is not the host's to tell.
func tell_digs(peer: int) -> void:
	if not _digs.is_empty() and (Net.is_host() or not Net.server_drives):
		_dug_before.rpc_id(peer, _digs)


## On a machine that came in late: the pits it has not dug, in the order they were dug (a pit cuts
## into what the ones before it left).
@rpc("any_peer", "call_remote", "reliable")
func _dug_before(digs: Array) -> void:
	# (under the dedicated server only the server's word digs)
	if Net.server_drives and multiplayer.get_remote_sender_id() > 1:
		return
	for pit: Array in digs:
		if not _digs.has(pit):
			_dig(pit[0], pit[1], pit[2], pit[3])


## A machine is told that a pit was dug here (see `dig`).
@rpc("any_peer", "call_remote", "reliable")
func dug(at: Vector2, half_width: float, depth: float, profile: PackedFloat32Array) -> void:
	# (under the dedicated server only the server's word digs)
	if Net.server_drives and multiplayer.get_remote_sender_id() > 1:
		return
	if not _digs.has([at, half_width, depth, profile]):  # (told twice, dug once)
		_dig(at, half_width, depth, profile)


## The digging itself (`dig` times it).
func _dig(at: Vector2, half_width: float, depth: float, profile: PackedFloat32Array) -> bool:
	MatchRecorder.event(self, "dig",
		{"x": int(at.x), "y": int(at.y), "half_width": int(half_width), "depth": int(depth)})
	if tiled:
		if _rock_world == null:
			return false
		# (before the cut is known: up into a roof or down, and widened to take a thin wall beside it)
		var side := half_width + RockWorld.THIN_WALL + DUG_MARGIN * 2.0
		about_to_change.emit(Rect2(at - Vector2(side, depth + 112.0),
			Vector2(side * 2.0, depth * 2.0 + 224.0)))
		var pit := _rock_world.dig(at, half_width, depth, profile)
		if not pit.has_area():
			return false
		var cut := pit.grow(DUG_MARGIN)
		_changed.append(cut)
		changed.emit(cut)
		_digs.append([at, half_width, depth, profile])
		return true
	if _edges.is_empty() or absf(at.y - _ground_y(at.x)) > 48.0:
		return false
	var area := Rect2(at - Vector2(half_width + DUG_MARGIN, 48.0),
		Vector2(half_width * 2.0 + DUG_MARGIN * 2.0, depth + 112.0))
	about_to_change.emit(area)
	# The waiting room's ground is one line of heights: sink the columns under the pit, steep at the
	# sides and flat at the bottom.
	var bottom := (ArenaGen.GROUND_ROW + ArenaGen.DEPTH) * float(ArenaGen.TILE) - 64.0
	for k in _edges.size():
		var u := ((ArenaGen.FIRST_COL * float(ArenaGen.TILE) + k * EDGE_STEP - (at.x - half_width))
				/ (half_width * 2.0))
		if u < 0.0 or u > 1.0:
			continue
		_edges[k] = minf(_edges[k] + depth * pit_share(u, profile), bottom)
	_solid.queue_free()
	_build_collision()
	queue_redraw()
	changed.emit(area)
	_digs.append([at, half_width, depth, profile])
	return true


## The outlines of open air that come near a rectangle of the world, or none where the ground has no
## outlines of its own (the waiting room).
func air_in(area: Rect2) -> Array:
	return _rock_world.air_in(area) if tiled and _rock_world != null else []


## True where a point is inside the ground (or stone), whatever the ground is made of. Liquid asks
## this to know where it can flow.
## True where a pit has been dug (its box, not only its hole): there the tiles no longer say what is
## ground, and `solid_at` must be asked.
func is_dug(point: Vector2) -> bool:
	for area: Rect2 in _changed:
		if area.has_point(point):
			return true
	return false


## Whether a point is solid when the ground is made of tiles (the tiled look). Far from any outline
## the tiles say it at once; only a point beside an edge needs the smoothed outlines.
func _tiled_solid_at(point: Vector2) -> bool:
	if _rock_world == null:
		return false
	var grid: TileGrid = cells
	var tile := Vector2i(floori(point.x / ArenaGen.TILE), floori(point.y / ArenaGen.TILE))
	if not grid.inside(tile - Vector2i.ONE) or not grid.inside(tile + Vector2i.ONE):
		return _rock_world.solid_at(point)
	for area: Rect2 in _changed:
		if area.has_point(point):
			return _rock_world.solid_at(point)
	var state: int = _tile_state.get(tile, -1)
	if state < 0:
		var solid_tiles := 0
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if grid.has(tile + Vector2i(dx, dy)):
					solid_tiles += 1
		state = 1 if solid_tiles == 9 else (0 if solid_tiles == 0 else 2)
		_tile_state[tile] = state
	if state == 2:
		return _rock_world.solid_at(point)
	return state == 1


func solid_at(point: Vector2) -> bool:
	if tiled:
		return _tiled_solid_at(point)
	if not _edges.is_empty() and point.y > _ground_y(point.x):
		return true
	return cells.get(Vector2i(floori(point.x / ArenaGen.TILE), floori(point.y / ArenaGen.TILE)),
		-1) == ArenaGen.STONE


## Draws the rock round these world positions, and frees what is far from all of them. at_once makes
## it all now.
func watch(positions: Array[Vector2], at_once := false) -> void:
	if _rock_world != null:
		_rock_world.watch(positions, at_once)


## The sky: everything above the surface's ground, from the top of the world, a little under the
## ground line so it never
## leaves a gap along it.
func _sky_polygon() -> PackedVector2Array:
	var polygon := PackedVector2Array()
	if gen.sky_floor.is_empty():
		return polygon
	var t := float(ArenaGen.TILE)
	var count := gen.sky_floor.size()
	polygon.append(Vector2(gen.sky_xl * t, 0.0))
	polygon.append(Vector2((gen.sky_xl + count) * t, 0.0))
	for i in range(count - 1, -1, -1):
		polygon.append(Vector2((gen.sky_xl + i + 0.5) * t, gen.sky_floor[i] * t + 8.0))
	return polygon
