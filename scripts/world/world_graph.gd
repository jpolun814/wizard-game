class_name WorldGraph
extends RefCounted

## The shape of a world before any ground is made: the surface (see SurfaceGen), halls placed under
## it, and the passages
## between them. A hall is a cave chamber with a floor level, a width and a height: a cavern, now
## and then a great hall
## (wide and tall, an arena) or a small vault. Halls are joined two ways. A tunnel leaves the end of
## a hall and climbs or
## sinks a little to the hall beside it. A descent leaves the middle of a floor, or a ledge on the
## surface, on a steep
## ramp to a hall below it, or above it. So a hall can have many ways in and out, and the surface
## has a way down in
## every biome. Halls lie anywhere under the ground, mountains included.
## Everything here comes from the rng it is given, so one seed
## always gives one graph.

const FULL := Vector2i(1200, 380)  # the first world, in tiles
# one way down for about this many columns of surface
const ENTRANCE_SPACING := 45
const SURFACE_APART := 34       # columns between two ways down from the surface
# the wizards of a match: every place that counts them (seats, starting places, looks) follows this
const PLAYERS := 8
const SURFACE_ROW := SurfaceGen.BASE_ROW  # the row where the plains start
const STEEP := 1.0          # columns a tunnel needs for each row it climbs: 45 degrees at the most
const FLAT := 6             # columns a tunnel runs level out of a cave's end
const MOUTH_APART := 14     # columns between two ramps down from one floor
const COVER := 6            # rows of rock a cave keeps over its roof
# the underground's layout: loose rows of caves, each knocked well off its place so they do not
# read as rows. A ramp out of a floor starts at least MOUTH_OFF columns toward its own side of the
# middle, so two going opposite ways never cross
const MOUTH_OFF := 7
const MOUTH_IN := 8         # and at least this far in from the cave's end, clear of the end tunnel
const ROW_DROP := Vector2i(18, 28)  # the least and most rows from one row of caves to the next
const FIRST_LAYER := 30     # rows from the lowest ground down to the first row's floors
const COLUMNS_PER_CAVE := 112
# a world narrower than this has its two side caves hard against its walls, or no ramp fits between
const NARROW := 180
const SHIFT := 8            # columns a cave is knocked off its place, either way
const LIFT := 6             # and rows
const CAVE_HALF := Vector2i(15, 22)  # the least and most of a cave's half width
const CAVE_AIR := Vector2i(11, 22)    # and of its height
const LANDING_HW := 16      # a switchback's landing: room for its ramp out of the floor
const LEAST_RUN := 14       # the shortest tunnel between two cave ends
const LEAST_DROP := 10      # the least a floor ramp goes down
# rough stairs, where no walk-up slope fits: so many rows up for so many columns along
const STEP_ROWS := 3
const STEP_COLS := 2
const STAIR := STEP_COLS / float(STEP_ROWS)
const STAIR_AIR := 10       # rows of air over stairs, for the jump
const TUNNEL_REACH := 90    # the longest a tunnel runs, in columns
# rows of air in a tunnel: low (only just clearing a wizard), middling, tall
const PASSAGE_AIR: Array[int] = [6, 8, 12]
# how many tunnels a cave is dealt, one of these
const TUNNELS_DEALT: Array[int] = [2, 3, 4, 4, 4]
const LAYOUT_TRIES := 6     # layouts tried until one leaves at most one cave out

## Each room: {"id", "cx": middle column, "cy": the row where its floor starts (first solid row at
## the middle), "hw": half its
## width, "air": its height at the middle, "role": cavern / great / vault, "kind": start / area /
## branch,
## "depth": passages from the start, "zone": 0 to 2, how far along the run it is}. Each link:
## {"a", "b": room ids, "slope": columns per row, "air": rows of air, "pa", "pb": the
## two mouths, as tiles, pa in room a and pb in room b, "inside_a" or "inside_b": true when that
## mouth is in the middle of
## a floor rather than at a hall's end}.
var size := FULL  # the world it is built for, in tiles: the portal collapses into smaller ones
var top_row := 0  # the underground: the highest a cave's floor may be
var rooms: Array[Dictionary] = []
var links: Array[Dictionary] = []
var surface := {}
var start := 0
var deepest := 0  # the hall farthest, by passages, from the start
# where up to PLAYERS players are set down: {"x": the column on the surface, "room": the hall below
# it}
var spawns: Array[Dictionary] = []
var _bands: Array[PackedVector2Array] = []  # the rock each link takes, in the links' order


