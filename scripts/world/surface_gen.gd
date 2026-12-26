class_name SurfaceGen
extends RefCounted

## The ground above the caves. Each world is one biome: the whole surface is that biome, from end to
## end (the seed picks
## which, see MatchState). Heights are rows of tiles (a lower number is higher ground). Neighboring
## columns never differ by
## more than a row, so all of it can be walked. Nothing here uses randomness except the rng it is
## given.

const BASE_ROW := 110       # the ground line of the plains
const MARGIN := 4           # columns at each end of the world that are left alone
const CASTLE_WIDTH := 90    # the same as CastleBuilder.WIDTH
# columns from a castle's west end to a place to start on its ground floor, in the first room, right
# of its stairwell
const CASTLE_START_WEST := 24
const CASTLE_START_MIDDLE := 50  # and in the room between
const CASTLE_START_EAST := 76    # and in the last
# and where more are needed than three to a castle (a narrow world holds one or two), in this order:
# level floor clear of the stairwells, and in the back room and the porch
const CASTLE_START_MORE: Array[int] = [7, 33, 59, 84, 3]
const POOL_PAD := 3         # columns of level shore each side of a pool
const START_FLAT := 8       # columns each side of the middle that are level, to start on
# the most a ledge on a mountain climbs in one column: a jump (the wizard clears three rows)
const LEDGE := 3
# columns each side of a volcano's middle that are level: the rim round its crater
const RIM := 11
const CRATER_WIDTH := 16    # the bowl in a volcano's top
# the ashlands' lava lakes, in channels of lava two columns wide: a lake is 5 * channels + 3 columns
# wide, an island at each end and between each two. One channel is the narrowest that is still a
# lake: walking across drops into the lava, and at 8 columns one leap clears it (a leap covers ten).
const LAKE_CHANNELS := Vector2i(1, 6)
# columns between a start and the nearest lava: a second's run (9.4 columns) and no nearer
const LAVA_CLEAR := ceili(Wizard.SPEED / ArenaGen.TILE)
# the jungle's pools: the columns of water one may be wide between two trees (alone) or beside
# another (paired) or beside the one tree of a narrow world, the dry ground at least between two,
# and the rows deep
const ONE_POOL := Vector2i(9, 15)
const PAIRED_POOL := Vector2i(5, 9)
const SIDE_POOL := Vector2i(6, 9)
const POOLS_APART := 4
const POOL_DEPTH := Vector2i(2, 3)
# one of these is the whole of a world
const BIOMES := ["graveyard", "mountains", "jungle", "ashlands", "castle", "underground", "portals",
	"ocean", "sky"]
# those with open sky and room to spare: the last world of a match is one of them (the ocean has a
# sea over it, not open sky)
const OPEN_BIOMES := ["graveyard", "mountains", "jungle", "ashlands", "portals", "sky"]

## The ocean (chapter 20): one sea over the whole world, its surface SEA_ROW, over a floor
## SEA_DEPTH_LEAST to SEA_DEPTH_MOST rows down, with very few dark islands standing out of it.
# the surface of the sea: an island's top (the plains' row) stands a row clear of it
const SEA_ROW := BASE_ROW + 1
# rows from the surface to the floor, where it is shallowest out at sea
const SEA_DEPTH_LEAST := 12
const SEA_DEPTH_MOST := 19
# columns each side of the middle of one of the sea's extra islands that are level
const ISLAND_FLAT := 4
# columns of a world to each extra island, and at most ISLANDS_MOST (owner, 2026-11-12: the sea is
# mostly sea, its islands very few)
const ISLAND_EVERY := 300
const ISLANDS_MOST := 2
const WRECK_EVERY := 70         # columns of a world to each wreck on the sea floor

## The sky (chapter 19): no ground, and a room a wizard flies in from SKY_TOP_ROW to SKY_BOTTOM_ROW.
## Far under it (SKY_FLOOR_ROW) lies rock that no one comes to: the world still has tiles, and it
## keeps them out of sight.
const SKY_TOP_ROW := 6
# (126, then 86, until 2026-11-12: the owner found the sky too large, twice)
const SKY_BOTTOM_ROW := 66
const SKY_FLOOR_ROW := 160

