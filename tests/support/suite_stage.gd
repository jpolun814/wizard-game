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
	if not pools:
		return
	for lava in [false, true]:
		var span := _pool_span(lava)
		var pond := Pond.new()
		pond.lava = lava
		pond.width = (span.y - span.x + 1) * float(ArenaGen.TILE)
		pond.depth = POOL_ROWS * ArenaGen.TILE + 16.0
		pond.position = Vector2(span.x * float(ArenaGen.TILE), ArenaGen.GROUND_Y)
		pond.ground = _ground
		add_child(pond)


## The columns a pool spans: lava to the caster's left, water to its right, never over the caster's own column.
func _pool_span(lava: bool) -> Vector2i:
	var caster_column := floori(player.global_position.x / float(ArenaGen.TILE))
	if lava:
		return Vector2i(caster_column - POOL_NEAR - POOL_WIDTH + 1, caster_column - POOL_NEAR)
	return Vector2i(caster_column + POOL_NEAR, caster_column + POOL_NEAR + POOL_WIDTH - 1)


## The place's seed is pinned (see the header), so `state.dice` and everything drawn from it are the same on every run.
func _seed_of_place() -> int:
	return SEED
