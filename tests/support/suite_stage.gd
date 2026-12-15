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

## How many chunks wide the stage is. The lab is 12; a test's caster and rivals need a little room either side.
const WIDTH_CHUNKS := 12
## The one seed every die on the stage is thrown from (see the header). Any number; it is pinned so the stage never depends on the run.
const SEED := 1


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
	return gen.build(_rng, heights)


## The place's seed is pinned (see the header), so `state.dice` and everything drawn from it are the same on every run.
func _seed_of_place() -> int:
	return SEED
