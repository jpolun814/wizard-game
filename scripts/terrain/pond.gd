class_name Pond
extends Area2D

## A pool sunk into the ground, of water or of lava. Its origin is the top-left corner of the surface.
## Walkers wade through water slowly. Lava burns whoever is in it, and sets plants alight. Frost Bridge freezes the
## water's surface into ice you can walk across; fire melts it again. A lily pad floats on water and burns on lava.
## Water puts out any fire shot that falls into it. The pool is drawn behind the ground, so only the hollow shows.
## Once someone comes near, the liquid is a LiquidGrid: it really flows, so a pit dug beside it fills and the pool's level drops.

const ICE_THICKNESS := 14.0
static var ICE_SECONDS := Motion.number("Frost Bridge", "floor", "for")
const EDGE := 28.0  # how far past its columns the fill reaches, to meet the smoothed edges of the hollow
const TICK := 0.5
const LAVA_DAMAGE := 8
const ICE_TEXTURE := preload("res://art/props/ice_fill.png")
const SIDE := 160.0       # how far to either side of the pool the liquid can spread, if the ground there is dug away
const HEADROOM := 32.0    # room above the surface, for liquid pushed up
const LOOSE_HEADROOM := 96.0  # and above a puddle, which has no pool under it: the water poured in lands high in the grid
const BELOW := 160.0      # and below the bed
const RIM_OVERLAP := 12.0 # how far liquid runs under the ground beside it, to hide the gap between a square cell and the smooth edge of the ground
const WATER_TOP := Color(0.15, 0.34, 0.5)     # the colors of water: lighter at the surface, darker below, with a bright edge
const WATER_BOTTOM := Color(0.05, 0.1, 0.24)
const WATER_RIM := Color(0.6, 0.78, 0.88)
const WATER_TINT := Color(0.55, 0.75, 1.0)    # what the liquid does to the light of whatever is in it (see _veil)
const LAVA_TINT := Color(1.0, 0.55, 0.3)
const VEIL_LAYER := 6  # over the creatures and what they carry, under the interface
const SEA_CLEAR_TOP := 0.45     # how much of the deep sea's color covers what lies behind it, at the surface and at the bottom
const SEA_CLEAR_BOTTOM := 0.8
const READ_CELLS := 256   # the most cells of new ground read in a frame, so that a pool spreading never stalls the game
const GROW := 12           # cells added at an edge the liquid has run up to
const EDGE_WET := 0.05     # how much liquid at the edge of its grid makes it grow
const MOST_COLS := 360     # the biggest a pool's grid can grow, so liquid spreading over a plain ends somewhere
const MOST_ROWS := 120
const ROWS_A_FRAME := 2   # rows of ground a pool reads in a frame while its liquid is being made
const WATER_STEP := 1.0 / 30.0  # seconds between rounds of flow: water, which takes two steps a round
const COOL_SECONDS := 75.0  # how long poured lava takes to cool to a crust
const CRUST := Color(0.16, 0.1, 0.1)
const LAVA_STEP := 1.0 / 14.0   # and lava, which is a little slower to move and takes one
const LAVA_REDRAW_GAP := 0.12  # the most often flowing lava works its drawn shapes out again: it costs more than the flow itself

const SWIM_DEPTH := 44.0   # how far under the surface of a sea the feet of a wizard are when it swims rather than wades
var width := 200.0
var depth := 90.0
var deep := false  # the sea of the ocean world (chapter 20): fixed water over the whole world, which never flows, and a wizard out of its depth in it swims
var lava := false
var cools := false  # lava from a volcano's eruption: it dulls as it cools, burns the whole time, and is gone when cold
var loose := false  # a puddle made by a spell, not a pool the world was dug with: it starts empty
var ground: Terrain  # the ground the pool sits in; when given, the liquid flows over it
var grid: LiquidGrid  # the flowing liquid, made when the pool first comes into view
var _to_read: Array[Rect2] = []  # strips of new ground still to be read, a few cells at a time
var _making: LiquidGrid  # a grid whose ground is being read a few rows a frame, before it takes over
var _making_row := 0
var clip: Array = []  # outlines of the open air, in world pixels: when given, the pool fills only the hollow
var _slabs: Array[Dictionary] = []  # each {"body": StaticBody2D, "x0": float, "x1": float, "y": float (the water's surface), "age": float}
var _tick := 0.0
var _t := 0.0
var _pieces: Array = []  # the pool's fill, cut to the hollow it sits in: worked out once, since the cave never changes
var _seen := true        # false while the pool is off screen: nothing about it is drawn or animated then
var _flow_clock := 0.0
var _walls_read := {}  # stone wall id -> the box it was read as, the last time the liquid looked at the walls
var _heat_grid: LiquidGrid        # the grid the last answer of heat_points() was worked out from, and its version then
var _heat_version := -1
var _heat_points := PackedVector2Array()
var _heat := 1.0         # how molten cooling lava still is: 1 is fresh, 0 is crust
var _reach: CollisionShape2D  # the area that finds the bodies near the liquid, kept as big as the grid
var _watch: VisibleOnScreenNotifier2D
var _runs: Array = []    # the grid's liquid as columns of stretches, worked out again when it changes
var _runs_version := -1
var _runs_made := -1.0  # when the drawn shapes were last worked out, by _t
var _mesh: ArrayMesh      # the liquid as one mesh of colored triangles, worked out when it changes, so drawing it each frame is one command
var _veil: Node2D         # in front of everything in the liquid, tinting it as the liquid does: whatever lies under the surface takes its color
var _veil_mesh: ArrayMesh # the liquid's shape, for the veil
var _edges: Array = []    # and the bright edges of its open surface: each {"line", "phase"}
var _air: Array = []      # the open air round the liquid, cut to its space, for cutting the liquid to the ground
var _air_area := Rect2()
var _air_dirty := true


