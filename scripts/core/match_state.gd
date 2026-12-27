class_name MatchState
extends RefCounted

## What carries from one world of a match to the next (an object the match's host holds, and each
## world is given: see MatchHost). The portal is growing unstable: after a few minutes it collapses,
## and the wizards
## who are left are thrown into a new world, smaller than the last; the last is a small open one
## with nowhere to hide. The pages no one
## has found lie on in the new world; each wizard keeps their own pages and what is left of their
## stamina.

## Each world of a match: how wide it is in tiles and how long the wizards have in it before it
## collapses (0: it does not).
## Each world is one biome (see biome_of): the first three take three of the nine biomes (the portal
## fields, the ocean and the sky count) in an order the seed picks, and the last is open sky.
## Whether it has halls underground depends on the biome (SurfaceGen.has_halls): only the castle and
## the underground do.
const STAGES := [
	{"width": 900, "seconds": 180.0},
	{"width": 560, "seconds": 150.0},
	{"width": 340, "seconds": 120.0},
	{"width": 240, "seconds": 0.0},
]
# the biomes dealt in after the others are shuffled, in the order they were added (see biome_of)
const LATER_BIOMES := ["portals", "ocean", "sky"]
const CASTLE_SHARE := 0.6  # the share of a stage's width that a castle world takes
const JUNGLE_SHARE := 0.095  # ultra-narrow vertical arena dominated by giant world-trees
# (the later, smaller stages would not hold one tree and its boughs)
const JUNGLE_LEAST := 56
# and the underground (owner, 2026-11-21: too wide, wizards were not going down; narrower again
# 2026-11-29: hard to find people and pages): cut through with halls, so it too is built tall
const UNDERGROUND_SHARE := 0.4
# it lays the pages of a world this share of a stage wide, though it is narrower (owner, 2026-11-29:
# narrow it, keep the number of pages)
const UNDERGROUND_PAGES_SHARE := 0.6
# and an open sky (owner, 2026-11-12: too large, twice: it was 1.0, then 0.5): it is open every way,
# up and down as well as along, so the same width is far more room
const SKY_SHARE := 0.35
# and the ocean (owner, 2026-11-15: too large, a wizard went the whole world without seeing anyone:
# swimming is slow and a screen sees little through the water)
const OCEAN_SHARE := 0.5
const HEIGHT := 380  # every world is this deep, in tiles
const MIN_TEST_WIDTH := 160  # the narrowest world a smaller AI-tool match is made
const WARNING := 18.0 # seconds of shaking and a warning before a world collapses

# an AI tool shortens the time in a world by this much (1.0 is the real pace)
var hurry := 1.0
var stage := 0
# an AI tool plays its matches in smaller worlds by this much (tools/ai_ladder.py: four
# wizards in half the room), never under MIN_TEST_WIDTH
var width_scale := 1.0
var seed_base := 0
# for an AI tool: the next match to begin begins in this biome, whatever its seed would deal
var first_biome := ""
# the F1 panel's choice of biome for the world being built, whatever the seed would deal (empty: the
# seed's own)
var forced_biome := ""
var pending := false  # the next world to load carries a match on, rather than starting one
var ledgers: Array[Ledger] = []  # the pages each wizard holds, the player's first
# the snails crawling after someone, to arrive in the middle of the next world (see InvincibleSnail)
var snails: Array[Dictionary] = []
# the level of the wizards in the match about to begin, set by the waiting room's wall (or, in a
# network match, from the players' ratings); 0 until something sets it
var level := 0
# the level the sparring partner plays at, set by the waiting room before the room is entered (0:
# the lowest)
var sparring_level := 0
# the familiar the person had when they walked between the waiting room and the sparring room, so
# the bond goes with them (read and cleared by the room entered; "" for none)
var room_familiar := ""
var duel_wins := 0
var duel_losses := 0
var duel_round := 0
var decoy_hints := 0  # how many times the person has been told to move a decoy with the arrow keys
# the seed the next world is built from (the waiting room's portal sets it before the world loads;
# -1: a random one)
var next_seed := -1
# the player starts at any one of the starting places; the showcase and the AI tools turn this off
# to see
# the same place each time
var random_start := true
# the first world is entered by falling out of a portal; AI tools that need the wizards standing on
# their places turn this off
var arrive_by_portal := true
# the waiting room is the old one, with the dummies and without the sparring court (the showcase
# scenarios try spells on the dummies at fixed places)
var plain_room := false
var winner_look := "wizard"  # set before the epilogue loads: which wizard won
var record_stamp := ""  # the name the logs of this match share (see MatchRecorder.stem_for)
var record_world := 0  # how many of its worlds have been given a name
# the last few records of the kinds that explain a hitch, newest last (see MatchRecorder)
var record_recent: Array = []
# how many of each of those kinds have been written: the performance log reads what happened in a
# window
var record_counts := {}
# the thinking about ways the AI wizards of the match share in each physics tick (see PlanBudget)
var plan_budget := PlanBudget.new(PlanBudget.MATCH_TICK)
# the chance of this match: its seed, and the throw each cast gives (see Dice)
var dice := Dice.new()
var stats := MatchStats.new()  # what the person at this machine did in the match so far
# chant id -> its Spell (MoveWorld.said). Kept with the match host; harmless if it outlives a world,
# as the data behind it is constant.
var chants := {}
var vitals: Array[Dictionary] = []  # each wizard's, in the same order: {"alive", "max", "stamina"}


