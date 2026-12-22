class_name WorldBuilder
extends RefCounted

## Turns a WorldGraph into tiles. The whole world starts as solid rock and the passages are cut out
## of it.
##
## A hall is a cave chamber: a domed ceiling over a floor that rolls in hills and valleys, with now
## and then a plateau, a
## basin holding a lake, a pool of lava or nothing, and rock formations to climb. The first hall is
## the surface: open sky over
## rolling ground, with a ruined castle on it. A tunnel joins two halls on a slope a walker can
## climb (at most 45 degrees),
## with wiggles and wider chambers along the way; steep ones lead down from the surface. There is
## nothing floating: everything
## stands on the ground or hangs from rock.
## The tiles are blocky, but the terrain turns their edges into smooth slopes (see Terrain), and a
## flood fill (see
## `reachable`) confirms every hall can be reached on foot. Nothing here uses randomness except the
## rng it is given.

# rows between the steps of a rock formation, so a jump from a slope still reaches
const FORMATION_STEP := 2
# rows of rock between the great cavern and the sky above it: thin enough to dig through
const ROOF_THICK := 2
# rows of air over the ground of the underground world, before its roof of rock
const ROOF_AIR := 28
const EXIT_FLAT := 10       # columns of flat floor inside a hall at a tunnel mouth
const LID_SPAN := 16        # columns of flat floor past a ramp that starts in the middle of a floor
# columns of that ramp that are open pit: the floor above carries on past it, a jump across
const LID_GAP := 7
const LID_ROWS := 3         # how thick the lid of rock over the ramp is
const PASSAGE_HEIGHT := 6   # rows of air in a tunnel, at the least
const BASIN_CHANCE := 0.5
const MIN_AIR := 9          # rows of air kept above the floor in the body of a hall

## Standing needs this many clear rows (the wizard is about 2.4 tiles tall).
const HEADROOM := 3
const JUMP_ROWS := 3
const JUMP_COLS := 4
# how far a jump at (nearly) the same height reaches: a ramp's pit is jumped across
const JUMP_FAR := 9

## The gates that are crossed rather than cleared: a spell lets a wizard past, and the gate is as it
## was behind them.
const CROSSINGS := ["chasm", "flood", "piranhas", "sentinel", "wall", "gas"]
const ATTEMPTS := 8  # worlds tried before an unsound one is accepted anyway


## Returns {"cells": a TileGrid, "size": Vector2i in tiles, "markers": {room id: Vector2i tile to
## stand on},
## "start": Vector2i, "ponds": [{"a", "b": first and last column, "surface": row, "depth": rows,
## "lava": bool}],
## "hazards": {Vector2i: true} for tiles inside lava, "shafts": [{"upper", "lower", "x", "width",
## "style", "platforms"}]}.
static func build(graph: WorldGraph, rng: RandomNumberGenerator) -> Dictionary:
	var size := graph.size
	var cells := TileGrid.new(size, ArenaGen.GROUND)
	var laid := _plan_halls(graph)
	var plans: Dictionary = laid["plans"]
	var tunnels: Array = laid["tunnels"]
	var ponds := []
	var hazards := {}
	var profiles := {}
	var castles: Array = graph.surface["castles"]
	# level ground to start on
	plans[0]["pins"].append(Vector3i(graph.rooms[0]["cx"] - SurfaceGen.START_FLAT,
		graph.rooms[0]["cx"] + SurfaceGen.START_FLAT, graph.rooms[0]["cx"]))
	for room in graph.rooms:
		profiles[room["id"]] = _surface_profile(graph,
			plans[0]) if room.has("surface") else _profile(plans[room["id"]], rng)
	_carve_halls(cells, graph, profiles, ponds, hazards)
	# the jungle's thickets are jumped, not waded: the wizards' ways do not go through them
	for thicket: Dictionary in graph.surface["thorns"]:
		for c in range(thicket["a"], thicket["b"] + 1):
			hazards[Vector2i(c, profiles[0]["floor"][c - profiles[0]["xl"]] - 1)] = true
	var carved := []
	for tunnel in tunnels:
		carved.append(_carve_tunnel(cells, tunnel["from"], tunnel["to"], tunnel["slope"],
			tunnel["surface_x"], rng,
			tunnel["gate"] in ["chasm", "flood", "brambles", "dark", "gas", "piranhas"]))
	var markers := {}
	for room in graph.rooms:
		markers[room["id"]] = _marker(profiles[room["id"]], plans[room["id"]])
		if not room.has("surface"):
			# keep the marker clear
			plans[room["id"]]["pins"].append(Vector2i(markers[room["id"]].x - 3, markers[room["id"]].x + 3))
			_formations(cells, profiles[room["id"]], plans[room["id"]], rng)
	for k in tunnels.size():
		if tunnels[k]["lid"]:
			_lid(cells, tunnels[k], carved[k])
	var spawns: Array[Vector2i] = []
	var sky_floor: PackedInt32Array = profiles[0]["floor"]
	for spawn in graph.spawns:
		# on the flat ground behind the way down, not in its trench
		var x: int = spawn["x"] - spawn["side"] * 5
		spawns.append(Vector2i(x, sky_floor[x - profiles[0]["xl"]] - 1))
	# in a world of great trees they may start on the branches as well as on the ground
	var trees: Array = graph.surface.get("trees", [])
	if not trees.is_empty():
		var floors: PackedInt32Array = graph.surface["floor"]
		var ground: Array[int] = []
		ground.assign(JungleTree.ground_columns(trees, floors.size()).filter(
			func(column: int) -> bool: return not Pages.in_the_way(graph, column)))
		graph.surface["wizard_spots"] = JungleTree.starts(trees, floors, WorldGraph.PLAYERS, ground)
		spawns.assign(graph.surface["wizard_spots"].keys())
	var built := _raise_castles(cells, graph, castles, markers)
	var hall: Array = built["hall"]
	var planks: Array = built["planks"]
	# What bars each gated tunnel is made in it: a lava chasm, a stretch of thorns or a sheer wall.
	var gates := []
	for k in tunnels.size():
		if tunnels[k]["lock"] >= 0:
			var gate := GateBuilder.make_gate(cells, tunnels[k], carved[k], ponds, hazards, profiles[0])
			gate["lock"] = tunnels[k]["lock"]
			gates.append(gate)
	return {"cells": cells, "size": size, "markers": markers, "start": markers[graph.start],
		"ponds": ponds,
			"hazards": hazards, "castle": castles[0] if not castles.is_empty() else -1, "castles": castles,
				"roofed": graph.surface["roofed"], "hall": hall, "planks": planks, "profiles": profiles,
				"sky": {"xl": profiles[0]["xl"], "floor": profiles[0]["floor"],
				"roof_top": _roof_top(profiles[0])},
			"surface": graph.surface, "gates": gates, "spawns": spawns}