func _ready() -> void:
	add_to_group("slippery")  # (only where it is frozen: see `covers`)
	if not lava:
		add_to_group("waters")
	material = ShaderMaterial.new()  # dithered bands, as pixel art is shaded
	(material as ShaderMaterial).shader = preload("res://scripts/terrain/pixel_liquid.gdshader")
	(material as ShaderMaterial).set_shader_parameter("levels", 14.0)
	_veil = Node2D.new()
	_veil.z_index = VEIL_LAYER
	_veil.z_as_relative = false
	var multiply := CanvasItemMaterial.new()
	multiply.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_veil.material = multiply
	_veil.draw.connect(_draw_veil)
	add_child(_veil)
	_reach = CollisionShape2D.new()
	_reach.shape = RectangleShape2D.new()
	add_child(_reach)
	_fit_reach()
	collision_mask = 6  # enemies and the player
	z_index = -1  # behind the ground: its slopes cover the pool's corners
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if lava:
		add_to_group("fires")
		add_to_group("danger")
	add_to_group("ponds")
	_pieces = _hollow()
	if ground != null:
		ground.about_to_change.connect(_on_ground_about_to_change)
		ground.changed.connect(_on_ground_changed)
	var notifier := VisibleOnScreenNotifier2D.new()
	_watch = notifier
	notifier.screen_entered.connect(func() -> void:
		_seen = true
		begin_grid()
		queue_redraw())
	notifier.screen_exited.connect(func() -> void: _seen = false)
	add_child(notifier)
	_fit_reach()
	_seen = false  # the notifier tells when it is on screen


func _physics_process(delta: float) -> void:
	_t += delta
	_tick -= delta
	if _seen:
		queue_redraw()
	var tick := _tick <= 0.0
	if tick:
		_tick = TICK
	_make_a_little()
	if tick:
		_look_at_walls()
	PerfTimer.begin(&"liquids")
	_flow(delta)
	PerfTimer.end(&"liquids")
	for body in get_overlapping_bodies():
		if not SpellTargets.affects(body) or _on_ice(body) or not holds(body):
			continue
		if deep and AirPocket.holds(get_tree(), SpellTargets.center_of(body)):
			continue  # an air pocket of a wreck: the water does not reach there
		if body is Wizard:
			body.soak(surface_at(body.global_position.x), molten())
		if deep and body is Wizard and body.global_position.y - surface_at(body.global_position.x) > SWIM_DEPTH:
			body.swim()  # out of its depth: it swims (see Wizard.swim)
		if molten():
			if tick:
				SpellTargets.hurt(body, LAVA_DAMAGE, "Fire", false, true)
		elif body.is_in_group("mobs"):
			body.apply_slow(0.3)
		else:
			body.apply_debuff("slow", 0.3)
	_age_ice(delta)
	_cool(delta)


## Lava from a volcano slowly dulls and, when it is cold, is gone. It burns the whole time.
func _cool(delta: float) -> void:
	if not cools or _heat <= 0.0:
		return
	_heat = maxf(_heat - delta / COOL_SECONDS, 0.0)
	if _heat <= 0.0 and grid != null:
		grid.take(grid.world_rect(), INF)
		queue_free()


## True for lava: it burns for as long as it is there, however far it has cooled.
func molten() -> bool:
	return lava