## The underground: solid rock, caves cut through it in staggered rows, and tunnels between them
## until every cave can be reached and most have a second way in (owner, 2026-12-23). A cave takes a
## tunnel at each end and a ramp out of its floor to either side, so from one to four.
static func build(rng: RandomNumberGenerator, biome: String, world_size: Vector2i) -> WorldGraph:
	var best: WorldGraph = null
	for attempt in LAYOUT_TRIES:
		var graph := _lay_out(rng, biome, world_size)
		var left_out := graph._drop_unreached()
		if best == null or graph.rooms.size() > best.rooms.size():
			best = graph
		if left_out <= 1:
			break
	best._classify(rng)
	best._pick_spawns()
	return best


## A world with no caves: only the surface, with the players' places spread along it. The last world
## of a match, with nowhere to hide.
static func build_open(rng: RandomNumberGenerator, biome: String,
	world_size: Vector2i) -> WorldGraph:
	var graph := WorldGraph.new()
	graph.size = world_size
	graph.surface = SurfaceGen.build(world_size.x, biome, rng)
	graph._add_room({
		"cx": world_size.x / 2, "cy": SURFACE_ROW, "hw": world_size.x / 2 - 4,
		"air": SURFACE_ROW - 3, "surface": true,
		"mouths": [], "role": "surface"
	})
	graph._classify(rng)
	for column: int in graph.surface["starts"]:  # on level ground, well apart (see SurfaceGen._starts)
		graph.spawns.append({"x": column, "room": 0, "side": 0})
	return graph


static func _lay_out(rng: RandomNumberGenerator, biome: String,
		world_size: Vector2i) -> WorldGraph:
	var graph := WorldGraph.new()
	graph.size = world_size
	graph.surface = SurfaceGen.build(world_size.x, biome, rng)
	graph._add_room({
		"cx": world_size.x / 2, "cy": SURFACE_ROW, "hw": world_size.x / 2 - 4,
		"air": SURFACE_ROW - 3, "surface": true, "mouths": [], "role": "surface"
	})
	graph._scatter_caves(rng)
	graph._connect(rng)
	return graph


## Caves in loose rows, every other row shifted half a place, so each has neighbors near enough to
## reach; small ones mostly, now and then a big one.
func _scatter_caves(rng: RandomNumberGenerator) -> void:
	var deepest_ground := 0
	for row: int in surface["floor"]:
		deepest_ground = maxi(deepest_ground, row)
	top_row = deepest_ground + FIRST_LAYER
	var across := maxi(2, roundi(size.x / float(COLUMNS_PER_CAVE)))
	var slot := size.x / across
	var row := top_row
	var layer := 0
	while row < size.y - 14:
		var shift := slot / 2 if layer % 2 == 1 else 0
		for k in across - (layer % 2):
			var hw := roundi(lerpf(CAVE_HALF.x, CAVE_HALF.y, pow(rng.randf(), 2.0)))
			var at := shift + slot * k + slot / 2 + rng.randi_range(-SHIFT, SHIFT)
			if size.x < NARROW:
				hw = rng.randi_range(CAVE_HALF.x, CAVE_HALF.x + 2)
				at = size.x / 2 if layer % 2 == 1 else (0 if k == 0 else size.x)
			var spec := {"cx": clampi(at, hw + 6, size.x - hw - 7),
				"cy": row + rng.randi_range(-LIFT, LIFT), "hw": hw,
				"air": rng.randi_range(CAVE_AIR.x, CAVE_AIR.y), "mouths": [], "role": "cavern"}
			if spec["air"] > 15 and hw > 20:
				spec["role"] = "great"
			elif hw <= 14:
				spec["role"] = "vault"
			var near := _cave_box(spec).grow(3)
			var crowded := rooms.slice(1).any(func(other: Dictionary) -> bool:
				return near.intersects(_cave_box(other)))
			if _fits(spec) and not crowded:
				_add_room(spec)
		row += rng.randi_range(ROW_DROP.x, ROW_DROP.y)
		layer += 1


