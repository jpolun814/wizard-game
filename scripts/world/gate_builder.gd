## The gates at the mouths of tunnels that hold a trap: a lava chasm, a piranha pit, a wall,
## a flood, ice, dark, gas, thorns or a sentinel. Each one is dug into the floors the tunnel
## has, and says in the gate what it takes to get past it (`solve`).
class_name GateBuilder
extends RefCounted

const CHASM_WIDTH := 20     # columns of a lava chasm: further than a hasted jump reaches
# rows from the floor to the bottom of it, which is too deep to climb out of
const CHASM_DEPTH := 8
const PIT_WIDTH := 36         # columns of the piranha pit: far further than any jump
const PIT_DEPTH := 2         # rows of the piranha pit: shallow, a wizard can wade it and climb out
# rows under the floor where the lava's surface lies, so the lava fills the deep part of the pit
const CHASM_LAVA_TOP := 2
const WALL_HEIGHT := 8      # rows of a sheer wall in a passage: more than two jumps
const WALL_WIDTH := 3       # columns thick
# columns each side of a wall where the roof is opened up to the room over the wall
const WALL_APPROACH := 2
const GAS_BANK := 8          # columns in each bank of it
const SPIKE_WIDTH := 5       # columns in each strip of spikes
const SPIKE_APART := 9       # columns from the start of one strip to the next
const ICE_WIDTH := 3         # columns thick a plug of ice is


## Makes what bars a gated tunnel, in the tunnel. Returns {"kind", "solve": the tiles to fill to
## take the gate away as a spell would
## (a tile's worth of floor the passage lacks), "thorns": the standing tiles a thorn stretch covers,
## "floors", "first": the floor row
## and first column of a thorn stretch}. Only the thorns are more than rock: a chasm is lava (a
## pond) and a wall is a drop and a cliff.
static func make_gate(cells: TileGrid, tunnel: Dictionary, carved: Dictionary, ponds: Array,
	hazards: Dictionary, sky: Dictionary) -> Dictionary:
	var floors: PackedInt32Array = carved["floors"]
	var first: int = carved["a"].x
	var out := {"kind": tunnel["gate"], "solve": [], "thorns": [], "blocks": [], "at": Vector2i.ZERO}
	# which way along the passage goes into the locked area: 1 to the right
	out["inward"] = tunnel.get("inward", 1)
	# the columns of the passage the gate takes up, counted from its left end
	var span := Vector2i.ZERO
	match tunnel["gate"]:
		"chasm":
			span = _gate_chasm(cells, out, floors, first, ponds, hazards)
		"flood":
			span = _gate_flood(cells, out, floors, first, ponds)
		"piranhas":
			span = _gate_piranhas(cells, out, floors, first, ponds)
		"sentinel":
			span = _gate_sentinel(out, floors, first)
		"ice":
			span = _gate_ice(cells, out, floors, first)
		"dark":
			span = _gate_dark(out, floors, first, tunnel)
		"gas":
			span = _gate_gas(cells, out, floors, first, tunnel)
		"wall":
			span = _gate_wall(cells, out, floors, first, sky)
		"brambles":
			span = _gate_brambles(out, floors, first, tunnel)
	var edge := clampi(span.x - 4 if out["inward"] > 0 else span.y + 3, 0, floors.size() - 1)
	# a place on the floor just short of the gate, on the way in from outside
	out["outside"] = Vector2i(first + edge, floors[edge])
	return out