## What each hall wants of the ground (its plan: the stretches kept level, the pits, the shafts, the
## sides a tunnel leaves by) and the tunnels between them, from the graph.
## Returns {"plans": {room id: plan}, "tunnels": [...]}.
static func _plan_halls(graph: WorldGraph) -> Dictionary:
	var plans := {}
	for room in graph.rooms:
		plans[room["id"]] = {"room": room, "pins": [], "pits": [], "shafts": [], "left": false,
			"right": false}
	var tunnels := []
	for link in graph.links:
		var inside_x := -1  # the column of a mouth in the middle of a floor, where the ramp drops at once
		if link.get("inside_a", false):
			inside_x = link["pa"].x
		elif link.get("inside_b", false):
			inside_x = link["pb"].x
		tunnels.append({"from": link["pa"], "to": link["pb"], "slope": link["slope"],
			"surface_x": inside_x, "lock": link["lock"], "inward": link.get("inward", 1),
				"lid": inside_x >= 0, "row": link["pa"].y if link.get("inside_a", false) else link["pb"].y,
				"gate": graph.locks[link["lock"]]["gate"] if link["lock"] >= 0 else ""})
		for end in [[link["a"], link["pa"], link.get("inside_a", false)],
			[link["b"], link["pb"], link.get("inside_b", false)]]:
			var room: Dictionary = graph.rooms[end[0]]
			var mouth: Vector2i = end[1]
			if end[2]:
				# A mouth in the middle of a floor: level ground behind it and under the lid that carries the
				# floor over the ramp.
				var way: int = signi(link["pb"].x - link["pa"].x) * (1 if end[0] == link["a"] else -1)
				plans[room["id"]]["pins"].append(Vector3i(mouth.x - EXIT_FLAT, mouth.x + LID_SPAN,
					mouth.x) if way > 0 else Vector3i(mouth.x - LID_SPAN, mouth.x + EXIT_FLAT, mouth.x))
				plans[room["id"]]["pits"].append(Vector2i(mouth.x,
					mouth.x + LID_GAP * way) if way > 0 else Vector2i(mouth.x + LID_GAP * way, mouth.x))
			elif room.has("surface"):
				plans[room["id"]]["pins"].append(Vector3i(mouth.x - EXIT_FLAT, mouth.x + EXIT_FLAT, mouth.x))
			elif mouth.x > room["cx"]:
				plans[room["id"]]["right"] = true
				plans[room["id"]]["pins"].append(Vector2i(mouth.x - EXIT_FLAT, mouth.x))
			else:
				plans[room["id"]]["left"] = true
				plans[room["id"]]["pins"].append(Vector2i(mouth.x, mouth.x + EXIT_FLAT))
	return {"plans": plans, "tunnels": tunnels}


