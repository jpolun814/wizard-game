class_name SuiteStage
extends Arena
## A flat stage for the spell and law tests (GitHub issue #62, step 4). It is the waiting room with nothing in it: flat ground the whole
## width, the caster on it, and nothing a test did not put there. No dummies, turret, pond, lava pit, gap, portal, book or spellbook, so a
## rule a test checks is not hidden or changed by what the lab happens to hold.
##
## The stage does not depend on the runner's seed (WIZARD_SEED). The ground is built without the random generator: flat heights and no
## chunks (with chunks, ArenaGen draws their layout from the seed). Every die the stage's match throws is seeded from SEED: the place's
## dice (`state.dice`, which the spells' luck and their branches come from) and the global dice (`Dice.reset`). So a stage test sees the same
## rolls whatever seed the run was started with. A test that needs a different layout sets the geometry it needs in plain view, not a seed.
##
## Open it through SuiteRoom.open(self, "res://tests/support/suite_stage.tscn"). The caster is the `Player` child (the same node the lab
## has), placed where the lab places it.

## How many chunks wide the stage is. A test that needs a different width says so in its own file: the room is not a shared number.
const WIDTH_CHUNKS := 12
## The one seed every die on the stage is thrown from (see the header). Any number; it is pinned so the stage never depends on the run.
const SEED := 1
## Set before the stage is shown (see SuiteRoom.open_node): a rock ceiling over the caster, this many columns either side. Negative means none.
var ceiling_reach := -1
## Set before the stage is shown: a pond of water to the caster's right and a pit of lava to the left, each in a basin dug into the ground
## (as the lab's are). Off by default, so a test that wants no liquid gets none.
var pools := false
## How deep the basins are (in rows), and how far from the caster their nearest column is, and how many columns each spans.
const POOL_ROWS := 3.0
const POOL_NEAR := 6
const POOL_WIDTH := 7
## AI rivals to put in the room, each with its own brain as a match gives one (ArenaSpawns.add_wizard, the public way). They stand on
## either side of the caster, alternating, RIVAL_GAP px apart and nearer the caster than the pools. Zero by default.
var rivals := 0
const RIVAL_GAP := 60.0
## Familiar bottles to lay on the ground, one for each school named (a school's id, as the lab names them), in a row to the caster's right,
## past the pools. Made the way the lab makes its bottles, but not endless: a bond uses the bottle up, as it does in a match.
var bottles := PackedStringArray()
const BOTTLE_FAR := 20  # tiles from the caster to the first bottle: clear of the pools
const BOTTLE_STEP := 4  # tiles between two bottles
## Set before the stage is shown: a hilltop the caster stands on (PLATEAU rows above the flat line, a hill a world can make), with the ground
## falling this many rows per tile going left from SLOPE_FROM tiles left of the caster (0 is flat). The fall stops at ArenaGen.MAX_DIP, the
## lowest a world's ground drops (a deeper ramp draws below the terrain's fill and its polygon is invalid: issue #74). It goes through the same
## ArenaGen build and the same terrain collision (strips per row) a match's ground does. The heights round to whole rows (ArenaGen._top_of).
var slope := 0.0
const SLOPE_FROM := 4  # tiles of flat ground the caster stands on before the slope starts
const PLATEAU := -3.0  # rows above the flat line the caster stands on (a hill; ArenaGen's hills reach about 3.5 rows up)


func _enter_tree() -> void:
	Dice.reset(SEED)  # the global dice too: SuiteRoom.open has just reset them to the runner's seed
	MatchHost.hold_state(self)
	gen.chunk_count = 0  # no chunks: the ground is flat, and nothing is drawn from the seed
	gen.right_wall = ArenaGen.FIRST_COL + ArenaGen.CHUNK_WIDTH * WIDTH_CHUNKS
	add_to_group(&"gate_source")