## What each biome looks like: the tiles of its grassy top, the backdrop, the color its daylight is
## tinted, and the
## things standing about on it.
const CRYPT_SPACING := 80  # columns between one crypt and the next
# Narrow vertical jungle: massive world-trees dominating the entire map width.
const LOOKS := {
	# dark, with rain and a fog
	"graveyard": {"title": "The Graveyard", "tiles": "cemetery", "weather": ["rain", "fog"],
		"backdrop": "graveyard", "tint": Color(0.6, 0.62, 0.68)},
	"mountains": {"title": "The Snowy Peaks", "tiles": "stone", "snow": 26,
		"weather": ["snow", "blizzard"], "backdrop": "mountains", "tint": Color(0.82, 0.86, 0.98)},
	"jungle": {"title": "The Jungle", "tiles": "swamp", "weather": ["fireflies", "rain"],
		"backdrop": "jungle", "tint": Color(0.8, 1.0, 0.82)},
	"ashlands": {"title": "The Ashlands", "tiles": "ash", "weather": ["ash", "embers"],
		"backdrop": "ashlands", "tint": Color(1.12, 0.78, 0.7)},
	"castle": {"title": "The Castle", "tiles": "church", "backdrop": "castle",
		"tint": Color(0.9, 0.92, 1.08)},
	# level and quiet: the portals are the whole of it
	"portals": {"title": "The Portal Fields", "tiles": "cemetery", "backdrop": "portals",
		"tint": Color(0.72, 0.66, 0.9)},
	# a dark sea under the night sky: the scenery is under the water, and the floor is weedy rock
	"ocean": {"title": "The Drowned Sea", "tiles": "seabed", "backdrop": "ocean",
		"tint": Color(0.62, 0.72, 0.8)},
	# nothing to stand on: everyone falls through it together
	"sky": {"title": "The Open Sky", "tiles": "stone", "backdrop": "sky",
		"tint": Color(0.86, 0.9, 1.0), "weather": ["fall_wind"]},
	# under a roof of rock: no sky shows
	"underground": {"title": "The Deep", "tiles": "stone", "backdrop": "cemetery",
		"tint": Color(0.42, 0.4, 0.55)},
}

## True for the biome with halls under the ground (the deep's caves). The rest have no tunnels: each
## has its own landmarks on the
## surface in place of them (the castle's are its floors and its cellar, in the castles themselves).
static func has_halls(biome: String) -> bool:
	return biome == "underground"