## The level the wizards of a match play at: the one set in the waiting room, or the usual one.
func current_level() -> int:
	return level if level > 0 else BrainLevel.DEFAULT


## The seed the next world is built from, chosen by chance now if nothing has chosen it.
func settle_seed() -> int:
	if next_seed < 0:
		next_seed = Dice.fresh() % Incantation.seed_count()
	return next_seed


## Starts a match whose first world is built from this seed.
func begin(seed_value: int) -> void:
	stage = 0
	seed_base = seed_value
	pending = false
	forced_biome = first_biome
	first_biome = ""
	ledgers = []
	vitals = []
	snails = []
	record_stamp = ""
	record_world = 0


## What the world being built is like: its size and time from STAGES, its biome, and whether it has
## halls ("caves").
func plan() -> Dictionary:
	return plan_of(stage)


## The biome of the stage the match is on. A forced biome (the F1 panel, an AI tool) is the world
## that is really running, so it wins here as it does in `plan_of`.
func current_biome() -> String:
	return biome_built(stage)


## The same for any stage of this match.
func plan_of(at: int) -> Dictionary:
	var biome := biome_built(at)
	# the last world is all open sky
	var halls := SurfaceGen.has_halls(biome) and at < STAGES.size() - 1
	var plan: Dictionary = STAGES[at].merged({"biome": biome, "caves": halls})
	plan["width"] = _built_width(biome, plan["width"])
	if width_scale != 1.0:
		plan["width"] = maxi(roundi(plan["width"] * width_scale), MIN_TEST_WIDTH)
	return plan


## The biome the world of a stage is built as: the forced one for the stage the match is on, else
## the seed's.
func biome_built(at: int) -> String:
	return forced_biome if forced_biome != "" and at == stage else biome_of(at)


## The biome of a stage of this match: the biomes shuffled by the match's seed, so every machine in
## a match gets the same order and no
## biome comes up twice. The last world is all open sky, so it is one of the biomes that have sky
## and that the match has not been in.
func biome_of(at: int) -> String:
	return biome_for(seed_base, at)


## The biome of a stage of the match that a seed begins: what is worked out from the seed alone, for
## whoever has no match of that seed in hand.
static func biome_for(base: int, at: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = base
	var rest := SurfaceGen.BIOMES.duplicate()
	for later: String in LATER_BIOMES:
		rest.erase(later)
	var order := _shuffled(rest, rng)
	# dealt in at any place, after the rest are shuffled, so the seeds that were already in use keep
	# most of their worlds
	order.insert(rng.randi_range(0, order.size()), "portals")
	# and the ocean and the sky the same way, from a rng of their own, so the draws above (and the last
	# world's below) are the ones they always were
	var late := RandomNumberGenerator.new()
	late.seed = base + 6007
	for later: String in LATER_BIOMES.slice(1):
		# never first: a match always begins in a world that was always there, and the seeds in use keep
		# their first world
		order.insert(late.randi_range(1, order.size()), later)
	if at < STAGES.size() - 1:
		return order[at]
	for biome: String in _shuffled(SurfaceGen.OPEN_BIOMES, rng):
		if not order.slice(0, at).has(biome):
			return biome
	return SurfaceGen.OPEN_BIOMES[0]


static func _shuffled(list: Array, rng: RandomNumberGenerator) -> Array:
	var out := list.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var held: String = out[i]
		out[i] = out[j]
		out[j] = held
	return out


## How many pages each world of this match lays, in order: from its biome and the width it is built
## at (the underground as if wider, see UNDERGROUND_PAGES_SHARE), and the forced biome for a world
## that is forced.
func page_counts() -> Array[int]:
	var out: Array[int] = []
	for at in STAGES.size():
		var biome := biome_built(at)
		var width: int = STAGES[at]["width"]
		out.append(Pages.count_for(biome, roundi(width * UNDERGROUND_PAGES_SHARE)
			if biome == "underground" else _built_width(biome, width)))
	return out


## How wide a world of this biome is built, in tiles, for a stage this wide: some biomes take only a
## share of it.
static func _built_width(biome: String, stage_width: int) -> int:
	match biome:
		"castle":  # built tall, so it takes less width than the rest
			return roundi(stage_width * CASTLE_SHARE)
		"jungle":
			return maxi(roundi(stage_width * JUNGLE_SHARE), JUNGLE_LEAST)
		"underground":
			return roundi(stage_width * UNDERGROUND_SHARE)
		"sky":
			return roundi(stage_width * SKY_SHARE)
		"ocean":
			return roundi(stage_width * OCEAN_SHARE)
	return stage_width


## The pages of each world of this match, and the spare ones, settled by its seed: see
## Pages.allotment.
func page_allotment(wizards: int) -> Dictionary:
	var biomes: Array = []
	for at in STAGES.size():
		biomes.append(biome_built(at))
	return Pages.allotment(seed_base, wizards, page_counts(), biomes)


## The seed of a stage's world: the same for the same match, and not the first world's own.
func seed_for(at: int, count: int) -> int:
	return (seed_base * 7919 + at * 104729 + 13) % count


## The collapse: the next world is the one after this, with these ledgers and vitals, built from a
## seed of its own. Returns that seed.
func advance(held: Array[Ledger], state: Array[Dictionary], count: int) -> int:
	stage += 1
	forced_biome = ""
	pending = true
	ledgers = held
	vitals = state
	return seed_for(stage, count)