## Ways down from the surface first, then a tunnel wherever two parts are still apart, then more
## until each cave has about as many as it was dealt.
func _connect(rng: RandomNumberGenerator) -> void:
	var pairs: Array = []
	for a in range(1, rooms.size()):
		for b in range(a + 1, rooms.size()):
			var apart := Vector2(rooms[b]["cx"] - rooms[a]["cx"], rooms[b]["cy"] - rooms[a]["cy"]).length()
			if apart < TUNNEL_REACH * 1.5:
				pairs.append([apart * rng.randf_range(0.7, 1.3), a, b])
	# neighbors a ramp out of a floor can reach come first: those make the net
	for pair: Array in pairs:
		var dy: int = absi(rooms[pair[2]]["cy"] - rooms[pair[1]]["cy"])
		if dy >= ROW_DROP.x - LIFT and dy <= ROW_DROP.y + LIFT:
			pair[0] -= TUNNEL_REACH * 2.0
	pairs.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var part: Array = range(rooms.size())  # which part of the maze each room is in
	_dig_ways_down(rng, part)
	for pair: Array in pairs:
		if part[pair[1]] != part[pair[2]] and _try_tunnel(pair[1], pair[2], rng):
			_merge(part, pair[1], pair[2])
			_take_in(part, pair[1])
	var wanted: Array = []
	for room in rooms:
		wanted.append(TUNNELS_DEALT[rng.randi() % TUNNELS_DEALT.size()])
	for pair: Array in pairs:
		var a: int = pair[1]
		var b: int = pair[2]
		if (_tunnels_of(a) < wanted[a] and _tunnels_of(b) < wanted[b] and not linked(a, b)
				and _try_tunnel(a, b, rng)):
			_merge(part, a, b)
			_take_in(part, a)


static func _merge(part: Array, a: int, b: int) -> void:
	var from: int = part[b]
	for i in part.size():
		if part[i] == from:
			part[i] = part[a]


## A switchback's landing is in the same part of the maze as the caves it joins.
func _take_in(part: Array, with: int) -> void:
	while part.size() < rooms.size():
		part.append(part[with])


func _tunnels_of(id: int) -> int:
	return neighbors(id).size()


## Steep ramps from the open ground into the highest caves, spread along the world.
func _dig_ways_down(rng: RandomNumberGenerator, part: Array) -> void:
	var wanted := maxi(2, size.x / ENTRANCE_SPACING)
	for attempt in 600:
		if rooms[0]["mouths"].size() >= wanted:
			return
		var x := rng.randi_range(22, size.x - 22)
		var near := not _clear_ground(x)
		for other: int in rooms[0]["mouths"]:
			near = near or absi(other - x) < SURFACE_APART
		if near:
			continue
		var from := Vector2i(x, surface["floor"][x])
		var id := rng.randi_range(1, rooms.size() - 1)
		if rooms[id]["cy"] > top_row + ROW_DROP.y + LIFT:
			continue
		var side := 1 if rooms[id]["cx"] > x else -1
		var end := exit_of(rooms[id], -side)
		if rooms[id].has("tunnel_%d" % -side) or not _walkable_ramp(from, end, side):
			continue
		var link := {"a": 0, "b": id, "pa": from, "pb": end, "slope": STEEP, "inside_a": true,
			"air": PASSAGE_AIR[1]}
		if _lay(link, rng):
			rooms[0]["mouths"].append(x)
			rooms[id]["tunnel_%d" % -side] = true
			_merge(part, 0, id)


## A ramp out of a floor drops at once, at 45 degrees, and runs level to the cave it goes to.
static func _walkable_ramp(from: Vector2i, end: Vector2i, side: int, slope := STEEP) -> bool:
	var run := (end.x - from.x) * side
	var drop := end.y - from.y
	return drop >= LEAST_DROP and run >= ceili(drop * slope) + 2 and run <= TUNNEL_REACH