## The ground of one world: one biome over the whole width, with open sky, level ground to start on
## in the middle and the
## biome's pools. Returns {"floor": the first solid row in each column, "limits": the most each
## column may step from the one
## before it, "biomes": [{"name", "a", "b"}], "ponds": [{"a", "b", "surface", "depth", "lava"}],
## "castles": the first column of each castle
## on the ground (only the castle world has any), "castle": the first of those or -1, "roofed": true
## when a roof of rock covers the surface
## (the underground), "start": the column to start on, "craters": the volcanoes of the ashlands
## [{"x": the column of the middle, "row": the
## rim's row}], "mud" and "thorns": the jungle's pits of mud and thickets of thorns [{"a", "b"}:
## first and last column], "trees": [{"column", "size", "mirror"}], "crypts": the columns of the
## graveyard's crypts, "landmarks": columns
## of level ground at a place worth going to (the rim of a volcano, a mountain's top), where pages
## are laid first}.
static func build(width: int, biome: String, rng: RandomNumberGenerator) -> Dictionary:
	if biome == "sky":
		return _build_sky(width)
	var n := width - MARGIN * 2
	var offset := _offsets(biome, n, rng)
	var islands: Array[int] = []  # the ocean's extra islands (the columns of their middles)
	if biome == "ocean":
		islands = _sea_islands(width, offset, rng)
	var floor_row := PackedInt32Array()
	floor_row.resize(width)
	floor_row.fill(BASE_ROW)
	# the most a column may differ from the one before it: one row, or a ledge on a mountain
	var limits := PackedByteArray()
	limits.resize(width)
	limits.fill(1)
	var volcanoes := _volcanoes(biome, n, rng)
	for volcano in volcanoes:  # the cone of a volcano climbs a row to each column, up to its flat rim
		for k in n:
			offset[k] -= clampf(volcano["height"] + RIM - absf(k - volcano["at"]), 0.0, volcano["height"])
	for i in n:
		floor_row[MARGIN + i] = BASE_ROW + roundi(offset[i])
	if biome == "mountains":
		for c in range(MARGIN + 1, MARGIN + n):
			var step := floor_row[c] - floor_row[c - 1]
			if absi(step) > 1:
				limits[c] = mini(absi(step), LEDGE)
				floor_row[c] = floor_row[c - 1] + signi(step) * mini(absi(step), LEDGE)
	# The start: level ground in the middle, pinned so the smoothing leaves it alone.
	var middle := width / 2
	var pinned := PackedByteArray()
	pinned.resize(width)
	for c in range(middle - START_FLAT, middle + START_FLAT + 1):
		floor_row[c] = BASE_ROW
		pinned[c] = 1
	var craters := []
	for volcano in volcanoes:
		var middle_column: int = MARGIN + volcano["at"]
		var rim_row: int = BASE_ROW - volcano["height"]
		for c in range(middle_column - RIM, middle_column + RIM + 1):
			floor_row[c] = rim_row
			pinned[c] = 1
		craters.append({"x": middle_column, "row": rim_row})
	var castles := _castles_of(width, floor_row, pinned) if biome == "castle" else ([] as Array[int])
	var starts := _starts(width, castles, volcanoes)
	# a world that is all surface starts its wizards evenly along it, each on a level shelf
	# cut into whatever ground is there
	if castles.is_empty():
		for spot in starts:
			var shelf := floor_row[spot]
			for c in range(spot - START_FLAT, spot + START_FLAT + 1):
				if pinned[c] == 1:
					# (in a narrow world shelves meet: what is level for one start already stays so, or the
					# cut would leave a cliff in the middle of it)
					continue
				floor_row[c] = shelf
				pinned[c] = 1
	_relax(floor_row, pinned, limits)
	# Pools, after the ground is smooth: each is dug into a level stretch of its own, far enough from
	# any other level ground
	# that the ground between can slope from one to the other.
	# (the middle is a start too: a match played over a network puts someone there)
	var ponds := _dig_lava(floor_row, pinned, craters, starts + [middle], biome, rng)
	_relax(floor_row, pinned, limits)
	# Two shelves may stand nearer than the ground between them can slope. The ground gives way there
	# rather than leave a cliff no one can climb: this is the ground as it is carved, and all that is
	# laid on it from here on is laid on this.
	_relax(floor_row, kept_level(width, ponds, castles, middle), limits)
	var mud := []
	var thorns := []
	var trees := []
	if biome == "jungle":
		# (on the carved ground, which gives way to them: its wizards start where the trees say)
		ponds = _dig_jungle_pools(floor_row, rng)
		_lay_jungle_hazards(width, ponds, mud, thorns, rng)
		trees = _plant_trees(floor_row, [ponds], starts, rng)
	var crypts := _place_crypts(floor_row, [ponds], starts) if biome == "graveyard" else []
	var sea := {}
	var landmarks := _landmarks(biome, floor_row, craters, crypts)
	if biome == "ocean":
		sea = _sea_of(floor_row, islands, starts, rng)
		landmarks = sea["landmarks"]
	return {"limits": limits, "floor": floor_row,
		"biomes": [{"name": biome, "a": MARGIN, "b": width - MARGIN - 1}], "ponds": ponds,
		"castles": castles, "castle": castles[0] if not castles.is_empty() else -1,
		"roofed": biome == "underground", "start": middle,
			"craters": craters, "mud": mud, "thorns": thorns, "trees": trees, "crypts": crypts,
				"landmarks": landmarks, "starts": starts, "sea": sea, "air": {}}


## The columns that stay level whatever the ground round them does: the pools with their shores, the
## castles, and the middle.
static func kept_level(width: int, ponds: Array, castles: Array, middle: int) -> PackedByteArray:
	var kept := PackedByteArray()
	kept.resize(width)
	for pond: Dictionary in ponds:
		for c in range(pond["a"] - POOL_PAD, pond["b"] + POOL_PAD + 1):
			kept[c] = 1
	for castle_x: int in castles:
		for c in range(maxi(castle_x - 3, 0), mini(castle_x + CASTLE_WIDTH + 4, width)):
			kept[c] = 1
	for c in range(middle - START_FLAT, middle + START_FLAT + 1):
		kept[c] = 1
	return kept


## The whole world is castle: castles stand side by side from end to end, with a solid wall of the
## same height at each end where there is room left over. Returns the first column of each.
static func _castles_of(width: int, floor_row: PackedInt32Array,
	pinned: PackedByteArray) -> Array[int]:
	var castles: Array[int] = []
	var count := (width - MARGIN * 2) / CASTLE_WIDTH
	var first := MARGIN + ((width - MARGIN * 2) - count * CASTLE_WIDTH) / 2
	for k in count:
		castles.append(first + k * CASTLE_WIDTH)
	for c in range(0, width):
		floor_row[c] = BASE_ROW
		pinned[c] = 1
	return castles