## Where the lava is, for what it heats: the top of each column that still holds it. A pool the liquid has run out of heats nothing,
## and one it has run into heats where it now lies, not where the pool was first dug.
func heat_points() -> PackedVector2Array:
	var points := PackedVector2Array()
	if grid == null:
		points.append(global_position + Vector2(width * 0.5, 0.0))
		return points
	if grid == _heat_grid and grid.version == _heat_version:
		return _heat_points  # asked many times a frame by everything that checks for fire, but the liquid only changes now and then
	var wet := grid.wet_columns()
	for c in range(wet.x, wet.y + 1):
		var runs: Array = grid.runs_in(c)
		if not runs.is_empty():
			points.append(Vector2(grid.origin.x + (c + 0.5) * LiquidGrid.CELL, (runs[0][0] + runs[0][1]) * 0.5))
	_heat_grid = grid
	_heat_version = grid.version
	_heat_points = points
	return points


## The space the liquid can reach: the pool itself, and room round it for liquid to spread into if the ground there is dug away. Once the liquid
## is flowing this is its grid, which grows wherever the liquid runs up to its edge.
func region() -> Rect2:
	if grid != null and grid.cols > 0:
		return grid.world_rect()
	var above := LOOSE_HEADROOM if loose else HEADROOM
	return Rect2(global_position + Vector2(-SIDE, -above), Vector2(width + SIDE * 2.0, depth + above + BELOW))


## Keeps the area that finds nearby bodies, and the rectangle that says when the liquid is on screen, as big as the space the liquid has.
func _fit_reach() -> void:
	var space := region()
	(_reach.shape as RectangleShape2D).size = space.size
	_reach.position = space.position - global_position + space.size * 0.5
	if _watch != null:
		_watch.rect = Rect2(space.position - global_position - Vector2(16.0, 32.0), space.size + Vector2(32.0, 48.0))


## True where the liquid cannot go: the ground, or a slab of a stone wall.
func _solid(point: Vector2) -> bool:
	if ground.solid_at(point):
		return true
	if get_tree().get_node_count_in_group("walls") == 0:
		return false
	for wall: StoneWall in get_tree().get_nodes_in_group("walls"):
		if wall.holds(point):
			return true
	return false


## A stone wall that has been raised or has crumbled since the liquid last looked is read again where it stands, so that liquid is stopped by a
## wall the way it is by any ground, and runs on where one has gone.
func _look_at_walls() -> void:
	if grid == null:
		return
	var now := {}
	for wall: StoneWall in get_tree().get_nodes_in_group("walls"):
		now[wall.get_instance_id()] = wall.footprint()
	for id: int in now:
		if not _walls_read.has(id) and now[id].intersects(grid.world_rect()):
			grid.read_ground(_solid, now[id].grow(LiquidGrid.CELL))
	for id: int in _walls_read:
		if not now.has(id) and _walls_read[id].intersects(grid.world_rect()):
			grid.read_ground(_solid, _walls_read[id].grow(LiquidGrid.CELL))
	_walls_read = now


## Makes the flowing liquid at once, full wherever the pool was, if it has not been made yet.
func ensure_grid() -> void:
	if grid != null or ground == null:
		return
	_making = null
	grid = LiquidGrid.new()
	grid.setup(region())
	grid.read_ground(_solid)
	if not loose:
		grid.fill(Rect2(global_position + Vector2(-EDGE, 0.0), Vector2(width + EDGE * 2.0, depth)))


## Starts making the liquid a few rows of ground a frame, so that a pool coming into view never stalls the game. It takes over when it is ready.
func begin_grid() -> void:
	if grid != null or _making != null or ground == null:
		return
	_making = LiquidGrid.new()
	_making.setup(region())
	_making_row = 0


func _make_a_little() -> void:
	if _making == null:
		return
	_making.read_rows(_solid, _making_row, _making_row + ROWS_A_FRAME - 1)
	_making_row += ROWS_A_FRAME
	if _making_row < _making.rows:
		return
	grid = _making
	_making = null
	if not loose:
		grid.fill(Rect2(global_position + Vector2(-EDGE, 0.0), Vector2(width + EDGE * 2.0, depth)))
	grid.wake()


## The liquid's steps are worked out on another core while the rest of the game goes on, and taken in at the next step's time (see
## `LiquidGrid.step_later`), so a big pool of lava never stalls a frame.
func _flow(delta: float) -> void:
	if grid == null:
		return
	if grid.working():
		grid.settle()  # (done long since, as a rule: a whole frame has gone by)
		_make_room()
	_read_a_little()
	if grid.asleep:
		return
	_flow_clock += delta
	if _flow_clock >= (LAVA_STEP if lava else WATER_STEP):
		_flow_clock = 0.0  # (one step at most in a frame, however long the frame was)
		grid.step_later(1 if lava else 2)


func _exit_tree() -> void:
	if grid != null:
		grid.settle()  # a core must not be left working on a grid that is going