## The chasm gate: returns the columns of the passage it takes up.
static func _gate_chasm(cells: TileGrid, out: Dictionary, floors: PackedInt32Array, first: int,
	ponds: Array, hazards: Dictionary) -> Vector2i:
	var span := Vector2i.ZERO
	# In the middle of the longest level stretch, a pit as wide as it needs and lava at the bottom of
	# it.
	var k0 := _level_stretch(floors, CHASM_WIDTH)
	var level := floors[k0]
	span = Vector2i(k0, k0 + CHASM_WIDTH)
	_dig_pit(cells, first + k0, CHASM_WIDTH, level, out["inward"])
	var pond := {"a": first + k0, "b": first + k0 + CHASM_WIDTH - 1, "surface": level + CHASM_LAVA_TOP,
		"depth": CHASM_DEPTH - CHASM_LAVA_TOP, "lava": true}
	ponds.append(pond)
	for c in range(pond["a"], pond["b"] + 1):
		for r in range(pond["surface"], pond["surface"] + pond["depth"] + 1):
			hazards[Vector2i(c, r)] = true
	# a bridge across
	out["solve"].append({"rect": Rect2i(first + k0, level, CHASM_WIDTH, 1), "with": ArenaGen.GROUND})
	out["at"] = Vector2i(first + k0, level)
	return span


## The flood gate: returns the columns of the passage it takes up.
static func _gate_flood(cells: TileGrid, out: Dictionary, floors: PackedInt32Array, first: int,
	ponds: Array) -> Vector2i:
	var span := Vector2i.ZERO
	# The same pit, full of water to the brim: whoever falls in cannot climb out, and spells that cross
	# water cross it.
	var k0 := _level_stretch(floors, CHASM_WIDTH)
	var level := floors[k0]
	span = Vector2i(k0, k0 + CHASM_WIDTH)
	_dig_pit(cells, first + k0, CHASM_WIDTH, level, out["inward"])
	ponds.append({"a": first + k0, "b": first + k0 + CHASM_WIDTH - 1, "surface": level,
		"depth": CHASM_DEPTH, "lava": false})
	# a bridge across
	out["solve"].append({"rect": Rect2i(first + k0, level, CHASM_WIDTH, 1), "with": ArenaGen.GROUND})
	out["at"] = Vector2i(first + k0, level)
	return span


## The piranhas gate: returns the columns of the passage it takes up.
static func _gate_piranhas(cells: TileGrid, out: Dictionary, floors: PackedInt32Array, first: int,
	ponds: Array) -> Vector2i:
	var span := Vector2i.ZERO
	# A long pit, no deeper than a wade, full of water and of piranhas: they have to be killed or
	# crossed above.
	var k0 := _level_stretch(floors, PIT_WIDTH)
	var level := floors[k0]
	span = Vector2i(k0, k0 + PIT_WIDTH)
	for k in range(k0, k0 + PIT_WIDTH):
		for r in range(level, level + PIT_DEPTH):
			cells.erase(Vector2i(first + k, r))
			out["blocks"].append(Vector2i(first + k, r))  # for the test, to wade it is to be eaten
	ponds.append({"a": first + k0, "b": first + k0 + PIT_WIDTH - 1, "surface": level,
		"depth": PIT_DEPTH, "lava": false})
	# a bridge across
	out["solve"].append({"rect": Rect2i(first + k0, level, PIT_WIDTH, 1), "with": ArenaGen.GROUND})
	out["at"] = Vector2i(first + k0, level)
	out["pit"] = Rect2i(first + k0, level, PIT_WIDTH, PIT_DEPTH)
	return span


## The sentinel gate: returns the columns of the passage it takes up.
static func _gate_sentinel(out: Dictionary, floors: PackedInt32Array, first: int) -> Vector2i:
	var span := Vector2i.ZERO
	# A statue in the middle of the passage, on its floor. For the test the passage is barred: it
	# shoots whoever walks it.
	var k0 := floors.size() / 2
	span = Vector2i(k0 - 1, k0 + 2)
	out["at"] = Vector2i(first + k0, floors[k0])
	out["stands"] = Vector2i(first + k0, floors[k0])
	for c in range(WorldGraph.TRAP_MARGIN, floors.size() - WorldGraph.TRAP_MARGIN):
		out["blocks"].append(Vector2i(first + c, floors[c] - 1))
	return span