## A tunnel between two caves: end to end where one walk's slope will do it, else out of the floor
## of the higher one into the near end of the lower.
func _try_tunnel(one: int, other: int, rng: RandomNumberGenerator) -> bool:
	var a := one if rooms[one]["cx"] <= rooms[other]["cx"] else other
	var b := other if a == one else one
	if not rooms[a].has("tunnel_1") and not rooms[b].has("tunnel_-1"):
		var pa := exit_of(rooms[a], 1)
		var pb := exit_of(rooms[b], -1)
		var run := pb.x - pa.x
		var rise := absi(pb.y - pa.y)
		if run >= LEAST_RUN and run <= TUNNEL_REACH and rise <= run - FLAT * 2:
			var link := {"a": a, "b": b, "pa": pa, "pb": pb, "slope": STEEP, "air": _roll_air(rng)}
			if _lay(link, rng):
				rooms[a]["tunnel_1"] = true
				rooms[b]["tunnel_-1"] = true
				return true
	var high := one if rooms[one]["cy"] < rooms[other]["cy"] else other
	var low := other if high == one else one
	if _try_floor_ramp(high, low, rng, STEEP):
		return true
	# no walk-up slope fits: wind down to it by way of a landing, or go by rough stairs
	if rng.randf() < 0.5:
		return _try_switchback(high, low, rng) or _try_floor_ramp(high, low, rng, STAIR)
	return _try_floor_ramp(high, low, rng, STAIR) or _try_switchback(high, low, rng)


## Out of the floor of the higher cave and down into an end of the lower, at so many columns a row.
func _try_floor_ramp(high: int, low: int, rng: RandomNumberGenerator, slope: float) -> bool:
	for side: int in [1, -1]:
		if rooms[high].has("floor_%d" % side) or rooms[low].has("tunnel_%d" % -side):
			continue
		var end := exit_of(rooms[low], -side)
		# where in the floor a ramp may start and still meet that end at no steeper than its slope,
		# counted toward the side it goes
		var away: int = (end.x - rooms[high]["cx"]) * side
		var least := maxi(MOUTH_OFF, away - TUNNEL_REACH)
		var most := mini(rooms[high]["hw"] - MOUTH_IN,
			away - ceili((end.y - rooms[high]["cy"]) * slope) - 2)
		if least > most:
			continue
		for attempt in 12:
			var x: int = rooms[high]["cx"] + side * rng.randi_range(least, most)
			var from := Vector2i(x, rooms[high]["cy"])
			if _near_mouth(high, x) or not _walkable_ramp(from, end, side, slope):
				continue
			var link := {"a": high, "b": low, "pa": from, "pb": end, "slope": slope, "inside_a": true,
				"air": _roll_air(rng)}
			if slope < STEEP:
				link["steps"] = true
				link["air"] = STAIR_AIR
			if _lay(link, rng):
				rooms[high]["mouths"].append(x)
				rooms[high]["floor_%d" % side] = true
				rooms[low]["tunnel_%d" % -side] = true
				return true
	return false


## Two ramps with a small landing cave between them: down toward one side, and back the other way.
func _try_switchback(high: int, low: int, rng: RandomNumberGenerator) -> bool:
	var dy: int = rooms[low]["cy"] - rooms[high]["cy"]
	if dy < LEAST_DROP * 2 or rooms[high]["hw"] < MOUTH_OFF + MOUTH_IN:
		return false
	for side: int in [1, -1]:
		if rooms[high].has("floor_%d" % side) or rooms[low].has("tunnel_%d" % side):
			continue
		var most: int = rooms[high]["hw"] - MOUTH_IN
		for attempt in 12:
			var out := side * rng.randi_range(MOUTH_OFF, most)
			var mouth := Vector2i(rooms[high]["cx"] + out, rooms[high]["cy"])
			var first := rng.randi_range(LEAST_DROP, dy - LEAST_DROP)
			var foot := mouth + Vector2i(side * rng.randi_range(first + 2, first + 24), first)
			var landing := {"cx": foot.x + side * LANDING_HW, "cy": foot.y, "hw": LANDING_HW,
				"air": 10, "mouths": [],
				"role": "vault"}
			# (it goes back the other way, so it leaves the floor on that side of the middle)
			var back := Vector2i(landing["cx"] - side * rng.randi_range(MOUTH_OFF, LANDING_HW - MOUTH_IN),
					foot.y)
			var end := exit_of(rooms[low], side)
			if (_near_mouth(high, mouth.x) or not _walkable_ramp(back, end, -side) or not _fits(landing)
					or _blocked(_box_poly(_cave_box(landing)))):
				continue
			var made := _add_room(landing)
			var air := _roll_air(rng)
			if _lay({"a": high, "b": made, "pa": mouth, "pb": foot, "slope": STEEP, "inside_a": true,
					"air": air}, rng):
				if _lay({"a": made, "b": low, "pa": back, "pb": end, "slope": STEEP, "inside_a": true,
						"air": air}, rng):
					rooms[high]["mouths"].append(mouth.x)
					rooms[high]["floor_%d" % side] = true
					rooms[made]["mouths"].append(back.x)
					rooms[low]["tunnel_%d" % side] = true
					return true
				links.pop_back()
				_bands.pop_back()
			rooms.pop_back()
	return false