## The dry bowl in the top of each volcano is cut first (lava fills it only when the volcano erupts:
## see Eruption). Then the ashlands' two or three lava lakes, each dug into a level stretch of its
## own: every place a lake can go is listed, and the seed takes a stretch of free ground, then a
## width that fits in it, then a place there. (A width first would send half of a narrow world's
## lakes to its ends, the only places the wider ones fit.) So a narrow world has narrower lakes, and
## fewer only where no more fit. Returns the lakes.
static func _dig_lava(floor_row: PackedInt32Array, pinned: PackedByteArray, craters: Array,
	starts: Array, biome: String, rng: RandomNumberGenerator) -> Array:
	var ponds := []
	for crater in craters:
		var a: int = crater["x"] - CRATER_WIDTH / 2
		for c in range(a, a + CRATER_WIDTH):
			floor_row[c] = crater["row"] + 1
	if biome != "ashlands":
		return ponds
	for k in rng.randi_range(2, 3):
		var fits := _lake_fits(floor_row, pinned, craters, starts, ponds)
		if fits.is_empty():
			break
		var stretch: Dictionary = fits.values()[rng.randi() % fits.size()]
		var widths := stretch.keys()
		var wide: int = widths[rng.randi() % widths.size()]
		var places: Array = stretch[wide]
		var place: Vector2i = places[rng.randi() % places.size()]
		var a := place.x
		var level := place.y
		for c in range(a - POOL_PAD, a + wide + POOL_PAD):
			floor_row[c] = level
			pinned[c] = 1
		for c in range(a, a + wide):
			floor_row[c] = _lava_floor(c - a, level, 1)
		ponds.append({"a": a, "b": a + wide - 1, "surface": level, "depth": 1, "lava": true,
			"islands": true})
	return ponds


## Where another lava lake can go: {stretch: {width: [Vector2i(first column, row of its shores)]}},
## with no entry for a stretch or width that fits nowhere. A stretch is named by the last pinned
## column before the lake: the lakes between the same two shelves (or volcano, or end of the world)
## are of one stretch. A lake and its shores are off the volcanoes and clear of the other lakes, its
## lava is LAVA_CLEAR columns from every start, and its shores' row is one that all the level ground
## there is can slope to. A shore may be a start's level shelf, when the lake lies at that row; the
## lake itself takes none of it.
static func _lake_fits(floor_row: PackedInt32Array, pinned: PackedByteArray, craters: Array,
	starts: Array, ponds: Array) -> Dictionary:
	var width := floor_row.size()
	# the highest and lowest row each column may be at, for level ground there to slope to (a row to
	# a column) every pinned column: swept from one end and then from the other
	var least := PackedInt32Array()
	var most := PackedInt32Array()
	least.resize(width)
	most.resize(width)
	for c in width:
		least[c] = floor_row[c] if pinned[c] == 1 else 0
		most[c] = floor_row[c] if pinned[c] == 1 else SKY_FLOOR_ROW
	for c in range(1, width):
		least[c] = maxi(least[c], least[c - 1] - 1)
		most[c] = mini(most[c], most[c - 1] + 1)
	for c in range(width - 2, -1, -1):
		least[c] = maxi(least[c], least[c + 1] - 1)
		most[c] = mini(most[c], most[c + 1] + 1)
	# the last pinned column at or before each
	var after := PackedInt32Array()
	after.resize(width)
	var last := -1
	for c in width:
		if pinned[c] == 1:
			last = c
		after[c] = last
	var fits := {}
	for channels in range(LAKE_CHANNELS.x, LAKE_CHANNELS.y + 1):
		var wide := 5 * channels + 3
		for a in range(MARGIN + POOL_PAD, width - MARGIN - POOL_PAD - wide + 1):
			var from := a - POOL_PAD
			var to := a + wide - 1 + POOL_PAD
			if (_on_a_volcano(craters, from, to)
					# (its lava begins past the island at each end)
					or starts.any(func(start: int) -> bool:
						return start > a + 3 - LAVA_CLEAR and start < a + wide - 4 + LAVA_CLEAR)
					or ponds.any(func(pond: Dictionary) -> bool:
						return from <= pond["b"] + POOL_PAD and to >= pond["a"] - POOL_PAD)
					or pinned.slice(a, a + wide).has(1)):
				continue
			var lowest := 0
			var top := 0
			var bottom := SKY_FLOOR_ROW
			for c in range(from, to + 1):
				lowest = maxi(lowest, floor_row[c])
				top = maxi(top, least[c])
				bottom = mini(bottom, most[c])
			if top > bottom:
				continue
			var stretch: Dictionary = fits.get_or_add(after[a - 1], {})
			# at the lowest ground it takes, or as near that as the ground round it allows
			stretch.get_or_add(wide, []).append(Vector2i(a, clampi(lowest, top, bottom)))
	return fits