## Puts a strip of new ground on the list to be read, cut into pieces small enough to read in one frame each.
func _read_later(area: Rect2) -> void:
	var cell := LiquidGrid.CELL
	var cols := ceili(area.size.x / cell)
	var rows := ceili(area.size.y / cell)
	if cols * rows <= READ_CELLS:
		_to_read.append(area)
	elif cols >= rows:
		var step := maxi(READ_CELLS / maxi(rows, 1), 1)
		for c in range(0, cols, step):
			_to_read.append(Rect2(area.position + Vector2(c * cell, 0.0), Vector2(minf(step, cols - c) * cell, area.size.y)))
	else:
		var step := maxi(READ_CELLS / maxi(cols, 1), 1)
		for r in range(0, rows, step):
			_to_read.append(Rect2(area.position + Vector2(0.0, r * cell), Vector2(area.size.x, minf(step, rows - r) * cell)))


## Reads the next piece of new ground, if there is one.
func _read_a_little() -> void:
	if not _to_read.is_empty():
		grid.read_ground(_solid, _to_read.pop_front())


## Liquid that has run to the edge of its grid gets more room there, as far as the ground lets it go.
func _make_room() -> void:
	if not _to_read.is_empty():
		return  # the last strip is still being read
	var wanted := grid.edges_wet(EDGE_WET)
	if wanted == 0:
		return
	var left := GROW if wanted & LiquidGrid.LEFT != 0 and grid.cols + GROW <= MOST_COLS else 0
	var right := GROW if wanted & LiquidGrid.RIGHT != 0 and grid.cols + left + GROW <= MOST_COLS else 0
	var up := GROW if wanted & LiquidGrid.UP != 0 and grid.rows + GROW <= MOST_ROWS else 0
	var down := GROW if wanted & LiquidGrid.DOWN != 0 and grid.rows + up + GROW <= MOST_ROWS else 0
	if left + right + up + down == 0:
		return
	var before := grid.world_rect()
	grid.grow(left, right, up, down)
	var after := grid.world_rect()
	# Only the strips that were added are read, a little each frame (the new cells are ground until they are read, so the liquid waits for them).
	if left > 0:
		_read_later(Rect2(after.position, Vector2(left * LiquidGrid.CELL, after.size.y)))
	if right > 0:
		_read_later(Rect2(Vector2(before.end.x, after.position.y), Vector2(right * LiquidGrid.CELL, after.size.y)))
	if up > 0:
		_read_later(Rect2(after.position, Vector2(after.size.x, up * LiquidGrid.CELL)))
	if down > 0:
		_read_later(Rect2(Vector2(after.position.x, before.end.y), Vector2(after.size.x, down * LiquidGrid.CELL)))
	_fit_reach()


## The ground is about to be dug: make the liquid first, so it has the pool as it was.
func _on_ground_about_to_change(area: Rect2) -> void:
	if area.intersects(region()):
		ensure_grid()  # (at once: the pool as it was, before the pit)


## The ground has changed: the liquid looks at it again and flows into whatever was opened.
func _on_ground_changed(area: Rect2) -> void:
	_air_dirty = true
	if grid != null and area.intersects(region()):
		grid.read_ground(_solid, area.grow(LiquidGrid.CELL))


## True where a point is in the liquid.
func wet_at(point: Vector2) -> bool:
	if grid != null:
		return grid.wet_at(point)
	return Rect2(global_position, Vector2(width, depth)).has_point(point)


## The surface of this pool's water at an x that lies over it, or INF: not lava, and nothing at an x the pool does not span. A flowing pool answers from its grid, the sea of the
## ocean (fixed water that never flows, so it has no grid) from the top of its box: a wave or a lily pad rides the one as it rides the other.
func level_at(x: float) -> float:
	if lava:
		return INF
	if grid != null:
		return grid.surface_at(x)
	if x >= global_position.x and x <= global_position.x + width:  # nobody has seen it yet, so its liquid has not begun to flow: it lies as it was dug
		return global_position.y
	return INF


## The height of the liquid's surface where a body at this x would stand in it.
func surface_at(x: float) -> float:
	if grid != null:
		var level := grid.surface_at(x)
		if level < INF:
			return level
	return global_position.y


## Puts water in at a point of the world (a spring, a spill). Returns how much went in.
func pour(point: Vector2, amount: float) -> float:
	_heat = 1.0  # fresh lava heats the pool again
	if cools and lava and not is_in_group("fires"):
		add_to_group("fires")
		add_to_group("danger")
	ensure_grid()
	if grid == null:
		return 0.0
	var put := 0.0
	for dx in [-LiquidGrid.CELL, 0.0, LiquidGrid.CELL]:  # over three cells, so it runs out both ways
		put += grid.add(point + Vector2(dx, 0.0), amount / 3.0)
	return put