func _near_mouth(id: int, x: int) -> bool:
	for mouth: int in rooms[id]["mouths"]:
		if absi(mouth - x) < MOUTH_APART:
			return true
	return false


## True when a cave's space is already taken by another, or by a tunnel.
func _blocked(shape: PackedVector2Array) -> bool:
	for room in rooms:
		if (not room.has("surface")
				and not Geometry2D.intersect_polygons(_box_poly(_cave_box(room)), shape).is_empty()):
			return true
	for taken in _bands:
		if not Geometry2D.intersect_polygons(taken, shape).is_empty():
			return true
	return false


## Some tunnels are low, only just clearing a wizard's head, and some are tall.
static func _roll_air(rng: RandomNumberGenerator) -> int:
	var roll := rng.randf()
	return PASSAGE_AIR[0] if roll < 0.3 else (PASSAGE_AIR[1] if roll < 0.75 else PASSAGE_AIR[2])


## Records a tunnel if its way is clear: under the ground, past every other cave, and not through
## another tunnel.
## Lays a tunnel with a landing partway down it where there is room for one, or else straight.
func _lay(link: Dictionary, rng: RandomNumberGenerator) -> bool:
	if not link.has("steps"):
		var bent := _with_landing(floor_line(link), rng)
		if not bent.is_empty():
			link["line"] = bent
			if _lay_shape(link):
				return true
			link.erase("line")
	return _lay_shape(link)


## The line with its steepest stretch broken by a level one, spending columns it had to spare.
static func _with_landing(line: PackedVector2Array,
		rng: RandomNumberGenerator) -> PackedVector2Array:
	var from := line[0]
	var to := line[line.size() - 1]
	var way := signf(to.x - from.x)
	var rise := to.y - from.y
	var spare := int(absf(to.x - from.x) - absf(rise)) - FLAT * 2
	if spare < 4 or absf(rise) < 8.0:
		return PackedVector2Array()
	var lead := FLAT if line[1].y == from.y else 0  # (an end tunnel leaves its cave level)
	# a ramp out of a floor has the lid that carries the floor over it: the landing lies deep enough
	# under that for a wizard to stand on
	var least := 3 if lead > 0 else WorldBuilder.LID_ROWS + WorldBuilder.HEADROOM
	var most := int(absf(rise)) - 4
	if most < least:
		return PackedVector2Array()
	var level := rng.randi_range(4, mini(spare, 22))
	var first := signf(rise) * rng.randi_range(least, most)
	var top := from + Vector2(way * lead, 0.0)
	var one := top + Vector2(way * absf(first), first)
	var two := one + Vector2(way * level, 0.0)
	var foot := two + Vector2(way * absf(rise - first), rise - first)
	var out := PackedVector2Array([from])
	if lead > 0:
		out.append(top)
	out.append_array(PackedVector2Array([one, two, foot, to]))
	return out


func _lay_shape(link: Dictionary) -> bool:
	if not _under_surface(link):
		return false
	var band := _band(link)
	for room in rooms:
		if (not room.has("surface") and room["id"] != link["a"] and room["id"] != link["b"]
				and not Geometry2D.intersect_polygons(_box_poly(_cave_box(room)), band).is_empty()):
			return false
	for i in links.size():
		for crossing: PackedVector2Array in Geometry2D.intersect_polygons(_bands[i], band):
			# two tunnels of one cave may meet inside it, which is open air anyway
			if not _inside_shared_cave(crossing, link, links[i]):
				return false
	_bands.append(band)
	links.append(link)
	return true


func _inside_shared_cave(area: PackedVector2Array, one: Dictionary, other: Dictionary) -> bool:
	for id: int in [one["a"], one["b"]]:
		if id != 0 and (id == other["a"] or id == other["b"]):
			var box := Rect2(_cave_box(rooms[id])).grow(3.0)
			var within := true
			for point in area:
				within = within and box.has_point(point)
			if within:
				return true
	return false