## The jungle's water: one or two pools on the ground between the two giant trees, or in a world too
## narrow for two, to one side or both of the one; never under a tree. Each has a bank a row to a
## column, so whoever goes in can walk out, and the ground round them slopes down to them. How many,
## how wide, how deep and where come from the seed. They lie at the lowest ground they take, all of
## them at one level.
static func _dig_jungle_pools(floor_row: PackedInt32Array, rng: RandomNumberGenerator) -> Array:
	var width := floor_row.size()
	var trunks := _tree_columns(width)
	var clear := JungleTree.FOOTPRINT + 1  # columns from a trunk to the nearest water
	var spans: Array[Vector2i] = []  # [first column, how many] of each pool
	var count := rng.randi_range(1, 2)
	if trunks.size() == 1:
		var sides: Array[Vector2i] = [Vector2i(MARGIN + POOL_PAD, trunks[0] - clear),
			Vector2i(trunks[0] + clear, width - MARGIN - POOL_PAD - 1)]
		if rng.randi() % 2 == 0:
			sides.reverse()
		for side in sides.slice(0, count):
			var wide := mini(rng.randi_range(SIDE_POOL.x, SIDE_POOL.y), side.y - side.x + 1)
			spans.append(Vector2i(rng.randi_range(side.x, side.y - wide + 1), wide))
	else:
		var first: int = trunks[0] + clear
		var room: int = trunks[1] - clear - first + 1
		if count == 1:
			var wide := mini(rng.randi_range(ONE_POOL.x, ONE_POOL.y), room)
			spans.append(Vector2i(first + rng.randi_range(0, room - wide), wide))
		else:
			var one := rng.randi_range(PAIRED_POOL.x, PAIRED_POOL.y)
			# never the same width as the first
			var other := PAIRED_POOL.x + posmod(one - PAIRED_POOL.x
				+ rng.randi_range(1, PAIRED_POOL.y - PAIRED_POOL.x), PAIRED_POOL.y - PAIRED_POOL.x + 1)
			other = mini(other, room - POOLS_APART - one)
			var spare := room - one - POOLS_APART - other
			var before := rng.randi_range(0, spare)
			var gap := POOLS_APART + rng.randi_range(0, spare - before)
			spans.append(Vector2i(first + before, one))
			spans.append(Vector2i(first + before + one + gap, other))
	var level := 0
	for span in spans:
		for c in range(span.x - POOL_PAD, span.x + span.y + POOL_PAD):
			level = maxi(level, floor_row[c])
	var pinned := PackedByteArray()
	pinned.resize(width)
	var ponds := []
	for span in spans:
		var a := span.x
		var b := span.x + span.y - 1
		var depth := rng.randi_range(POOL_DEPTH.x, POOL_DEPTH.y)
		for c in range(a - POOL_PAD, b + POOL_PAD + 1):
			floor_row[c] = level + clampi(mini(c - a + 1, b - c + 1), 0, depth)
			pinned[c] = 1
		ponds.append({"a": a, "b": b, "surface": level, "depth": depth, "lava": false,
			"islands": false})
	_relax(floor_row, pinned)
	return ponds


## The columns the wizards start from in a world that is all surface: evenly along it, each time
## over (but not on the cone of a volcano: a start that
## falls there is moved to the foot of it); or, in the castle world, inside the castles, on the
## ground floor, spread along the row.
static func _starts(width: int, castles: Array[int], volcanoes: Array = []) -> Array[int]:
	var count := WorldGraph.PLAYERS
	var out: Array[int] = []
	if castles.is_empty():
		# The ground a wizard may start on is the world less its ends and the cone of each volcano; the
		# starts are spread evenly along that.
		var free: Array[Vector2i] = [Vector2i(MARGIN + START_FLAT + 4, width - MARGIN - START_FLAT - 4)]
		for volcano: Dictionary in volcanoes:
			var middle: int = MARGIN + volcano["at"]
			var reach: int = volcano["height"] + RIM + START_FLAT + 2
			var next: Array[Vector2i] = []
			for piece in free:
				if middle + reach <= piece.x or middle - reach >= piece.y:
					next.append(piece)
					continue
				if middle - reach > piece.x:
					next.append(Vector2i(piece.x, middle - reach))
				if middle + reach < piece.y:
					next.append(Vector2i(middle + reach, piece.y))
			free = next
		var total := 0
		for piece in free:
			total += piece.y - piece.x
		for k in count:
			var along := int(total * (k + 0.5) / count)
			for piece in free:
				if along <= piece.y - piece.x:
					out.append(piece.x + along)
					break
				along -= piece.y - piece.x
		return out
	var spots: Array[int] = []
	var each: Array[int] = [CASTLE_START_WEST, CASTLE_START_MIDDLE, CASTLE_START_EAST]
	each.append_array(CASTLE_START_MORE.slice(0, maxi(ceili(float(count) / castles.size()) - 3, 0)))
	each.sort()
	for castle in castles:
		for column in each:
			spots.append(castle + column)
	for j in count:
		out.append(spots[roundi(j * (spots.size() - 1) / (count - 1.0))])
	return out