## Cuts every hall out of the rock, with the open sky over a cavern's roof, and gathers their pools
## (and the tiles of lava) into `ponds` and `hazards`.
static func _carve_halls(cells: TileGrid, graph: WorldGraph, profiles: Dictionary, ponds: Array,
	hazards: Dictionary) -> void:
	for room in graph.rooms:
		_carve_hall(cells, profiles[room["id"]])
		# over the roof of the cavern lies open sky, for a wizard to see and to dig out to
		if room.has("surface") and graph.surface["roofed"]:
			for i in profiles[room["id"]]["floor"].size():
				for r in range(0, profiles[room["id"]]["ceiling"][i] - ROOF_THICK):
					cells.erase(Vector2i(profiles[room["id"]]["xl"] + i, r))
		for pond in profiles[room["id"]]["ponds"]:
			ponds.append(pond)
			# a lake of the surface has its islands in the ground itself
			if pond["lava"] and not pond.get("islands", false):
				_stepping_stones(cells, pond)
				for c in range(pond["a"], pond["b"] + 1):
					for r in range(pond["surface"], pond["surface"] + pond["depth"] + 1):
						hazards[Vector2i(c, r)] = true


## The castles of the castle world, side by side, and the wall at either end of the row. The surface
## hall's marker moves to stand in the first castle.
## Returns {"hall": ..., "planks": ...}: the church halls and the swinging stairs.
static func _raise_castles(cells: TileGrid, graph: WorldGraph, castles: Array,
	markers: Dictionary) -> Dictionary:
	var hall: Array = []
	var planks: Array = []
	for k in castles.size():
		var castle := CastleBuilder.new(cells, graph.rooms[0]["cy"], castles[k]).build(k > 0,
			k < castles.size() - 1)
		hall.append_array(castle["hall"])
		planks.append_array(castle["planks"])
	# the surface hall's marker stands on the first castle's ground floor, in the first room, clear of
	# its stairwell
	if not castles.is_empty():
		markers[graph.rooms[0]["id"]] = Vector2i(castles[0] + SurfaceGen.CASTLE_START_WEST,
			graph.rooms[0]["cy"] - 1)
	# what is left over at either end of the row is wall, as tall as the towers
	if not castles.is_empty():
		var ground: int = graph.rooms[0]["cy"]
		for c in range(0, castles[0]) + range(castles[castles.size() - 1] + CastleBuilder.WIDTH,
			graph.surface["floor"].size()):
			# with merlons, as the towers have
			for h in CastleBuilder.TOWER + (2 if (c / 2) % 2 == 0 else 0):
				cells.put(Vector2i(c, ground - 1 - h), ArenaGen.STONE)
	return {"hall": hall, "planks": planks}