## The ice gate: returns the columns of the passage it takes up.
static func _gate_ice(cells: TileGrid, out: Dictionary, floors: PackedInt32Array,
	first: int) -> Vector2i:
	var span := Vector2i.ZERO
	# The whole of the passage, floor to roof, for a few columns: ice that melts, or breaks.
	var k0 := _level_stretch(floors, ICE_WIDTH)
	span = Vector2i(k0, k0 + ICE_WIDTH)
	out["columns"] = []
	for k in range(k0, k0 + ICE_WIDTH):
		var top := floors[k]
		while top > 1 and not cells.has(Vector2i(first + k, top - 1)):
			top -= 1
		out["columns"].append({"x": first + k, "top": top, "bottom": floors[k]})
		for r in range(top, floors[k]):
			out["blocks"].append(Vector2i(first + k, r))
	out["at"] = Vector2i(first + k0, floors[k0])
	return span


## The dark gate: returns the columns of the passage it takes up.
static func _gate_dark(out: Dictionary, floors: PackedInt32Array, first: int,
	tunnel: Dictionary) -> Vector2i:
	var span := Vector2i.ZERO
	# Strips of spikes along a level floor, which no one sees until a light falls on them.
	var stretch := _trap_stretch(floors, WorldGraph.DARK_BUDGET, tunnel["inward"])
	var from := stretch.x
	var length := stretch.y - stretch.x
	span = stretch
	out["first"] = first + from
	out["at"] = Vector2i(first + from, floors[from])
	out["strips"] = []
	var k := 3
	while k + SPIKE_WIDTH <= length:
		out["strips"].append({"x": first + from + k, "width": SPIKE_WIDTH,
			"floors": floors.slice(from + k, from + k + SPIKE_WIDTH)})
		k += SPIKE_APART
	# for the test, the whole of the stretch bars the way: walking it unseen costs more than it can
	for c in range(from, stretch.y):
		out["blocks"].append(Vector2i(first + c, floors[c] - 1))
	return span


## The gas gate: returns the columns of the passage it takes up.
static func _gate_gas(cells: TileGrid, out: Dictionary, floors: PackedInt32Array, first: int,
	tunnel: Dictionary) -> Vector2i:
	var span := Vector2i.ZERO
	# Banks of poison gas lying along a level floor, from the floor to the roof.
	var stretch := _trap_stretch(floors, WorldGraph.GAS_BUDGET, tunnel["inward"])
	var from := stretch.x
	span = stretch
	out["first"] = first + from
	out["at"] = Vector2i(first + from, floors[from])
	out["banks"] = []
	for k in range(from, stretch.y, GAS_BANK):
		var last := mini(k + GAS_BANK, stretch.y)
		var tops := PackedInt32Array()
		for c in range(k, last):
			var top := floors[c]
			while top > 1 and not cells.has(Vector2i(first + c, top - 1)):
				top -= 1
			tops.append(top)
		out["banks"].append({"x": first + k, "floors": floors.slice(k, last), "tops": tops})
	for k in range(from, stretch.y):
		out["blocks"].append(Vector2i(first + k, floors[k] - 1))
	return span


## The wall gate: returns the columns of the passage it takes up.
static func _gate_wall(cells: TileGrid, out: Dictionary, floors: PackedInt32Array, first: int,
	sky: Dictionary) -> Vector2i:
	var span := Vector2i.ZERO
	# A block of rock standing up from the floor, with room cut over the top of it: a sheer face on
	# each side to get over.
	var run := floors.size() - 1
	var k0 := run / 2
	# the place nearest the middle where the rock over the top of it is deep enough
	for step in range(0, run):
		var k := run / 2 + (step + 1) / 2 * (1 if step % 2 == 0 else -1)
		if k < 6 or k > run - 6 - WALL_WIDTH:
			continue
		var shallow := false
		for c in range(k - WALL_APPROACH, k + WALL_WIDTH + WALL_APPROACH):
			var i: int = first + c - sky["xl"]
			shallow = shallow or floors[c] - WALL_HEIGHT - 5 < sky["floor"][clampi(i, 0,
				sky["floor"].size() - 1)] + 4
		if not shallow:
			k0 = k
			break
	var top := mini(floors[k0 - 1], floors[k0 + WALL_WIDTH]) - WALL_HEIGHT
	span = Vector2i(k0, k0 + WALL_WIDTH)
	out["at"] = Vector2i(first + k0, top)
	out["columns"] = []
	# the roof opened up beside the wall too, so that anyone thrown up its face has room to reach the
	# top
	for c in range(k0 - WALL_APPROACH, k0 + WALL_WIDTH + WALL_APPROACH):
		if c >= k0 and c < k0 + WALL_WIDTH:
			continue
		var r := top - 5
		while cells.has(Vector2i(first + c, r)):
			cells.erase(Vector2i(first + c, r))
			r += 1
	for c in range(k0, k0 + WALL_WIDTH):
		for r in range(top - 5, top):
			cells.erase(Vector2i(first + c, r))
		for r in range(top, floors[c]):
			# the wall is not part of the ground: it stands in the passage as a RockWall and can be broken
			# down
			cells.erase(Vector2i(first + c, r))
			out["blocks"].append(Vector2i(first + c, r))
		out["columns"].append({"x": first + c, "top": top, "bottom": floors[c]})
		# the passage without the wall
		out["solve"].append({"rect": Rect2i(first + c, top, 1, floors[c] - top), "with": -1})
	return span