## Takes liquid out from the surface down within a rectangle of the world, up to an amount. Returns how much came out.
func draw_off(area: Rect2, amount: float) -> float:
	if grid == null:
		return 0.0
	return grid.take(area, amount)


## The pool whose liquid has room at a point of the world, or null if there is none.
static func water_near(tree: SceneTree, point: Vector2) -> Pond:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		if not pond.lava and pond.region().has_point(point):
			return pond
	return null


## The height of the water's surface at an x, when there is water within `reach` of a height `near` (a pad drawn there floats on it); INF if not.
static func surface_near(tree: SceneTree, x: float, near: float, reach: float) -> float:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		var level := pond.level_at(x)
		if level < INF and absf(level - near) <= reach:
			return level
	return INF


## The surface of water at this x that lies at the height `y` or below it, no further below than `reach` (INF when there is none): what a thing drawn over
## a pool settles on. Water above `y` does not count, so nothing floats on a pool that lies over its head.
static func surface_below(tree: SceneTree, x: float, y: float, reach: float) -> float:
	var best := INF
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		var level := pond.level_at(x)
		if level < INF and level >= y - 6.0 and level - y <= reach and level < best:
			best = level
	return best


## The puddle of lava that has room at a point of the world, or null if there is none. A pool the world was dug with is not one
## to join: lava poured beside it makes a puddle of its own, which flows into the pool if the ground slopes that way.
static func lava_near(tree: SceneTree, point: Vector2) -> Pond:
	for pond: Pond in tree.get_nodes_in_group("ponds"):
		if pond.lava and pond.loose and pond.region().has_point(point):
			return pond
	return null


## Water (or lava) spilt at a point: it joins the pool there, or, where there is none, makes a puddle of its own that runs over the ground.
static func spill(parent: Node, ground: Terrain, point: Vector2, amount: float, molten := false) -> Pond:
	var pond := lava_near(parent.get_tree(), point) if molten else water_near(parent.get_tree(), point)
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


## The stretch of liquid in the column at this x, as the heights of its top and bottom (the tallest, if there are several); (0, 0) when it is dry.
## Before the liquid flows it is the pool as it was dug.
func wet_span(x: float) -> Vector2:
	if grid == null:
		return Vector2(global_position.y, global_position.y + depth) if x >= global_position.x and x <= global_position.x + width else Vector2.ZERO
	var c := floori((x - grid.origin.x) / LiquidGrid.CELL)
	if c < 0 or c >= grid.cols:
		return Vector2.ZERO
	var best := Vector2.ZERO
	for run: Array in grid.runs_in(c):
		if run[1] - run[0] > best.y - best.x:
			best = Vector2(run[0], run[1])
	return best


## True when a body is in the liquid: its feet or its middle are.
func holds(body: Node2D) -> bool:
	return wet_at(body.global_position + Vector2(0.0, -4.0)) or wet_at(SpellTargets.center_of(body))


## Whether there is water at a point (Elements asks every source of water: see `wets`).
func wets(point: Vector2) -> bool:
	return not lava and wet_at(point)


## Whether a body stands on ice that was frozen over this water (fire would melt what it stands on).
func carries(body: Node2D) -> bool:
	return _on_ice(body)


## True when a point is on the frozen top of this pond, where a foot slides.
func covers(point: Vector2) -> bool:
	for slab in _slabs:
		if point.x >= slab["x0"] and point.x <= slab["x1"] and absf(point.y - slab["y"]) <= 10.0:
			return true
	return false


## True when the body stands on frozen water rather than in it.
func _on_ice(body: Node2D) -> bool:
	for slab in _slabs:
		if body.global_position.x >= slab["x0"] and body.global_position.x <= slab["x1"] and body.global_position.y <= slab["y"] + 6.0:
			return true
	return false


## Freezes the surface between two x positions, as far as the pond reaches. Returns false for lava, which does not freeze.
func freeze_span(x0: float, x1: float) -> bool:
	if lava:
		return false
	var left := maxf(x0, global_position.x)
	var right := minf(x1, global_position.x + width)
	var level := global_position.y
	if grid != null:  # where the liquid flows, the ice lies on the surface as it is now, as far as that surface stays level
		var middle := (x0 + x1) * 0.5
		level = grid.surface_at(middle)
		if level == INF:
			return false
		left = middle
		right = middle
		while left - 8.0 >= x0 and absf(grid.surface_at(left - 8.0) - level) <= LiquidGrid.CELL:
			left -= 8.0
		while right + 8.0 <= x1 and absf(grid.surface_at(right + 8.0) - level) <= LiquidGrid.CELL:
			right += 8.0
	if right - left < 12.0:
		return false
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(right - left, ICE_THICKNESS)
	shape.shape = rect
	shape.position = Vector2((left + right) * 0.5 - global_position.x, level - global_position.y + ICE_THICKNESS * 0.5)
	body.add_child(shape)
	add_child(body)
	_slabs.append({"body": body, "x0": left, "x1": right, "y": level, "age": 0.0})
	Sfx.cue("pond", "ice", Vector2((left + right) * 0.5, level))
	Shatter.spawn(get_parent(), Vector2((left + right) * 0.5, level), Color("#cdeeff"))
	return true