## The volcanoes of a biome: [{"at": the column (from the first the ground takes), "height": rows}].
## Only the ashlands have them, a pair
## standing where the wizards do not start (a start that would fall on the cone of one is moved to
## its foot).
static func _volcanoes(biome: String, n: int, rng: RandomNumberGenerator) -> Array:
	if biome != "ashlands":
		return []
	var height := clampi(n / 22, 20, 46)
	var out := []
	for fraction in ([0.25, 0.75] if n >= 480 else [0.25]):
		out.append({"at": roundi(n * (fraction + rng.randf_range(-0.03, 0.03))),
			"height": height + rng.randi_range(-3, 3)})
	return out


## True when any part of the columns from to is on a volcano (the ground there climbs, so no pool is
## dug into it).
static func _on_a_volcano(craters: Array, from: int, to: int) -> bool:
	for crater in craters:
		var reach: int = BASE_ROW - crater["row"] + RIM + 4
		if to >= crater["x"] - reach and from <= crater["x"] + reach:
			return true
	return false


## The jungle floor is continuous mud between pools with no thorn spikes, so wizards climb the
## vines into the treetops and fight across the boughs, crowns, and bridges.
static func _lay_jungle_hazards(width: int, ponds: Array, mud: Array, _thorns: Array,
	_rng: RandomNumberGenerator) -> void:
	var sorted_ponds := ponds.duplicate()
	sorted_ponds.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x["a"] < y["a"])
	var cursor := MARGIN
	for pond: Dictionary in sorted_ponds:
		var stop := int(pond["a"]) - 1
		_mud_floor(mud, cursor, stop)
		cursor = maxi(cursor, int(pond["b"]) + 1)
	_mud_floor(mud, cursor, width - MARGIN - 1)


## A stretch of the muddy floor between pools, one pit from end to end.
static func _mud_floor(mud: Array, first: int, last: int) -> void:
	if first <= last:
		mud.append({"a": first, "b": last, "floor": true})


## The jungle's two giant trees (one in a world too narrow for two), as JungleTree.grow lays them
## out. The pools are dug clear of them (_dig_jungle_pools).
static func _plant_trees(floor_row: PackedInt32Array, _hazards: Array, _starts: Array,
	rng: RandomNumberGenerator) -> Array:
	var columns := _tree_columns(floor_row.size())
	var out := []
	for i in columns.size():
		var column := columns[i]
		# Extremely tall 8-9 tier world-trees (1792-2016 px tall) dominating the vertical arena.
		var tree_size := 8 if rng.randf() < 0.5 else 9
		var mirror := (i % 2 == 1)
		out.append(JungleTree.grow(column, tree_size, mirror, floor_row, rng))
	return out


## The columns the jungle's trunks stand at in a world this wide.
static func _tree_columns(width: int) -> Array[int]:
	var usable := width - MARGIN * 2
	var count := 2 if usable >= 56 else 1
	var out: Array[int] = []
	for i in count:
		out.append(clampi(MARGIN + roundi(float(usable) * (float(i) + 0.5) / float(count)),
			MARGIN + 10, width - MARGIN - 11))
	return out


## The graveyard's crypts: columns of level ground, spread along the world and well clear of the
## pools and the places the wizards start from.
static func _place_crypts(floor_row: PackedInt32Array, hazards: Array, starts: Array) -> Array:
	var out := []
	var column := MARGIN + 30
	while column < floor_row.size() - MARGIN - 30:
		var level := true
		for d in range(-5, 6):
			level = level and floor_row[column + d] == floor_row[column]
		for start: int in starts:
			level = level and absi(start - column) > 18
		for list: Array in hazards:
			for entry: Dictionary in list:
				level = level and (column < entry["a"] - 10 or column > entry["b"] + 10)
		if level:
			out.append(column)
			column += CRYPT_SPACING
		else:
			column += 1
	return out


## Columns of level ground worth going to: the rim of each volcano, and the top of each mountain
## peak.
static func _landmarks(biome: String, floor_row: PackedInt32Array, craters: Array,
	crypts: Array) -> Array[int]:
	var out: Array[int] = []
	for column: int in crypts:
		out.append(column)  # a page lies in each crypt
	for crater in craters:
		out.append(crater["x"] - RIM + 1)
		out.append(crater["x"] + RIM - 1)
	if biome == "mountains":
		var c := MARGIN + 40
		while c < floor_row.size() - MARGIN - 40:
			var top := floor_row[c]
			for d in range(-40, 41):
				top = mini(top, floor_row[c + d])
			if (floor_row[c] == top and top < BASE_ROW - 20
					and (out.is_empty() or c - out[out.size() - 1] > 40)):
				out.append(c)
				c += 40
			else:
				c += 1
	return out