## The brambles gate: returns the columns of the passage it takes up.
static func _gate_brambles(out: Dictionary, floors: PackedInt32Array, first: int,
	tunnel: Dictionary) -> Vector2i:
	var span := Vector2i.ZERO
	# longer downhill, shorter uphill
	var stretch := _trap_stretch(floors, WorldGraph.THORN_BUDGET, tunnel["inward"])
	var from := stretch.x
	span = stretch
	out["first"] = first + from
	out["at"] = Vector2i(first + from, floors[from])
	out["floors"] = floors.slice(from, stretch.y)
	for k in range(from, stretch.y):
		out["thorns"].append(Vector2i(first + k, floors[k] - 1))
	return span


## Digs a pit CHASM_DEPTH deep and `width` columns wide into a level floor. The side a walker comes
## from, on the way in, slopes gently down
## (a row for every two columns), so anyone who falls in can walk back out; the far side is sheer,
## too high to climb.
static func _dig_pit(cells: TileGrid, first: int, width: int, level: int, inward: int) -> void:
	for k in width:
		var from_near := k if inward > 0 else width - 1 - k
		for r in range(level, level + mini(CHASM_DEPTH, 1 + from_near / 2)):
			cells.erase(Vector2i(first + k, r))


## The columns [from, to) a trap covers in a passage, in the middle of it: as many as it takes to
## cost a walker going inward the
## budget's worth of level walking. A column going downhill (or level) counts one; uphill, where
## they are slower, it counts
## the slope's own length, so a trap is longer downhill and shorter uphill.
static func _trap_stretch(floors: PackedInt32Array, budget: float, inward: int) -> Vector2i:
	var count := floors.size()
	var lo := WorldGraph.TRAP_MARGIN
	var hi := count - WorldGraph.TRAP_MARGIN
	var from := count / 2
	var to := from
	var spent := 0.0
	var grow_left := true
	while spent < budget and (from > lo or to < hi):
		if (grow_left and from > lo) or to >= hi:
			from -= 1
			# rows down, going inward, from this column to the next
			var step := (floors[from + 1] - floors[from]) * inward
			spent += 1.0 if step >= 0 else sqrt(1.0 + float(step * step))
		else:
			var step := (floors[mini(to + 1, count - 1)] - floors[to]) * inward
			spent += 1.0 if step >= 0 else sqrt(1.0 + float(step * step))
			to += 1
		grow_left = not grow_left
	return Vector2i(from, to)


## The first column of a level stretch of the given length, in the middle of the longest level
## stretch of a tunnel's floor.
static func _level_stretch(floors: PackedInt32Array, length: int) -> int:
	var best_at := 0
	var best_len := 0
	var at := 0
	for k in range(1, floors.size() + 1):
		if k == floors.size() or floors[k] != floors[at]:
			if k - at > best_len:
				best_len = k - at
				best_at = at
			at = k
	return best_at + (best_len - length) / 2