## The line along a tunnel's floor, as WorldBuilder cuts it.
static func floor_line(link: Dictionary) -> PackedVector2Array:
	if link.has("line"):
		return link["line"].duplicate()
	var a := Vector2(link["pa"])
	var b := Vector2(link["pb"])
	var way := signf(b.x - a.x)
	if link.has("inside_a"):
		var across := ceilf(absf(b.y - a.y) * float(link["slope"]))
		return PackedVector2Array([a, Vector2(a.x + way * across, b.y), b])
	return PackedVector2Array([a, a + Vector2(way * FLAT, 0.0), b - Vector2(way * FLAT, 0.0), b])


## The rock a tunnel takes: its air, and a little under its floor.
static func _band(link: Dictionary) -> PackedVector2Array:
	var line := floor_line(link)
	if line[0].x > line[line.size() - 1].x:
		line.reverse()
	var roof := float(maxi(int(link["air"]) + 2, 11))  # (the chambers cut in it stand this high)
	var out := PackedVector2Array()
	for point in line:
		out.append(point + Vector2(0.0, -roof))
	line.reverse()
	for point in line:
		out.append(point + Vector2(0.0, 2.0))
	return out


## The rock a cave takes, as far as a tunnel passing by is concerned.
static func _cave_box(spec: Dictionary) -> Rect2i:
	return Rect2i(spec["cx"] - spec["hw"] - 2, spec["cy"] - spec["air"] - 2, spec["hw"] * 2 + 5,
		spec["air"] + 6)


static func _box_poly(r: Rect2i) -> PackedVector2Array:
	var p := Vector2(r.position)
	var e := Vector2(r.end)
	return PackedVector2Array([p, Vector2(e.x, p.y), e, Vector2(p.x, e.y)])


## Takes out the caves no way was found to, and numbers the rest again. Returns how many went.
func _drop_unreached() -> int:
	var reached := {0: true}
	var queue: Array[int] = [0]
	while not queue.is_empty():
		for next in neighbors(queue.pop_back()):
			if not reached.has(next):
				reached[next] = true
				queue.append(next)
	var renumbered := {}
	var kept: Array[Dictionary] = []
	for room in rooms:
		if reached.has(room["id"]):
			renumbered[room["id"]] = kept.size()
			kept.append(room)
	var left_out := rooms.size() - kept.size()
	var ways: Array[Dictionary] = []
	for link in links:
		if renumbered.has(link["a"]):
			link["a"] = renumbered[link["a"]]
			link["b"] = renumbered[link["b"]]
			ways.append(link)
	for i in kept.size():
		kept[i]["id"] = i
	rooms = kept
	links = ways
	return left_out


func neighbors(id: int) -> Array[int]:
	var out: Array[int] = []
	for link in links:
		if link["a"] == id:
			out.append(link["b"])
		elif link["b"] == id:
			out.append(link["a"])
	return out


func linked(a: int, b: int) -> bool:
	return neighbors(a).has(b)


## Where a tunnel leaves a hall: the middle of its side, at floor level.
static func exit_of(room: Dictionary, side: int) -> Vector2i:
	return Vector2i(room["cx"] + side * room["hw"], room["cy"])


## True when a tunnel keeps rock over its head along its way, not counting the trench at a mouth on
## the surface, which is open to the sky.
func _under_surface(link: Dictionary) -> bool:
	var line := floor_line(link)
	var trench: float = link["pa"].x if link["a"] == 0 else -1000.0
	for i in line.size() - 1:
		var from := line[i]
		var to := line[i + 1]
		for k in int(absf(to.x - from.x)) + 1:
			var at := from.lerp(to, k / maxf(absf(to.x - from.x), 1.0))
			# (the trench runs until the ramp is well below the ground)
			if absf(at.x - trench) < float(link["air"]) + 8.0:
				continue
			if at.y - float(link["air"]) - 1.0 < surface["floor"][clampi(int(at.x), 0, size.x - 1)]:
				return false
	return true


## True when a mouth on the surface at a column has room to slope away from every other level
## stretch of ground: the start,
## the castle, the pools and the other mouths.
func _clear_ground(x: int) -> bool:
	var floor_row: PackedInt32Array = surface["floor"]
	var level := floor_row[x]
	var spots: Array = ([[size.x / 2 - SurfaceGen.START_FLAT, size.x / 2 + SurfaceGen.START_FLAT,
		SurfaceGen.BASE_ROW]])
	for castle: int in surface["castles"]:
		spots.append([castle - 3, castle + SurfaceGen.CASTLE_WIDTH + 3, SurfaceGen.BASE_ROW])
	for pond in surface["ponds"]:
		spots.append([pond["a"] - SurfaceGen.POOL_PAD, pond["b"] + SurfaceGen.POOL_PAD, pond["surface"]])
	for other in rooms[0]["mouths"]:
		spots.append([other - 16, other + 16, floor_row[other]])
	for spot in spots:
		var distance := maxi(spot[0] - (x + 16), (x - 16) - spot[1])
		if distance < 0 or absi(spot[2] - level) + 1 > distance:
			return false
	return true