## Ice lasts a while, and melts at once where fire reaches it.
func _age_ice(delta: float) -> void:
	for i in range(_slabs.size() - 1, -1, -1):
		var slab: Dictionary = _slabs[i]
		slab["age"] += delta
		var box := Rect2(slab["x0"], slab["y"], slab["x1"] - slab["x0"], ICE_THICKNESS)
		if slab["age"] >= ICE_SECONDS or SpellTargets.fire_touching(get_tree(), box):
			slab["body"].queue_free()
			Fx.smoke(get_parent(), box.get_center(), Color(0.85, 0.95, 1.0, 0.5), 5, 24.0, 30.0)
			_slabs.remove_at(i)
	if _seen:
		queue_redraw()


func danger_at(point: Vector2) -> bool:
	if grid != null:
		return molten() and (grid.wet_at(point + Vector2(0.0, 20.0)) or wet_at(point) or wet_at(point + Vector2(0.0, -4.0)))  # (lava lying over the ground is in it, as well as lava a step below)
	return molten() and point.x >= global_position.x and point.x <= global_position.x + width and point.y > global_position.y - 20.0 and point.y < global_position.y + depth


## The pool's fill, cut to the open air round it when there are cave outlines to cut it to.
func _hollow() -> Array:
	# A little wider than the pool: the smoothed edges of the hollow bulge past the columns it is dug in, and the fill is cut to the hollow anyway.
	var fill := PackedVector2Array([Vector2(-EDGE, 2), Vector2(width + EDGE, 2), Vector2(width + EDGE, depth), Vector2(-EDGE, depth)])
	if clip.is_empty():
		return [fill]
	var window := Rect2(global_position - Vector2(16.0, 16.0), Vector2(width + 32.0, depth + 32.0))
	var pieces := []
	for outline: PackedVector2Array in clip:
		var bounds := Rect2(outline[0], Vector2.ZERO)
		for point in outline:
			bounds = bounds.expand(point)
		if not bounds.intersects(window):
			continue  # an outline whose box misses this pool cannot cut it (its points are far apart, so its box is what counts)
		var local := PackedVector2Array()
		for point in outline:
			local.append(point - global_position)
		for part: PackedVector2Array in Geometry2D.intersect_polygons(fill, local):
			pieces.append(part)
	return pieces


## The pool: a solid fill, lighter at the surface, with a moving bright edge, and ice where it is frozen.
func _draw() -> void:
	var top := Color(0.92, 0.4, 0.1) if lava else WATER_TOP
	var bottom := Color(0.4, 0.07, 0.05) if lava else WATER_BOTTOM
	var rim := Color(0.95, 0.68, 0.25) if lava else WATER_RIM
	var tint := _tint()
	top = _before_veil(top, tint)
	bottom = _before_veil(bottom, tint)
	rim = _before_veil(rim, tint)
	if deep:  # the sea of the ocean is see-through, so the scenery under it shows, fading with depth
		top.a = SEA_CLEAR_TOP
		bottom.a = SEA_CLEAR_BOTTOM
	if cools and lava:  # cooling lava goes dark
		var crust := (1.0 - _heat) * 0.35  # it dulls, but never looks like anything that is safe to touch
		top = top.lerp(CRUST, crust)
		bottom = bottom.lerp(CRUST, crust)
		rim = rim.lerp(CRUST.lightened(0.25), crust)
	_veil.queue_redraw()
	if grid != null:
		_draw_liquid(top, bottom, rim)
		_draw_ice()
		return
	for part: PackedVector2Array in _pieces:
		var colors := PackedColorArray()
		for point in part:
			colors.append(top.lerp(bottom, clampf(point.y / depth, 0.0, 1.0)))
		draw_polygon(part, colors)
	var surface := PackedVector2Array()
	for i in int((width + EDGE * 2.0) / 8.0) + 1:
		var x := minf(i * 8.0, width + EDGE * 2.0) - EDGE
		surface.append(Vector2(x, 1.0 + sin(_t * 2.0 + x * 0.08) * 1.5))
	for part: PackedVector2Array in _pieces:  # the bright edge only where there is hollow for it, never over the ground
		for line: PackedVector2Array in Geometry2D.intersect_polyline_with_polygon(surface, part):
			draw_polyline(line, rim, 2.0)
	_draw_ice()