## The ground at a column of a lava lake, k columns in from its first: an island of the ground
## itself three columns wide (a row above the shore, so that standing on it is out of the lava),
## then two
## columns of lava, and so on across, an island at each end. The islands are the ground, not pillars
## standing in it.
static func _lava_floor(k: int, level: int, depth: int) -> int:
	# shallow enough to climb out of: a wall of two rows, which a jump clears
	return level - 1 if k % 5 < 3 else level + depth


## How far above (negative) or below the plains each column of a biome sits.
static func _offsets(biome: String, n: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var phase1 := rng.randf() * TAU
	var phase2 := rng.randf() * TAU
	match biome:
		"mountains":
			# Two or three real peaks, each a ridge that climbs and falls at close to the steepest a walker
			# can manage, with the
			# crags of rock along it.
			var count := 3 if n > 330 else 2
			var peaks := []
			for k in count:
				peaks.append([(k + 0.5 + rng.randf_range(-0.2, 0.2)) * n / count, rng.randf_range(34.0, 52.0),
					rng.randf_range(0.85, 1.0)])
			for k in n:
				var h := 0.0
				for peak in peaks:
					h = maxf(h, peak[1] - peak[2] * absf(k - peak[0]))
				if h > 3.0:
					h += 1.2 * sin(k / 4.0 + phase1) + 0.8 * sin(k / 1.9 + phase2)
					# Here and there the flank climbs in terraces: a flat tread, then a ledge of up to three rows
					# that has to be jumped.
					var terraced := float(LEDGE) * floorf(h / LEDGE) + LEDGE * clampf((fposmod(h,
						LEDGE) / LEDGE - 0.4) / 0.2, 0.0, 1.0)
					h = lerpf(h, terraced, smoothstep(0.2, 0.8, 0.5 + 0.5 * sin(k / 29.0 + phase2)))
				out[k] = -maxf(h, 0.0)
		"jungle":
			for k in n:
				out[k] = 2.0 + 1.4 * sin(k / 9.0 + phase1) + 0.8 * sin(k / 4.0 + phase2)
		"castle":
			for k in n:
				out[k] = 1.5 * sin(k / 19.0 + phase1)
		"underground":
			for k in n:
				out[k] = 4.0 * sin(k / 13.0 + phase1) + 1.6 * sin(k / 5.0 + phase2)
		"ashlands":
			for k in n:
				out[k] = 4.0 * sin(k / 11.0 + phase1) + 1.6 * sin(k / 4.5 + phase2)
		"ocean":
			# the floor of the sea, in rows below the plains: rolling between the least and the most (the
			# sea's own surface is a row below the plains)
			for k in n:
				out[k] = (float(SEA_DEPTH_LEAST + 1) + (SEA_DEPTH_MOST - SEA_DEPTH_LEAST)
						* (0.5 + 0.32 * sin(k / 21.0 + phase1) + 0.18 * sin(k / 7.0 + phase2)))
		_:
			for k in n:
				out[k] = 3.0 * sin(k / 17.0 + phase1) + 1.2 * sin(k / 6.5 + phase2)
	# Every biome meets the plains level at both ends.
	for k in n:
		var edge := clampf(float(mini(k, n - 1 - k)) / 12.0, 0.0, 1.0)
		out[k] *= edge if biome != "mountains" else 1.0
	return out


## Smooths a ground line until neighboring columns differ by at most one row, leaving the pinned
## columns where they are.
## No pins at all (an empty array) is allowed.
static func _relax(floor_row: PackedInt32Array, pinned: PackedByteArray,
	limits := PackedByteArray(), offset := 0) -> void:
	for pass_number in 400:
		var changed := false
		for i in range(1, floor_row.size()):
			var most := 1 if limits.is_empty() else limits[offset + i]
			if (pinned.is_empty() or pinned[i] == 0) and absi(floor_row[i] - floor_row[i - 1]) > most:
				floor_row[i] = floor_row[i - 1] + signi(floor_row[i] - floor_row[i - 1]) * most
				changed = true
		for i in range(floor_row.size() - 2, -1, -1):
			var most := 1 if limits.is_empty() else limits[offset + i + 1]
			if (pinned.is_empty() or pinned[i] == 0) and absi(floor_row[i] - floor_row[i + 1]) > most:
				floor_row[i] = floor_row[i + 1] + signi(floor_row[i] - floor_row[i + 1]) * most
				changed = true
		if not changed:
			return


## The ocean's islands, raised out of the sea floor in `offset` (rows from the plains, one for each
## column from the first the ground takes): one in the
## middle and one or two more, each a level top with sides that fall away a row to a column. The
## wizards start on driftwood out at sea, not on islands
## (WorldScenery.lay_sea). Returns the columns of the extra ones, which are where pages lie.
static func _sea_islands(width: int, offset: PackedFloat32Array,
	rng: RandomNumberGenerator) -> Array[int]:
	var bases: Array[int] = [width / 2]
	var flats: Array[Vector2i] = [Vector2i(width / 2, START_FLAT + 1)]  # [middle, half the level top]
	var extra: Array[int] = []
	var wanted := clampi(width / ISLAND_EVERY, 1, ISLANDS_MOST)
	for k in wanted:
		for attempt in 40:
			var at := rng.randi_range(MARGIN + 30, width - MARGIN - 30)
			var clear := true
			for spot in bases + extra:
				clear = clear and absi(at - spot) > 34
			for spot in _starts(width, []):  # and clear of the driftwood the wizards start on
				clear = clear and absi(at - spot) > 14
			if clear:
				extra.append(at)
				flats.append(Vector2i(at, ISLAND_FLAT))
				break
	for flat in flats:
		# the middle island is level with the plains, one of the others may stand a row higher
		var top := 0 if flat.y > ISLAND_FLAT else -rng.randi_range(0, 1)
		for c in range(maxi(flat.x - 80, MARGIN), mini(flat.x + 80, width - MARGIN)):
			var reach := maxi(absi(c - flat.x) - flat.y, 0)
			offset[c - MARGIN] = minf(offset[c - MARGIN], float(top + reach))
	return extra


## What the sea has besides its floor, once the ground is smooth: {"row": its surface, "depth": rows
## from it to the lowest floor, "islands": the columns of the
## extra islands, "wrecks": the columns of the wrecks lying on the floor, "landmarks": where pages
## lie first (mostly the wrecks, a few of the islands)}.
static func _sea_of(floor_row: PackedInt32Array, islands: Array[int], starts: Array[int],
	rng: RandomNumberGenerator) -> Dictionary:
	var lowest := SEA_ROW
	for row in floor_row:
		lowest = maxi(lowest, row)
	var wrecks: Array[int] = []
	var wanted := maxi(3, floor_row.size() / WRECK_EVERY)
	for k in wanted:
		for attempt in 200:
			var at := rng.randi_range(MARGIN + 24, floor_row.size() - MARGIN - 24)
			# a wreck lies in deep water, not on a shoal
			var clear: bool = floor_row[at] >= SEA_ROW + SEA_DEPTH_LEAST - 2
			for spot in wrecks + islands:
				clear = clear and absi(at - spot) > 26
			for spot in starts:
				# (the sea is narrower now, and eight starts leave little room)
				clear = clear and absi(at - spot) > 12
			if clear:
				wrecks.append(at)
				break
	var landmarks: Array[int] = []
	for k in maxi(wrecks.size(), islands.size()):  # mostly wrecks on the floor, an island now and then
		if k < wrecks.size():
			landmarks.append(wrecks[k])
		if k % 3 == 2 and islands.size() > k / 3:
			landmarks.append(islands[k / 3])
		elif k >= wrecks.size() and k < islands.size():
			landmarks.append(islands[k])
	return {"row": SEA_ROW, "depth": lowest - SEA_ROW + 2, "islands": islands, "wrecks": wrecks,
		"landmarks": landmarks}


## The sky: ground nowhere that anyone reaches (SKY_FLOOR_ROW, the same all along), no pools, no
## landmarks. "air" says where a wizard may fly:
## {"top", "bottom": the rows it is held between, "first", "last": the columns}.
static func _build_sky(width: int) -> Dictionary:
	var floor_row := PackedInt32Array()
	floor_row.resize(width)
	floor_row.fill(SKY_FLOOR_ROW)
	var limits := PackedByteArray()
	limits.resize(width)
	limits.fill(1)
	return {"limits": limits, "floor": floor_row,
		"biomes": [{"name": "sky", "a": MARGIN, "b": width - MARGIN - 1}], "ponds": [], "castles": [],
		"castle": -1, "roofed": false, "start": width / 2,
			"craters": [], "mud": [], "thorns": [], "trees": [], "crypts": [], "landmarks": [],
				"starts": _starts(width, [], []), "sea": {},
			"air": {"top": SKY_TOP_ROW, "bottom": SKY_BOTTOM_ROW, "first": MARGIN,
				"last": width - MARGIN - 1}}


## The biome a column is in, as its name.
static func biome_at(surface: Dictionary, column: int) -> String:
	for biome in surface["biomes"]:
		if column >= biome["a"] and column <= biome["b"]:
			return biome["name"]
	return "graveyard"