## The ground: flat at every column, with the walls at both ends (ArenaGen's own walls and ground, built from zero heights).
func _build_map() -> Variant:
	var heights := PackedFloat32Array()
	heights.resize(gen.right_wall - ArenaGen.FIRST_COL)  # all zeros: level ground
	if pools:
		for lava in [false, true]:
			var span := _pool_span(lava)
			for col in range(span.x, span.y + 1):
				heights[col - ArenaGen.FIRST_COL] = POOL_ROWS  # the basin: dug down from the ground line, as the lab digs its pit
	if slope > 0.0:
		var caster := floori(player.global_position.x / float(ArenaGen.TILE))
		var from := caster - SLOPE_FROM
		for col in range(from, caster + SLOPE_FROM + 1):
			heights[col - ArenaGen.FIRST_COL] = PLATEAU  # the hilltop under the caster and four tiles either side
		for col in range(ArenaGen.FIRST_COL, from):
			heights[col - ArenaGen.FIRST_COL] = minf(PLATEAU + slope * float(from - col), ArenaGen.MAX_DIP)  # down to the left, to the world's limit
		player.position.y += PLATEAU * float(ArenaGen.TILE)  # the caster starts over the hilltop, as it starts over the flat ground (0 rows)
	var cells: Dictionary = gen.build(_rng, heights)
	if ceiling_reach >= 0:
		# a slab of rock overhead, the width of `ceiling_reach` columns either side of the caster (Icicles hang from one)
		var caster_column := floori(player.global_position.x / float(ArenaGen.TILE))
		for col in range(caster_column - ceiling_reach, caster_column + ceiling_reach + 1):
			for row in [-3, -2]:
				cells[Vector2i(col, row)] = ArenaGen.STONE
	return cells


## The pools are made once the room is built, at the point a match makes its own ponds (Arena._begin_encounter), each over its basin.
func _begin_encounter(_camera: Camera2D) -> void:
	if pools:
		for lava in [false, true]:
			var span := _pool_span(lava)
			var pond := Pond.new()
			pond.lava = lava
			pond.width = (span.y - span.x + 1) * float(ArenaGen.TILE)
			pond.depth = POOL_ROWS * ArenaGen.TILE + 16.0
			pond.position = Vector2(span.x * float(ArenaGen.TILE), ArenaGen.GROUND_Y)
			pond.ground = _ground
			add_child(pond)
	for i in rivals:
		var side := 1.0 if i % 2 == 0 else -1.0
		var x := player.global_position.x + side * RIVAL_GAP * (i / 2 + 1)
		var feet := ground_below(Vector2(x, 0.0))  # on the ground, as a match's wizards stand (not at the caster's height)
		ArenaSpawns.add_wizard(self, player.look, feet)
	for i in bottles.size():
		var bottle := FamiliarBottle.new()
		bottle.school = bottles[i]
		bottle.endless = false
		bottle.name = "StageBottle%d" % i  # the same on every machine
		var x := player.global_position.x + float(BOTTLE_FAR + i * BOTTLE_STEP) * float(ArenaGen.TILE)
		bottle.home = ground_below(Vector2(x, 0.0))
		bottle.rate = 0.0
		bottle.position = bottle.home
		add_child(bottle)


## The columns a pool spans: lava to the caster's left, water to its right, never over the caster's own column.
func _pool_span(lava: bool) -> Vector2i:
	var caster_column := floori(player.global_position.x / float(ArenaGen.TILE))
	if lava:
		return Vector2i(caster_column - POOL_NEAR - POOL_WIDTH + 1, caster_column - POOL_NEAR)
	return Vector2i(caster_column + POOL_NEAR, caster_column + POOL_NEAR + POOL_WIDTH - 1)


## The brains of the rivals read the gates about them from this node (the group `gate_source`, which the stage joins). The stage has no
## gates, so it answers with none: the same methods the lab answers with, each over an empty room.
func closed_gates() -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	return none


func crossings() -> Array[Dictionary]:
	var none: Array[Dictionary] = []
	return none


func gate_target(entry: Dictionary) -> Vector2:
	return Vector2(entry["outside"] * ArenaGen.TILE)  # (never asked on the stage: there are no gates to ask about)


## The place's seed is pinned (see the header), so `state.dice` and everything drawn from it are the same on every run.
func _seed_of_place() -> int:
	return SEED