func _tint() -> Color:
	return LAVA_TINT if lava else WATER_TINT


## The color to paint the pool so that it comes out as the color wanted once the veil has been over it.
func _before_veil(color: Color, tint: Color) -> Color:
	return Color(minf(color.r / tint.r, 1.0), minf(color.g / tint.g, 1.0), minf(color.b / tint.b, 1.0), color.a)


## The veil: the shape of the liquid, multiplied over everything drawn before it, so a stone, a creature, a page or a spark in the liquid looks to be in it.
func _draw_veil() -> void:
	var tint := _tint()
	if grid == null:
		for part: PackedVector2Array in _pieces:
			_veil.draw_colored_polygon(part, tint)
	elif _veil_mesh != null:
		_veil.draw_mesh(_veil_mesh, null)


func _draw_ice() -> void:
	for slab in _slabs:
		var rect := Rect2(slab["x0"] - global_position.x, slab["y"] - global_position.y, slab["x1"] - slab["x0"], ICE_THICKNESS)
		draw_texture_rect(ICE_TEXTURE, rect, true, Color(0.85, 0.95, 1.0))


## The height of the open surface in a column beside one being drawn, when it is near enough to run on from it; the height given when it is not.
func _surface_beside(c: int, height: float) -> float:
	if c < 0 or c >= _runs.size() or _runs[c] == null:
		return height
	for run: Array in _runs[c]:
		var other: float = run[0] - global_position.y
		if run[2] and absf(other - height) <= LiquidGrid.CELL * 1.6:
			return other
	return height


## The flowing liquid: each column's stretches of it as a block shaded from the surface down, and a bright edge on the open surface. Where
## the liquid lies against the ground it is cut to the smooth edge of the ground, so a slope looks as smooth with liquid on it as without.
func _draw_liquid(top: Color, bottom: Color, rim: Color) -> void:
	if (_runs_version != grid.version and _t - _runs_made >= (LAVA_REDRAW_GAP if lava else 0.0)) or _air_dirty:
		_runs_version = grid.version
		_runs_made = _t
		_runs = []
		_runs.resize(grid.cols)
		var wet := grid.wet_columns()
		for c in range(wet.x, wet.y + 1):
			_runs[c] = grid.runs_in(c)
		_build_shapes(top, bottom)
	if _mesh != null:
		draw_mesh(_mesh, null)
	for edge: Dictionary in _edges:
		draw_set_transform(Vector2(0.0, 1.0 + sin(_t * 2.0 + edge["phase"] * 0.08) * 1.5))
		draw_polyline(edge["line"], rim, 2.0)
	draw_set_transform(Vector2.ZERO)


## Adds the triangles of a piece of liquid to a mesh being built, and says whether it had any.
func _triangulate(piece: PackedVector2Array, points: PackedVector2Array, indices: PackedInt32Array) -> bool:
	if Geometry2D.is_polygon_clockwise(piece) or piece.size() < 3:
		return false
	var triangles := Geometry2D.triangulate_polygon(piece)
	if triangles.is_empty():
		return false
	for index in triangles:
		indices.append(points.size() + index)
	points.append_array(piece)
	return true


## The veil where the ground is not cut to the liquid: the ground is drawn over the liquid, but the veil lies over everything, so it is made of small squares and
## leaves out those that lie in the ground, or the ground beside a pool comes out tinted.
func _veil_open_squares(outline: PackedVector2Array, points: PackedVector2Array, indices: PackedInt32Array) -> void:
	var box := Rect2(outline[0], Vector2.ZERO)
	for point in outline:
		box = box.expand(point)
	var step := 8.0
	var y := box.position.y
	while y < box.end.y:
		var x := box.position.x
		while x < box.end.x:
			var at := global_position + Vector2(x + step * 0.5, y + step * 0.5)
			if ground == null or not ground.solid_at(at):
				_triangulate(PackedVector2Array([Vector2(x, y), Vector2(x + step, y), Vector2(x + step, y + step), Vector2(x, y + step)]), points, indices)
			x += step
		y += step