## True when a cave in this spot would stay under the ground and inside the world.
func _fits(spec: Dictionary) -> bool:
	var box := _hall_box(spec)
	if box.position.x < 3 or box.end.x > size.x - 3 or box.end.y > size.y - 3:
		return false
	var lowest := 0
	for c in range(box.position.x, box.end.x):
		lowest = maxi(lowest, surface["floor"][c])
	return box.position.y >= lowest + COVER


static func _hall_box(spec: Dictionary) -> Rect2i:
	return (Rect2i(spec["cx"] - spec["hw"] - 3, spec["cy"] - spec["air"] - 5, spec["hw"] * 2 + 7,
		spec["air"] + 5 + 10))


func _add_room(spec: Dictionary) -> int:
	var id := rooms.size()
	var room := spec.duplicate()
	room.merge({"id": id, "kind": "area", "depth": 0, "zone": 0,
		"role": "cavern", "mouths": []}, false)
	rooms.append(room)
	return id


## Where the players are set down: the ways down nearest to evenly spaced columns along the surface,
## one to a player.
func _pick_spawns() -> void:
	var mouths: Array = rooms[0]["mouths"].duplicate()
	for k in PLAYERS:
		if mouths.is_empty():
			break
		var wanted := size.x * (k + 0.5) / PLAYERS
		var best: int = mouths[0]
		for x: int in mouths:
			if absf(x - wanted) < absf(best - wanted):
				best = x
		mouths.erase(best)
		for link in links:
			if link["a"] == 0 and link["pa"].x == best:
				spawns.append({"x": best, "room": link["b"], "side": signi(link["pb"].x - link["pa"].x)})
	# a small world has too few ways down: the rest start on open ground, as far from the others as it
	# goes
	while spawns.size() < PLAYERS and size.x < FULL.x:
		var column := _open_ground_far_from_spawns()
		if column < 0:
			break
		spawns.append({"x": column, "room": 0, "side": 0})


## The column of open surface (clear of the pools, the castle and the ways down) farthest from every
## starting place so far, or -1.
func _open_ground_far_from_spawns() -> int:
	var best := -1
	var best_gap := -1
	for column in range(SurfaceGen.MARGIN + 20, size.x - SurfaceGen.MARGIN - 20, 4):
		var clear := true
		for castle: int in surface["castles"]:
			clear = clear and (column < castle - 8 or column > castle + SurfaceGen.CASTLE_WIDTH + 8)
		for pond: Dictionary in surface["ponds"]:
			clear = clear and (column < pond["a"] - 6 or column > pond["b"] + 6)
		for mouth: int in rooms[0]["mouths"]:
			clear = clear and absi(column - mouth) > 12
		if not clear:
			continue
		var gap := 1 << 20
		for spawn in spawns:
			gap = mini(gap, absi(column - spawn["x"]))
		if gap > best_gap:
			best_gap = gap
			best = column
	return best


## Works out how many passages each room is from the start, and marks the start, the dead ends
## (branches) and the farthest
## room.
func _classify(rng: RandomNumberGenerator) -> void:
	start = 0
	var depth := {0: 0}
	var queue: Array[int] = [0]
	while not queue.is_empty():
		var at: int = queue.pop_front()
		for next in neighbors(at):
			if not depth.has(next):
				depth[next] = depth[at] + 1
				queue.append(next)
	var farthest := 0
	for id in depth:
		farthest = maxi(farthest, depth[id])
	var far: Array[int] = []
	for id in depth:
		if depth[id] == farthest:
			far.append(id)
	deepest = far[rng.randi() % far.size()]
	for room in rooms:
		room["depth"] = depth.get(room["id"], 0)
		room["zone"] = mini(2, room["depth"] * 3 / (farthest + 1))
		if neighbors(room["id"]).size() == 1:
			room["kind"] = "branch"
	rooms[start]["kind"] = "start"