## The first row of the roof of the great cavern in each column (the ground of the world above it),
## or none where the world has no roof.
static func _roof_top(profile: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	var ceiling: PackedInt32Array = profile["ceiling"]
	for i in ceiling.size():
		out.append(ceiling[i] - ROOF_THICK if ceiling[i] > 0 else profile["floor"][i])
	return out


## The ground of the surface: the biomes' heights, made level round every mouth, with the pools dug
## into it.
static func _surface_profile(graph: WorldGraph, plan: Dictionary) -> Dictionary:
	var room: Dictionary = plan["room"]
	var xl: int = room["cx"] - room["hw"]
	var n: int = room["hw"] * 2 + 1
	var floor_row := PackedInt32Array()
	floor_row.resize(n)
	var pinned := PackedByteArray()
	pinned.resize(n)
	for i in n:
		floor_row[i] = graph.surface["floor"][xl + i]
	for pond in graph.surface["ponds"]:
		for c in range(pond["a"] - SurfaceGen.POOL_PAD, pond["b"] + SurfaceGen.POOL_PAD + 1):
			pinned[c - xl] = 1
	for castle_x: int in graph.surface["castles"]:
		for c in range(maxi(castle_x - 3, xl), mini(castle_x + CastleBuilder.WIDTH + 4, xl + n)):
			pinned[c - xl] = 1
	for pin: Vector3i in plan["pins"]:
		# a mouth is level for a stretch, at the height of the mouth itself
		var level := floor_row[pin.z - xl]
		for c in range(pin.x, pin.y + 1):
			floor_row[c - xl] = level
			pinned[c - xl] = 1
	SurfaceGen._relax(floor_row, pinned, graph.surface["limits"], xl)
	var ceiling := PackedInt32Array()
	ceiling.resize(n)
	ceiling.fill(0)
	# a roof of rock over the whole of it: the surface is a great cavern, and no sky shows
	if graph.surface["roofed"]:
		for i in n:
			ceiling[i] = floor_row[i] - ROOF_AIR - roundi(5.0 * sin((xl + i) / 17.0))
	return {"xl": xl, "floor": floor_row, "ceiling": ceiling, "ponds": graph.surface["ponds"],
		"cy": room["cy"]}


## The floor over the start of a ramp that begins in the middle of a floor: after the open pit at
## its mouth, a lid of rock
## holds the floor up across, so the floor carries on over the ramp and a walker just jumps the pit.
static func _lid(cells: TileGrid, tunnel: Dictionary, _carved: Dictionary) -> void:
	var mouth_x: int = tunnel["surface_x"]
	var way: int = 1 if tunnel["to"].x > tunnel["from"].x else -1
	if mouth_x != tunnel["from"].x:
		way = -way  # the interior mouth is the `to` end, so the ramp runs the other way
	var row: int = tunnel["row"]
	for k in range(LID_GAP, LID_SPAN):
		for r in range(row, row + LID_ROWS):
			cells.put(Vector2i(mouth_x + way * k, r), ArenaGen.GROUND)


## A hall's floor and ceiling: a first solid row for each column from its left end to its right, and
## the basins in it.
static func _profile(plan: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var room: Dictionary = plan["room"]
	var cx: int = room["cx"]
	var hw: int = room["hw"]
	var cy: int = room["cy"]
	var xl := cx - hw
	var n := hw * 2 + 1
	var pinned := PackedByteArray()
	pinned.resize(n)
	for pin in plan["pins"]:
		for c in range(maxi(pin.x, xl), mini(pin.y, xl + n - 1) + 1):
			pinned[c - xl] = 1
	var floor_row := PackedInt32Array()
	floor_row.resize(n)
	floor_row.fill(cy)
	var ponds := []
	# The dome over the hall: how much air there is at the middle of each column before the floor rises
	# into it.
	var dome := _dome_over(plan, room, n, hw)
	_dig_basin(room, xl, n, cy, pinned, floor_row, ponds, rng)
	_roll_ground(floor_row, pinned, cy, n, rng)
	_raise_mesa(room, floor_row, pinned, dome, cy, hw, n, rng)
	# Hills and mesas stay under the dome: where the dome is low the floor stays down.
	for i in n:
		floor_row[i] = maxi(floor_row[i], cy - maxi(0, int(dome[i]) - MIN_AIR - 1))
	_relax(floor_row, pinned)
	var ceiling := _ceiling_over(plan, room, dome, floor_row, cy, xl, n, hw, rng)
	return {"xl": xl, "floor": floor_row, "ceiling": ceiling, "ponds": ponds, "cy": cy}


## The dome over a hall: how much air there is at the middle of each column before the floor rises
## into it.
static func _dome_over(plan: Dictionary, room: Dictionary, n: int, hw: int) -> PackedFloat32Array:
	var dome := PackedFloat32Array()
	dome.resize(n)
	for i in n:
		var t := absf(float(i - hw)) / hw
		dome[i] = room["air"] * sqrt(maxf(0.0, 1.0 - t * t))
		if room.has("surface"):
			dome[i] = room["air"]  # open sky: no dome
		elif (plan["right"] and i > hw and t > 0.7) or (plan["left"] and i < hw and t > 0.7):
			dome[i] = maxf(dome[i], PASSAGE_HEIGHT + 0.5)  # the dome stays open where a tunnel leaves
	return dome


## One basin, now and then: a lake, lava, or a dry pit. It is added to `ponds` when it holds liquid.
static func _dig_basin(room: Dictionary, xl: int, n: int, cy: int, pinned: PackedByteArray,
	floor_row: PackedInt32Array, ponds: Array, rng: RandomNumberGenerator) -> void:
	if room["kind"] != "start" and rng.randf() < BASIN_CHANCE:
		var depth := rng.randi_range(3, 5)
		var bottom := rng.randi_range(2, 7)
		var width := bottom + depth * 2
		for attempt in 12:
			if xl + 8 > xl + n - width - 8:
				break
			var a := rng.randi_range(xl + 8, xl + n - width - 8)
			if _clear_of(pinned, xl, a - 4, a + width + 3):
				var zone: int = room["zone"]
				var roll := rng.randf()
				var water: float = [0.55, 0.35, 0.15][zone]
				var lava: float = [0.0, 0.35, 0.55][zone]
				var kind := "water" if roll < water else ("lava" if roll < water + lava else "pit")
				for c in range(a, a + width):
					floor_row[c - xl] = cy + mini(mini(c - a + 1, a + width - c), depth)
					pinned[c - xl] = 2
				if kind != "pit":
					ponds.append({"a": a, "b": a + width - 1, "surface": cy, "depth": depth,
						"lava": kind == "lava"})
				break


## Rolling ground: hills and valleys that fade to flat near anything that needs level floor.
static func _roll_ground(floor_row: PackedInt32Array, pinned: PackedByteArray, cy: int, n: int,
	rng: RandomNumberGenerator) -> void:
	var near := _distance_to_pinned(pinned)
	var amp1 := rng.randf_range(2.0, 6.0)
	var amp2 := rng.randf_range(0.5, 2.0)
	var period1 := rng.randf_range(26.0, 52.0)
	var period2 := rng.randf_range(11.0, 20.0)
	var phase1 := rng.randf() * TAU
	var phase2 := rng.randf() * TAU
	for i in n:
		if pinned[i] == 0:
			var fade := clampf(near[i] / 7.0, 0.0, 1.0)
			var wave := amp1 * sin(TAU * i / period1 + phase1) + amp2 * sin(TAU * i / period2 + phase2)
			floor_row[i] = cy + roundi(wave * fade)


## A mesa now and then: a slope up to a flat top and down again, in the middle where the dome is
## high.
static func _raise_mesa(room: Dictionary, floor_row: PackedInt32Array, pinned: PackedByteArray,
	dome: PackedFloat32Array, cy: int, hw: int, n: int, rng: RandomNumberGenerator) -> void:
	if rng.randf() < 0.4 and not room.has("surface"):
		var top_width := rng.randi_range(4, 10)
		var rise := rng.randi_range(4, 8)
		var length := top_width + rise * 4
		var first := rng.randi_range(hw / 2, maxi(hw / 2, n - hw / 2 - length))
		var free := first >= 2 and first + length < n - 2
		for i in range(first - 2, first + length + 2):
			free = free and i >= 0 and i < n and pinned[i] == 0
		if free:
			var worst := 999.0
			for k in length:
				worst = minf(worst, dome[first + k])
			rise = mini(rise, int(worst) - MIN_AIR - 2)
			if rise >= 3:
				for k in length:
					var up := mini(rise, mini(k + 1, length - k) / 2)
					floor_row[first + k] = mini(floor_row[first + k], cy - up)
					pinned[first + k] = 3


## The ceiling: a dome over the floor, with bulges, closed at a side that has no tunnel.
static func _ceiling_over(
	plan: Dictionary,
	room: Dictionary,
	dome: PackedFloat32Array,
	floor_row: PackedInt32Array,
	cy: int,
	xl: int,
	n: int,
	hw: int,
	rng: RandomNumberGenerator
) -> PackedInt32Array:
	var ceiling := PackedInt32Array()
	ceiling.resize(n)
	var bulges := []
	for i in rng.randi_range(2, 4):
		bulges.append([rng.randi_range(6, n - 7), rng.randi_range(2, 5), rng.randi_range(3, 7)])
	for i in n:
		var t := absf(float(i - hw)) / hw
		var height: float = dome[i]
		var lowest := 0.0  # the deepest bulge here; bulges do not add up, so none ever closes the hall
		for bulge in bulges:
			var off := absi(i - bulge[0])
			if off < bulge[2] and t < 0.6:  # never near the ends, where a tunnel may leave
				lowest = maxf(lowest, bulge[1] * (1.0 - float(off) / bulge[2]))
		height -= lowest
		var top := cy - roundi(height)
		var body := height >= MIN_AIR + 3
		ceiling[i] = mini(top, floor_row[i] - MIN_AIR) if body else mini(top, floor_row[i] - 1)
	for shaft in plan["shafts"]:
		for c in range(shaft["x"], shaft["x"] + shaft["width"]):
			ceiling[c - xl] = mini(ceiling[c - xl], cy - 8)
	if room.has("surface"):
		ceiling.fill(0)
	return ceiling


## How far each column is from one the profile keeps flat, in columns.
static func _distance_to_pinned(pinned: PackedByteArray) -> PackedFloat32Array:
	var n := pinned.size()
	var out := PackedFloat32Array()
	out.resize(n)
	var d := 999.0
	for i in n:
		d = 0.0 if pinned[i] != 0 else d + 1.0
		out[i] = d
	d = 999.0
	for i in range(n - 1, -1, -1):
		d = 0.0 if pinned[i] != 0 else d + 1.0
		out[i] = minf(out[i], d)
	return out


## Smooths a floor until neighboring columns differ by at most one row, leaving the pinned columns
## where they are.
static func _relax(floor_row: PackedInt32Array, pinned: PackedByteArray) -> void:
	for pass_number in 6:
		for i in range(1, floor_row.size()):
			if pinned[i] == 0 and absi(floor_row[i] - floor_row[i - 1]) > 1:
				floor_row[i] = floor_row[i - 1] + signi(floor_row[i] - floor_row[i - 1])
		for i in range(floor_row.size() - 2, -1, -1):
			if pinned[i] == 0 and absi(floor_row[i] - floor_row[i + 1]) > 1:
				floor_row[i] = floor_row[i + 1] + signi(floor_row[i] - floor_row[i + 1])


static func _clear_of(pinned: PackedByteArray, xl: int, from: int, to: int) -> bool:
	for c in range(from, to + 1):
		if c - xl < 0 or c - xl >= pinned.size() or pinned[c - xl] != 0:
			return false
	return true


static func _carve_hall(cells: TileGrid, profile: Dictionary) -> void:
	var xl: int = profile["xl"]
	for i in profile["floor"].size():
		for r in range(profile["ceiling"][i], profile["floor"][i]):
			cells.erase(Vector2i(xl + i, r))


## A tunnel between two mouths, a floor that climbs at no more than a row for every SLOPE columns, a
## ceiling a little over
## the wizard's head that rises and falls, and a few wider chambers on the way.
static func _carve_tunnel(cells: TileGrid, from: Vector2i, to: Vector2i, slope: float,
	surface_x: int, rng: RandomNumberGenerator, flat_gate := false) -> Dictionary:
	var a := from if from.x < to.x else to
	var b := to if from.x < to.x else from
	var run := b.x - a.x
	var dy := b.y - a.y
	var flat := 6
	var need := int(ceil(absf(dy) * slope))
	var ramp := maxi(need, mini(run - flat * 2, need + rng.randi_range(0, 10)))
	var ramp_start := flat + rng.randi_range(0, maxi(0, run - flat * 2 - ramp))
	if flat_gate:
		# a chasm needs a long level floor: the climb is done at one end and the rest lies flat
		ramp = need
		ramp_start = 0 if rng.randf() < 0.5 else run - ramp
	if surface_x >= 0:
		# a ramp from the middle of a floor drops at once, as steep as a walker can climb, so its pit
		# stays short
		ramp = need
		ramp_start = 0 if surface_x == a.x else run - ramp
	# a ramp under a lid is straight, so the lid and the floor keep their distance
	var wiggle_amp := rng.randf_range(0.0, 1.4) if surface_x < 0 and not flat_gate else 0.0
	var wiggle_period := rng.randf_range(9.0, 16.0)
	var wiggle_phase := rng.randf() * TAU
	var height := float(PASSAGE_HEIGHT) + 1.0
	var floors := PackedInt32Array()
	for k in range(run + 1):
		var progress := clampf(float(k - ramp_start) / maxf(ramp, 1), 0.0, 1.0)
		var level := a.y + roundi(dy * progress)
		var edge := clampf(minf(k, run - k) / 8.0, 0.0, 1.0)
		floors.append(level + roundi(wiggle_amp * edge * sin(TAU * k / wiggle_period + wiggle_phase)))
	var pinned := PackedByteArray()
	pinned.resize(floors.size())
	pinned[0] = 1
	pinned[floors.size() - 1] = 1
	floors[0] = a.y
	floors[floors.size() - 1] = b.y
	_relax(floors, pinned)
	for k in range(run + 1):
		height = clampf(height + rng.randf_range(-0.6, 0.6), PASSAGE_HEIGHT, PASSAGE_HEIGHT + 3.0)
		for r in range(floors[k] - roundi(height), floors[k]):
			cells.erase(Vector2i(a.x + k, r))
	# Wider chambers: a rounded space cut above the floor.
	for i in rng.randi_range(1, 3):
		var k := rng.randi_range(10, maxi(10, run - 10))
		var rx := rng.randi_range(4, 8)
		var ry := rng.randi_range(3, 5)
		for c in range(-rx, rx + 1):
			for r in range(-ry * 2, 0):
				if pow(float(c) / rx, 2.0) + pow(float(r + ry) / ry, 2.0) <= 1.0:
					cells.erase(Vector2i(a.x + k + c, floors[clampi(k + c, 0, run)] + r))
	return {"a": a, "floors": floors}


## Pillars of rock standing in a pool of lava, three wide with two-tile gaps, one tile above the
## floor at its edges.
static func _stepping_stones(cells: TileGrid, pond: Dictionary) -> void:
	var c: int = pond["a"]
	while c <= pond["b"]:
		for k in 3:
			if c + k <= pond["b"]:
				for r in range(pond["surface"] - 1, pond["surface"] + pond["depth"] + 1):
					cells.put(Vector2i(c + k, r), ArenaGen.GROUND)
		c += 5


## Stepped rock formations, a ziggurat standing on a hall's floor: steps of four columns, each
## FORMATION_STEP rows above the
## last up to a flat top and down again the same way, so a walker can climb over from either side.
## Kept off the mouths.
static func _formations(cells: TileGrid, profile: Dictionary, plan: Dictionary,
	rng: RandomNumberGenerator) -> void:
	var room: Dictionary = plan["room"]
	var tall: bool = room["air"] > 24
	var xl: int = profile["xl"]
	for i in rng.randi_range(1, 2) + (1 if tall else 0):
		var steps := rng.randi_range(2, 4 if tall else 3)  # how many steps up to the top
		var last_col: int = xl + room["hw"] * 2 - 10 - steps * 8
		if last_col < xl + 8:
			continue  # too small a hall for steps this long
		var col := rng.randi_range(xl + 8, last_col)
		var base: int = profile["floor"][col - xl]
		var placed: Array[Vector2i] = []
		var fits := true
		for k in steps * 2 - 1:
			var level := k + 1 if k < steps else steps * 2 - 1 - k
			var at := Vector2i(col + 4 * k, base - FORMATION_STEP * level)
			if not _open_above(cells, profile, plan, at, 4, base):
				fits = false
				break
			placed.append(at)
		if fits:
			for at in placed:
				for c in 4:
					for r in range(at.y, profile["floor"][at.x + c - xl]):
						cells.put(Vector2i(at.x + c, r), ArenaGen.GROUND)


## True when a pillar top of a width fits at a tile: the air above it and down to the floor beside
## it is clear, clear of the
## shafts and mouths, and the pillar stands on the floor.
static func _open_above(cells: TileGrid, profile: Dictionary, plan: Dictionary, at: Vector2i,
	width: int, base: int) -> bool:
	var xl: int = profile["xl"]
	for pin in plan["pins"]:
		if at.x + width > pin.x - 2 and at.x < pin.y + 2:
			return false
	for c in range(at.x - 1, at.x + width + 1):
		if c - xl < 0 or c - xl >= profile["floor"].size():
			return false
		if absi(profile["floor"][c - xl] - base) > 1:
			return false  # the ground here is not level with where the formation starts
		for r in range(at.y - 4, profile["floor"][c - xl]):
			if cells.has(Vector2i(c, r)):
				return false
	return true


## The tile a hall's marker stands on: the flat floor column nearest the middle that has headroom,
## clear of holes and basins.
static func _marker(profile: Dictionary, plan: Dictionary) -> Vector2i:
	var room: Dictionary = plan["room"]
	var xl: int = profile["xl"]
	# the open ground rolls: the marker is the level ground pinned at the middle (see the pins of the
	# surface room in build)
	if room.has("surface"):
		var middle: int = room["cx"]
		return Vector2i(middle, profile["floor"][middle - xl] - 1)
	var best := -1
	for i in profile["floor"].size():
		var c: int = xl + i
		if profile["floor"][i] != room["cy"] or profile["floor"][i] - profile["ceiling"][i] < MIN_AIR:
			continue
		var in_hole := false
		for shaft in plan["shafts"]:
			if c >= shaft["x"] - 2 and c < shaft["x"] + shaft["width"] + 2:
				in_hole = true
		for pit: Vector2i in plan["pits"]:
			in_hole = in_hole or (c >= pit.x - 2 and c <= pit.y + 2)  # not in the pit at a ramp's mouth
		if in_hole:
			continue
		if best < 0 or absi(c - room["cx"]) < absi(best - room["cx"]):
			best = c
	return Vector2i(best, room["cy"] - 1)


## True when a cell does not stop a body: it is air.
static func passable(cells: TileGrid, cell: Vector2i) -> bool:
	return not cells.has(cell)


static func clear(cells: TileGrid, c: int, r: int) -> bool:
	for k in HEADROOM:
		if not passable(cells, Vector2i(c, r - k)):
			return false
	return true


static func supported(cells: TileGrid, c: int, r: int) -> bool:
	return cells.has(Vector2i(c, r + 1))


static func standing(cells: TileGrid, c: int, r: int, hazards := {}) -> bool:
	return clear(cells, c, r) and supported(cells, c, r) and not hazards.has(Vector2i(c, r))


## What a crossing is called on a wizard's list of what it has given up, and in the ways about the
## world.
static func toll_key(gate: Dictionary) -> String:
	return "gate %s" % str(gate["outside"])


## The world as it is before any gate is opened, for a wizard to find its way about: {"cells": a
## TileGrid in which ice and walls are as solid as rock,
## "barred": the tiles no one stands in or walks through (lava, thorns, the stretch a trap covers),
## "tolls": with `crossings`, the tiles one
## stands on to cross each of those gates, by toll_key, "links": the ways up onto a wall and down
## from it}. Takes what build() returns. With `crossings` a pit is bridged and a sentinel's passage
## is
## open in the map, for a wizard to say which of them it can pass (see WorldNav.path); without it
## they bar the way.
static func shut(world: Dictionary, crossings := false) -> Dictionary:
	var cells: TileGrid = world["cells"].duplicate()
	var trees: Array = world["graph"].surface["trees"]
	var floors: PackedInt32Array = world["graph"].surface["floor"]
	_stone_in_the_trees(cells, trees, floors)
	var barred: Dictionary = world["hazards"].duplicate()
	var tolls := {}
	# {"key", "left", "right", "top_left", "top_right"}: where a wizard lifted over a wall goes up
	# from, and comes down to
	var links := []
	for gate in world["gates"]:
		if gate.get("open", false):
			continue  # a gate that has been cleared bars nothing
		if crossings and gate["kind"] in CROSSINGS:
			var tiles: Array[Vector2i] = []
			if gate["kind"] == "sentinel":
				tiles.assign(gate["blocks"])
			# the gas stays as it is, and what is left of it is walked through, holding the breath
			elif gate["kind"] == "gas":
				var per: int = gate.get("per", 0)
				var gone: Array = gate.get("gone", [])
				for k in gate["blocks"].size():
					if not (per > 0 and gone.size() > k / per and gone[k / per]):
						tiles.append(gate["blocks"][k])
			# the wall stands as rock, and the places to stand on top of it are the toll: a lift gets one up
			# there
			elif gate["kind"] == "wall":
				for cell: Vector2i in gate["blocks"]:
					cells.put(cell, ArenaGen.GROUND)
				for column: Dictionary in gate["columns"]:
					tiles.append(Vector2i(column["x"], column["top"] - 1))
				var first: Dictionary = gate["columns"][0]
				var last: Dictionary = gate["columns"][gate["columns"].size() - 1]
				links.append({"key": toll_key(gate), "left": Vector2i(first["x"] - 1, first["bottom"] - 1),
					"right": Vector2i(last["x"] + 1, last["bottom"] - 1), "top_left": tiles[0],
					"top_right": tiles[tiles.size() - 1]})
			else:
				for step: Dictionary in gate["solve"]:
					var rect: Rect2i = step["rect"]
					cells.fill_rect(rect, step["with"])
					for x in range(rect.position.x, rect.end.x):
						tiles.append(Vector2i(x, rect.position.y - 1))
			tolls[toll_key(gate)] = tiles
			continue
		# a gate of thorns or gas is cleared a piece at a time: this many columns each
		var per: int = gate.get("per", 0)
		var gone: Array = gate.get("gone", [])
		# only the strips bar the way: they are narrow, and a wizard jumps them
		if gate["kind"] == "dark":
			for strip: Dictionary in gate["strips"]:
				for k in strip["floors"].size():
					barred[Vector2i(strip["x"] + k, strip["floors"][k] - 1)] = true
			continue
		for part in 2:  # the thorns, then the rest of what bars the way
			var list: Array = gate["thorns"] if part == 0 else gate["blocks"]
			for k in list.size():
				if per > 0 and gone.size() > k / per and gone[k / per]:
					continue
				var cell: Vector2i = list[k]
				if part == 1 and (gate["kind"] == "ice" or gate["kind"] == "wall"):
					cells.put(cell, ArenaGen.GROUND)
				else:
					barred[cell] = true
	var climbs := _climbs_of(world, trees, floors)
	return {"cells": cells, "barred": barred, "tolls": tolls, "links": links, "climbs": climbs}


## For the map of the ways: every modular bough, canopy crown, and rope bridge is stone to stand
## on.
static func _stone_in_the_trees(cells: TileGrid, trees: Array, floors: PackedInt32Array) -> void:
	for cell: Vector2i in JungleTree.wood(trees, floors):
		cells.put(cell, ArenaGen.STONE)


## The moves that are not a walk or a jump: {"from", "to"}, up a vine from the ground under it to
## the ledge it hangs from, and between the landings of a swinging stair ("swing": true, made only
## when it has swung to them).
static func _climbs_of(world: Dictionary, trees: Array, floors: PackedInt32Array) -> Array:
	var climbs := []  # {"from", "to"}: up a vine, from the ground under it to the ledge it hangs from
	# a swinging stair is a move between its landings, made only when it has swung to them
	for plank: Dictionary in world["planks"]:
		for way: Dictionary in plank["ways"]:
			climbs.append({"from": way["from"], "to": way["to"], "swing": true})
			climbs.append({"from": way["to"], "to": way["from"], "swing": true})
	# up a vine: from the place under it to two columns along the bough it hangs from (two columns
	# across, which marks it as a vine)
	for tree: Dictionary in trees:
		var foot := Vector2i(tree["column"], floors[tree["column"]] - 1)
		for vine: Dictionary in tree["vines"]:
			var from: Vector2i = vine["from"]
			var to: Vector2i = vine["to"]
			climbs.append({"from": foot + Vector2i(from.x, -from.y), "to": foot + Vector2i(to.x, -to.y)})
	return climbs


## Every tile the wizard can stand on that can be reached from a starting tile by walking, stepping
## up one tile, falling
## and jumping up to JUMP_ROWS rows (see Walkways). Standing in lava does not count.
static func reachable(cells: TileGrid, start: Vector2i, bottom: int, hazards := {}) -> Dictionary:
	var ways := Walkways.new(cells, bottom, hazards)
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		for next in ways.moves(queue.pop_back()):
			if not seen.has(next):
				seen[next] = true
				queue.append(next)
	return seen


## A whole world for a surface biome: the graph of its halls, built into tiles, with "graph" added
## to what build() returns. A world is thrown
## away if it is not sound (see sound) and the next is built from the rng as it stands, so the same
## seed still gives the same world.
static func make(rng: RandomNumberGenerator, biome: String, caves: bool,
	world_size := WorldGraph.FULL) -> Dictionary:
	var built := {}
	for attempt in ATTEMPTS:
		var graph := WorldGraph.build(rng, biome, world_size) if caves else WorldGraph.build_open(rng,
			biome, world_size)
		built = build(graph, rng)
		built["graph"] = graph
		if sound(built, graph):
			break
	return built


## True when the tiles are what the graph says they are. The graph is made of halls joined by
## tunnels, but two tunnels can be cut through each
## other, and then two things go wrong that only the tiles show: a locked area can be walked into
## with every gate in place (there is a way round
## the gate), and a hall can be dropped into with no way back out (the wizards' map, which keeps
## only the ways one can return by, leaves it out).
static func sound(built: Dictionary, graph: WorldGraph) -> bool:
	var closed := shut(built)
	var seen := reachable(closed["cells"], built["start"], built["size"].y, closed["barred"])
	for lock in graph.locks:
		for id in lock["rooms"]:
			if seen.has(built["markers"][id]):
				return false
	var spawns: Array[Vector2i] = built["spawns"]
	var nav := WorldNav.new()
	# (with its vines, or one starting up a tree could not come back to where they stood)
	nav.build(closed["cells"], built["size"].y, closed["barred"], spawns[0], {}, [], closed["climbs"])
	for room in graph.rooms:
		if room["lock"] == -1 and not nav.can_stand(built["markers"][room["id"]]):
			return false
	return true