## Works out the polygons of the liquid from its columns. Runs that lie against the ground reach into it by a whole cell and are then cut
## to the air, so nothing of them shows but the part in the open; the rest are plain blocks. An open surface meets the surface of the column
## beside it halfway, so the top runs on in a slope instead of a staircase of cells.
func _build_shapes(top: Color, bottom: Color) -> void:
	_edges = []
	var points := PackedVector2Array()
	var shades := PackedColorArray()
	var indices := PackedInt32Array()
	var veil_points := PackedVector2Array()
	var veil_indices := PackedInt32Array()
	var air := _air_pieces()
	var cell := LiquidGrid.CELL
	var shift := grid.origin - global_position
	for c in _runs.size():
		if _runs[c] == null:
			continue
		for run: Array in _runs[c]:
			var x0 := shift.x + c * cell
			var y0: float = run[0] - global_position.y
			var y1: float = run[1] - global_position.y
			var against: bool = run[3] or run[4] or run[5]
			var reach := cell if (against and not air.is_empty()) else RIM_OVERLAP
			var left := x0 - (reach if run[3] else 0.0)
			var right := x0 + cell + (reach if run[4] else 0.0)
			var low := y1 + (reach if run[5] else 0.0)
			var top_left := y0
			var top_right := y0
			if run[2]:
				top_left = (y0 + _surface_beside(c - 1, y0)) * 0.5 if not run[3] else y0
				top_right = (y0 + _surface_beside(c + 1, y0)) * 0.5 if not run[4] else y0
			var outline := PackedVector2Array([Vector2(left, top_left), Vector2(right, top_right), Vector2(right, low), Vector2(left, low)])
			var pieces: Array = [outline]
			if against and not air.is_empty():
				pieces = []
				for open: PackedVector2Array in air:
					pieces.append_array(Geometry2D.intersect_polygons(outline, open))
			for piece: PackedVector2Array in pieces:
				if _triangulate(piece, points, indices):
					for point in piece:
						shades.append(top.lerp(bottom, clampf(point.y / depth, 0.0, 1.0)))
			if air.is_empty():
				_veil_open_squares(outline, veil_points, veil_indices)
			if run[2]:
				var surface := PackedVector2Array([Vector2(left, top_left), Vector2(right, top_right)])
				var lines: Array = [surface]
				if against and not air.is_empty():
					lines = []
					for open: PackedVector2Array in air:
						lines.append_array(Geometry2D.intersect_polyline_with_polygon(surface, open))
				for line: PackedVector2Array in lines:
					_edges.append({"line": line, "phase": x0 + cell * 0.5})
	_mesh = null
	_veil_mesh = null
	if not indices.is_empty():
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_COLOR] = shades
		arrays[Mesh.ARRAY_INDEX] = indices
		_mesh = ArrayMesh.new()
		_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var shape := veil_points if air.is_empty() else points
		if shape.is_empty() or (veil_indices.is_empty() and air.is_empty()):
			return  # (no open squares to veil: a mesh built from nothing is an engine error each frame)
		var tints := PackedColorArray()
		tints.resize(shape.size())
		tints.fill(_tint())
		_veil_mesh = ArrayMesh.new()
		arrays[Mesh.ARRAY_VERTEX] = shape
		arrays[Mesh.ARRAY_INDEX] = veil_indices if air.is_empty() else indices
		arrays[Mesh.ARRAY_COLOR] = tints
		_veil_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## The open air round the liquid, as polygons in the pool's own coordinates, or none where the ground has no smooth edge of its own (the
## waiting room's, which is drawn over the liquid). Made again when the ground changes or the liquid's space grows.
func _air_pieces() -> Array:
	if ground == null or not ground.tiled or grid == null:
		return []
	var area := grid.world_rect().grow(LiquidGrid.CELL * 2.0)
	if _air_dirty or area != _air_area:
		_air_dirty = false
		_air_area = area
		_air = []
		var window := PackedVector2Array([area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)])
		for outline: PackedVector2Array in ground.air_in(area):
			for piece: PackedVector2Array in Geometry2D.intersect_polygons(outline, window):
				var local := PackedVector2Array()
				for point in piece:
					local.append(point - global_position)
				_air.append(local)
	return _air


## What this fire is to everything else that cares about fire (SpellTargets.fire_points): where it burns, how hot, how big, and whether it is a shot.
func fire_profile() -> Array:
	var fires := []
	for point in heat_points():
		fires.append({"at": point, "heat": 1.0, "size": LiquidGrid.CELL if grid != null else width * 0.5, "shot": false})
	return fires


func is_water() -> bool:
	return not molten()


## What going through it does (see Perils): lava burns; water only slows.
func peril_at(point: Vector2) -> Dictionary:
	if not molten():
		return {"harm": 0.0, "pace": BodyStates.pace("slowed")} if wet_at(point) else {}  # water does no harm, but slows whoever is in it
	return {"harm": LAVA_DAMAGE / TICK, "pace": BodyStates.pace("slowed"), "kind": "heat", "after": Substances.BURN_SECONDS / Substances.BURN_GAP * Substances.BURN_DAMAGE} if danger_at(point) else {}


func peril_kind() -> String:
	return "heat" if molten() else ""


func peril_box() -> Rect2:
	return region()


func undone_by() -> Array:
	return []
