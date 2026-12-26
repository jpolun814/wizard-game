class_name Pages
extends RefCounted

## The pages of the game: a few spells to start each wizard with (see deal), and a page for each of
## the rest lying somewhere on the map.
## What a wizard holds is their Ledger. A page is a spell's name, or "chant:" and a chant's id (the
## Mark and the Return share one page,
## the Mark's).
##
## Where they lie: three lie in the open near the start, the rest spread through the world.

## What every wizard starts with: one spell to attack, one to move, one to defend and one way to
## heal, each drawn by chance from its own list, and the
## incantation of the rift. Every spell in these lists works alone.
const ATTACKS := ["Ignite", "Fire Breath", "Spark", "Frostbolt", "Stonefall", "Spore Puff",
	"Firewall", "Stalagmite", "Bramble", "Flytrap",
		"Barbs", "Pebble", "Hailstorm", "Thorn Whip", "Insect Plague", "Flaming Sphere", "Thunderclap",
			"Raise Dead",
		"Eldritch Blast", "Hemorrhage", "Supernova", "Scythe", "Lodestone", "Fireworks", "Bat Swarm",
		"Slam"]
## The attacks a wizard can start with (see deal): the ones that are worth a first page alone.
## Harsher spells (Supernova, Flaming Sphere) and weaker ones
## (Hailstorm, Thorn Whip) are found, not dealt.
const RANGED := ["Ignite", "Fire Breath", "Spark", "Frostbolt", "Stonefall", "Barbs", "Pebble",
	"Eldritch Blast", "Spore Puff", "Scythe", "Insect Plague", "Hemorrhage", "Lodestone",
		"Fireworks", "Bat Swarm", "Slam"]
const MOVES := ["Shadow Step", "Push", "Liana", "Geyser", "Updraft", "Tornado",
	"Rocket Jump", "Featherfall", "Tide Surf"]
const DEFENCES := ["Barrier", "Decoy", "Stone Wall", "Smoke Screen", "Gust", "Eclipse", "Sneak",
	"Blizzard", "Ice Prison", "Mudslide", "Silence", "Crimson Veil", "Obsidian Armor", "Octopus"]
## The ways to heal a wizard may start with (owner, 2026-11-22: every wizard starts with at least
## one, and not every wizard with the long chant): the quick ones and the ones
## that go on over time, one dealt to each, as many as there are wizards in a match (eight). The
## long chants and the risky ones (Restoration, Long Rest, Second Chance and Gamble) are found, not
## dealt.
const HEALS := ["chant:mending", "chant:rest", "chant:recovery", "chant:stitch", "Cauterize",
	"Breathe", "Mud Mask", "Healing Spring", "Berry Bush"]
## What a wizard is dealt of each kind, in the order of the lists in `deal`: an attack, a way to
## move, a defense and a heal.
const EACH := [1, 1, 1, 1]
## The incantation every wizard starts with, whatever else: the Rift.
const CHANTS := ["chant:rift"]
## The spells that light the dark, by the game's own lighting: four that are a light (a Flare, a
## Glowcap, a Moonbeam, Dancing Lights), Fire Breath (it carries a light), and
## the three that are a fire (Ignite's ball, a Firewall, a Flaming Sphere), since `World` lights
## every fire while it burns. Ten (Spark and Jolt flash the whole screen like lightning, owner
## 2026-11-22; Supernova glows greatly but is not counted), enough for the eight seats of a match.
const LIGHT_MAKERS := ["Flare", "Glowcap", "Moonbeam", "Dancing Lights", "Fire Breath", "Ignite",
	"Firewall", "Flaming Sphere", "Spark", "Jolt"]
## The worlds that are dark where the wizards start, so each of them starts with a page that lights
## it (owner, 2026-11-22).
const DARK_START := ["underground"]
## How many pages lie in a world of each biome, in a world 1000 tiles wide: the ones with little
## height to spread through (a volcano's
## slopes, the portal fields) hold fewer than those with room to climb or dig. Smaller worlds hold
## fewer (see count_for). The pages that
## are not laid are simply not in that world: nothing carries over. Which pages each world lays is
## settled when the match begins (see allotment).
const PER_WORLD := {"graveyard": 16, "mountains": 16, "jungle": 18, "ashlands": 12, "castle": 18,
	"underground": 20, "portals": 10, "ocean": 14, "sky": 14}
const LEAST := 6  # however small the world
# Copies (owner, 2026-12-13): a world lays this share of its unique pages again, as copies of spells
# drawn from every spell it can use. One copy in every STACK_EVERY pages is a stack:
# STACK_SIZE copies lying fanned on one spot. A copy with no spot left is dropped (see _lay_copies).
const COPY_SHARE := 1.0
const STACK_SIZE := 3
# The caves are deep and hard to search, so they lay this many copies for each unique page instead
# (owner, 2026-12-23: more pages scattered about the caves).
const CAVE_COPY_SHARE := 2.0
# A reader with a familiar draws from its school this share of the time (owner, 2026-12-23; it
# was a quarter). The rest of the draw is as it was.
const FAMILIAR_ODDS := 0.4
const STACK_EVERY := 10.0
# added to the match's seed for the copies' own dice (drawn after the uniques)
const COPY_SEED := 12289
## Which pages a world is likely to lay (owner, 2026-11-21): a page's weight in the draw for that
## world. A key is a spell's name, a chant's page ("chant:id") or
## "school:" and a school; the spell's own entry beats its school's, and a page with none weighs 1.
## The Deep is dark, so light is found there; the others lean
## gently to the school that fits the place. Weight is a lean and not a promise: the draw is still
## chance, and a page may lie in any world.
## Worlds with no water in them (a pond or a flood gate): a spell that works on water has nothing to
## work on there.
## The schools a familiar can come from (the ids SpellData uses).
const SCHOOLS := ["Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood"]
const DRY := ["graveyard", "mountains", "ashlands", "portals", "sky"]
const NEEDS_CEILING := ["Icicles"]
const NEEDS_WATER :=["Lily Pads"]  # (Frost Bridge freezes ground too, so it is needed nowhere)
const LEAN := {
	"underground": {"Flare": 6.0, "Glowcap": 6.0, "Moonbeam": 6.0, "Dancing Lights": 6.0,
		"chant:darkvision": 6.0, "Fire Breath": 3.0, "Ignite": 3.0, "Firewall": 3.0,
		"Flaming Sphere": 3.0, "Supernova": 2.0, "Spark": 2.0, "school:Earth": 1.5},
	"ashlands": {"school:Fire": 2.0},
	"mountains": {"school:Water": 1.5, "school:Air": 1.5},
	"jungle": {"school:Flora": 2.0},
	"graveyard": {"school:Blood": 2.0, "school:Shadow": 1.5},
	"castle": {"school:Earth": 1.5, "school:Shadow": 1.5},
	"ocean": {"school:Water": 2.0},
	"sky": {"school:Air": 2.0},
}
const MIN_APART := 40  # columns between two pages lying out in the open of a world with no halls
# columns to each side of a sunken wreck's middle that its hulls stand over
const WRECK_HALF := 9
# pages that lie out in the open near the start, so the first one is found within a minute
const ON_SURFACE := 3
## Where in a castle they lie: a column from its west end, and the height of the floor in rows (the
## cellar's is below the ground, so negative).
## Deepest and highest first, then the middle floors, so the few of a small match go to the places
## hardest to reach.
const CASTLE_SPOTS := [Vector2i(76, 44), Vector2i(15, -11), Vector2i(7, 44), Vector2i(65, -11),
	Vector2i(50, 33), Vector2i(32, -11), Vector2i(24, 33), Vector2i(33, 22), Vector2i(59, 22),
	Vector2i(7, 11), Vector2i(76, 11), Vector2i(50, 22), Vector2i(24, 11), Vector2i(59, 33)]

## How many pages lie in a world of this biome and width in tiles.
static func count_for(biome: String, width: int) -> int:
	var base: int = PER_WORLD.get(biome, 14)
	return maxi(LEAST, roundi(base * (0.4 + 0.6 * clampf(width / 1000.0, 0.0, 1.0))))


## Settles, when a match begins, which pages lie in which world of it. The wizards are dealt their
## own starting pages (see deal), and each world is
## given pages of its own from the others, no page in two places, so no page can lie in a world once
## a wizard holds it and no two wizards
## start alike. Some pages are given to no one. `counts` is how many pages each world lays, in
## order, and `biomes` (the same length, or empty for no leaning)
## the biome of each, whose LEAN makes some pages likelier there. Returns {"worlds": a list of pages
## for each world, "spare": the pages given to no one}.
static func allotment(match_seed: int, wizards: int, counts: Array[int],
	biomes: Array = []) -> Dictionary:
	var dealt := deal(match_seed + 31, wizards, EACH, biomes[0] if not biomes.is_empty() else "")
	var pool: Array[String] = []
	for page in every():
		if not dealt.any(func(ledger: Ledger) -> bool: return ledger.knows(page)):
			pool.append(page)
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed + 8191
	_shuffle(pool, rng)
	var worlds: Array = []
	for k in counts.size():
		var mine: Array[String] = []
		var biome: String = biomes[k] if k < biomes.size() else ""
		var lean: Dictionary = LEAN.get(biome, {})
		var banned := unusable_in(biome)
		var fit: Array[String] = []  # the pages that can be used there
		for page in pool:
			if not banned.has(page):
				fit.append(page)
		if lean.is_empty():
			mine.assign(fit.slice(0, mini(counts[k], fit.size())))
		else:
			mine.assign(_leaning_draw(fit, counts[k], lean, rng))
		for page in mine:
			pool.erase(page)
		worlds.append(mine)
	# Copies are drawn after every unique page, from their own dice, so the unique pages do not move.
	# A copy is a string: "copy:" + spell for a single, "stack:" + spell for one of a stack
	# (stacks first).
	var copy_rng := RandomNumberGenerator.new()
	copy_rng.seed = match_seed + COPY_SEED
	for k in worlds.size():
		var biome: String = biomes[k] if k < biomes.size() else ""
		var banned := unusable_in(biome)
		var drawn: Array[String] = []
		for name: String in SpellData.spells.keys():
			if not banned.has(name):
				drawn.append(name)
		drawn.sort()
		var unique: int = worlds[k].size()
		var copies := roundi((CAVE_COPY_SHARE if biome == "underground" else COPY_SHARE) * unique)
		var stacks := mini(maxi(1, floori((unique + copies) / STACK_EVERY)), copies / STACK_SIZE)
		var made: Array[String] = []
		for s in stacks:
			made.append("stack:" + drawn[copy_rng.randi() % drawn.size()])
		for s in copies - stacks * STACK_SIZE:
			made.append("copy:" + drawn[copy_rng.randi() % drawn.size()])
		worlds[k].append_array(made)
	var spare: Array[String] = []
	spare.assign(pool)
	return {"worlds": worlds, "spare": spare}


## Whether an allotted entry is a copy ("copy:" or "stack:" prefix), not a unique page.
static func is_copy(entry: String) -> bool:
	return entry.begins_with("copy:") or entry.begins_with("stack:")


## The pages that can never lie in a world of this biome, because they could not be used there
## (owner, 2026-11-21): the sky has no ground, so what needs ground
## or carries a wizard through the air is left out of it (the same lists as `SpellLimits`, which
## refuses them there), and a world with no water holds no page that works on water.
static func unusable_in(biome: String) -> Array:
	var out: Array = []
	if biome == "sky":
		out.append_array(SpellLimits.NEEDS_GROUND)
		out.append_array(SpellLimits.NOT_NEEDED_IN_THE_AIR)
	if DRY.has(biome):
		out.append_array(NEEDS_WATER)
	if SurfaceGen.OPEN_BIOMES.has(biome):  # no roof to hang from (owner, 2026-11-21)
		out.append_array(NEEDS_CEILING)
	return out


## `count` pages from the pool, each likelier the heavier its weight (a draw without putting back: a
## page's score is a random number raised to
## one over its weight, and the highest scores are taken).
static func _leaning_draw(pool: Array[String], count: int, lean: Dictionary,
	rng: RandomNumberGenerator) -> Array[String]:
	var scored: Array = []
	for page in pool:
		scored.append([pow(maxf(rng.randf(), 0.0001), 1.0 / weight_of(page, lean)), page])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array[String] = []
	for k in mini(count, scored.size()):
		out.append(scored[k][1])
	return out


## How heavily a page weighs in a draw with this lean: its own entry, else its school's, else 1.
static func weight_of(page: String, lean: Dictionary) -> float:
	if lean.has(page):
		return lean[page]
	var spell: Spell = SpellData.spells.get(page)
	if spell != null and lean.has("school:" + spell.school):
		return lean["school:" + spell.school]
	return 1.0


## Deals each wizard their starting pages, the same way for the same seed. Wizards are given
## different spells where the lists are long enough
## (a list shorter than the wizards repeats), so a wizard's starter spell is theirs alone, with no
## page of it on the map for another to find.
static func deal(seed_value: int, wizards: int, each := EACH, first_biome := "") -> Array[Ledger]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var shuffled := []
	for list: Array in [RANGED, MOVES, DEFENCES, HEALS]:
		var copy := list.duplicate()
		_shuffle(copy, rng)
		shuffled.append(copy)
	var hands: Array = []
	for k in wizards:
		var starters := []
		for kind in shuffled.size():
			var copy: Array = shuffled[kind]
			# (each wizard takes its own run of the shuffled list, so no two are dealt the same page while
			# the list holds out)
			for j in int(each[kind]):
				starters.append(copy[(k * int(each[kind]) + j) % copy.size()])
		hands.append(starters)
	# a wizard that has no light is given one that no one else holds, so no page lies in two hands (one
	# each: a seat of eight needs eight)
	if DARK_START.has(first_biome):
		var free: Array = (LIGHT_MAKERS.filter(func(page: String) -> bool:
				return not hands.any(func(hand: Array) -> bool: return hand.has(page))))
		for k in wizards:
			if (not (hands[k] as Array).any(func(page: String) -> bool: return LIGHT_MAKERS.has(page))
					and not free.is_empty()):
				hands[k].append(free.pop_front())
	var out: Array[Ledger] = []
	for starters: Array in hands:
		starters.append_array(CHANTS)
		out.append(Ledger.of(starters))
	return out


## Ledgers with nothing in them, one for each wizard: nobody starts a match with a spell (see
## cluster_of for where the pages they would
## have been dealt lie instead).
static func start_empty(wizards: int) -> Array[Ledger]:
	var out: Array[Ledger] = []
	for k in wizards:
		out.append(Ledger.new())
	return out


## What the wizards of a match start with (and lie as the clusters at their spawns): `deal`, with a
## light for each if the first world (`first_biome`) is dark.
static func starting_deal(match_seed: int, wizards: int, first_biome := "") -> Array[Ledger]:
	return deal(match_seed + 31, wizards, EACH, first_biome)


## The pages that lie in a cluster by the spawn of a seat, in the first world of a match: the ones
## the seat would have been dealt (see deal).
static func cluster_of(match_seed: int, seat: int, wizards: int,
	first_biome := "") -> Array[String]:
	var out: Array[String] = []
	out.assign(starting_deal(match_seed, wizards, first_biome)[seat].pages.keys())
	return out


## Every page there is.
static func every() -> Array[String]:
	var out: Array[String] = []
	for spell in SpellData.spells:
		out.append(spell)
	for id in RitualInput.RITUALS:
		out.append("chant:" + id)
	return out


## The closest to any page or bell that a thing may lie, in tiles. A copy keeps CaveSpots.GAP off
## them all, and one with no such place is dropped: copies that don't fit a world are dropped, with
## no crowding (owner; docs/handoff/32_charging_and_levels.md). A unique page or a bell is never
## dropped, so in a world too full it may lie as close as the pages of a cluster do. Uniques and
## bells take their places first, so a copy never costs one its room. Every way of laying asks here
## but the castles', whose fixed places (CASTLE_SPOTS) are all farther apart than CaveSpots.GAP.
static func least_gap(a_copy: bool) -> float:
	return CaveSpots.GAP if a_copy else float(WorldPages.CLUSTER_GAP)


## A page's name as the reader sees it.
static func title_of(page: String) -> String:
	if page.begins_with("chant:"):
		return RitualInput.RITUALS[page.trim_prefix("chant:")]["name"]
	return page


## Where each page lies: [{"page", "room": 0, and a place: "x", "cave", "castle" or "perch"}], from
## the graph and a rng. The pages the wizards start with are left off the map.
## `allotted` is the world's own pages from the match's allotment; without it every page no one was
## dealt lies in the world.
static func plan(
	graph: WorldGraph,
	rng: RandomNumberGenerator,
	dealt: Array[Ledger],
	allotted: Array = []
) -> Array:
	var rest := _pages_to_lay(dealt, allotted)  # what is still to be laid
	var copies: Array[String] = []
	for entry: String in allotted:
		if is_copy(entry):
			copies.append(entry)
	var placed := []
	_shuffle(rest, rng)
	var castles: Array = graph.surface["castles"]
	# none lie out of doors in the castle world, which has no out of doors, or by a column in the sky,
	# which has no ground
	var outdoors: Array[int] = []
	if castles.is_empty() and (graph.surface["air"] as Dictionary).is_empty():
		# late in a match few pages are left
		outdoors = _surface_columns(graph, mini(ON_SURFACE, rest.size()))
	for column in outdoors:
		placed.append({"page": rest.pop_back(), "room": 0, "x": column})  # room 0 is the surface
	# the pages up in the castles are shared out among them, one to a castle before any has a second;
	# in the castle world they all lie there
	if not castles.is_empty():
		for k in rest.size():
			var castle_at: int = castles[k % castles.size()]
			var spot: Vector2i = CASTLE_SPOTS[(k / castles.size()) % CASTLE_SPOTS.size()]
			placed.append({"page": rest.pop_back(), "room": 0, "castle": spot, "castle_x": castle_at})
	var caves := graph.rooms.any(func(room: Dictionary) -> bool: return not room.has("surface"))
	# The bells of the familiars come before the copies, so a copy is the one dropped for lack of a
	# spot, never a bell (33_familiars.md). They are laid by the same rule as the copies.
	var lays: Array[String] = _bell_names(rng)
	lays.append_array(copies)
	# a world with no caves: some lie at the landmarks (a volcano's rim, a mountain's top), the rest
	# out in the open, spread along it
	if not caves:
		if not (graph.surface["air"] as Dictionary).is_empty():
			_lay_in_the_sky(graph, rest, lays, placed, rng)
			return placed
		_lay_in_the_open(graph, rest, outdoors, placed)
		if not (graph.surface["trees"] as Array).is_empty():
			# among great trees everything may lie anywhere: all take their places from one set
			while not rest.is_empty():
				placed.append({"page": rest.pop_back(), "room": 0, "x": 0})
			for entry_name in lays:
				_add_copy(placed, entry_name, {"room": 0, "x": 0})
			_lay_about_the_trees(graph, placed)
			return placed
		_lay_copies(graph, lays, placed)
		return placed
	if castles.is_empty():
		_lay_in_the_caves(graph, rest, lays, placed, rng)
	else:
		_lay_copies_in_castles(castles, lays, placed)  # (the uniques are all up in the castles)
	return placed


## The pages, then the bells and copies, scattered about the cave floors (see CaveSpots).
static func _lay_in_the_caves(graph: WorldGraph, rest: Array[String], lays: Array[String],
	placed: Array, rng: RandomNumberGenerator) -> void:
	var spots: Array[Vector2i] = graph.surface["cave_spots"]
	var gaps := _gaps(rest, lays)
	var tiles := CaveSpots.scatter(spots, gaps, rng)
	var kept := gaps.count(least_gap(false))  # (what is never dropped)
	if tiles.size() < kept:
		push_warning("The caves have room for %d of %d" % [tiles.size(), kept])
	for tile in tiles:
		_set_down(rest, lays, placed, {"room": 0, "cave": tile})


## The sky has no ground and is flown all over: what lies in it is kept apart by its distance in the
## air, not by columns. "perch" is where one hangs at the start, in pixels.
static func _lay_in_the_sky(graph: WorldGraph, rest: Array[String], lays: Array[String],
	placed: Array, rng: RandomNumberGenerator) -> void:
	var tile := float(ArenaGen.TILE)
	for spot in CaveSpots.scatter(_sky_spots(graph), _gaps(rest, lays), rng):
		_set_down(rest, lays, placed,
			{"room": 0, "x": spot.x, "perch": Vector2(spot.x + 0.5, spot.y + 1) * tile})


## Every tile of the sky where a page may hang (it is the tile's floor that is its place): anywhere
## a wizard flies, off the sides and the ends.
static func _sky_spots(graph: WorldGraph) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var tile := float(ArenaGen.TILE)
	var air: Dictionary = graph.surface["air"]
	var side := ceili(FallingPage.SIDE_INSET / tile)
	var top := ceili((FallingPage.END_INSET + PagePickup.FLOAT) / tile)
	var bottom := floori((PagePickup.FLOAT - FallingPage.END_INSET) / tile)
	for column in range(air["first"] + side, air["last"] + 1 - side):
		for row in range(air["top"] + top - 1, air["bottom"] + bottom):
			out.append(Vector2i(column, row))
	return out


## least_gap for each thing still to be laid, in the order _set_down lays them.
static func _gaps(rest: Array[String], lays: Array[String]) -> Array[float]:
	var out: Array[float] = []
	for entry_name: String in rest + lays:
		out.append(least_gap(is_copy(entry_name)))
	return out


## The next page to lie at a place, or once they are all down, the next bell or copy.
static func _set_down(rest: Array[String], lays: Array[String], placed: Array,
	where: Dictionary) -> void:
	if not rest.is_empty():
		var entry := {"page": rest.pop_back()}
		entry.merge(where)
		placed.append(entry)
	else:
		_add_copy(placed, lays.pop_front(), where)


## In a world of great trees pages and bells lie on the branches or on the ground, each as far
## from the rest as the places allow, and none where a wizard starts: "perch" is where one lies, in
## pixels. Where the places among the trees leave a unique page or a bell no room, it takes one
## between them; a copy never does. Uses no dice.
static func _lay_about_the_trees(graph: WorldGraph, placed: Array) -> void:
	var tile := float(ArenaGen.TILE)
	var among := _places_among_trees(graph)
	var between: Array[Vector2] = []  # found when first wanted
	var looked := false
	var taken: Array[Vector2] = []
	for entry: Dictionary in placed.duplicate():
		var copy: bool = entry.get("copy", false) or entry.get("stack", false)
		var least := tile * least_gap(copy)
		var free := among
		var at := _farthest_place(free, taken)
		if at < 0 or _room_at(free[at], taken) < least:
			if not looked:
				between = _places_between(graph, taken)
				looked = true
			var other := _farthest_place(between, taken)
			if other >= 0 and (at < 0 or _room_at(between[other], taken) > _room_at(free[at], taken)):
				free = between
				at = other
		if at < 0 or (copy and _room_at(free[at], taken) < least):
			if not copy:
				push_warning("The trees have no place for %s" % entry.get("bell", entry["page"]))
			placed.erase(entry)
			continue
		var spot := free[at]
		free.remove_at(at)
		taken.append(spot)
		entry["perch"] = spot
		entry["x"] = floori(spot.x / tile)


## How far a place is from the nearest of those taken, in pixels.
static func _room_at(spot: Vector2, taken: Array[Vector2]) -> float:
	var gap := 1.0e9
	for other in taken:
		gap = minf(gap, spot.distance_to(other))
	return gap


## Which of the places has the most room, the first on a tie; -1 when there is none.
static func _farthest_place(places: Array[Vector2], taken: Array[Vector2]) -> int:
	var best := -1
	var best_gap := -1.0
	for index in places.size():
		var gap := _room_at(places[index], taken)
		if gap > best_gap:
			best_gap = gap
			best = index
	return best


## Every place among the trees where something may lie, in pixels: on the boughs and on the ground,
## away from where the wizards start.
static func _places_among_trees(graph: WorldGraph) -> Array[Vector2]:
	var tile := float(ArenaGen.TILE)
	var floors: PackedInt32Array = graph.surface["floor"]
	var trees: Array = graph.surface["trees"]
	var all: Array[Vector2] = []
	for tree: Dictionary in trees:
		var column: int = tree["column"]
		for lie in JungleTree.lies(tree):
			all.append(Vector2((column + lie.x + 0.5) * tile, floors[column] * tile + 2.0 - lie.y))
	for column in JungleTree.ground_columns(trees, floors.size()):
		if not in_the_way(graph, column):
			all.append(Vector2((column + 0.5) * tile, floors[column] * tile + 2.0))
	var stacks: Array = graph.surface.get("wizard_spots", {}).values()
	return all.filter(func(spot: Vector2) -> bool:
		return stacks.all(func(stack: Vector2) -> bool: return stack.distance_to(spot) > tile * 4))


## The places between those among the trees, for a narrow jungle whose pools leave too few of them:
## any column of the ground out of the water, out of pits and off the trunks (a pool's banks are
## dry, and serve), and then anywhere along the boughs, clear of what lies already and of where
## wizards start. Whether one has room enough for what is to lie there is its asker's to see.
static func _places_between(graph: WorldGraph, taken: Array[Vector2]) -> Array[Vector2]:
	var tile := float(ArenaGen.TILE)
	var floors: PackedInt32Array = graph.surface["floor"]
	var trees: Array = graph.surface["trees"]
	var spots: Array[Vector2] = []
	for column in range(SurfaceGen.MARGIN + 1, floors.size() - SurfaceGen.MARGIN - 1):
		if not in_the_way(graph, column, 0) and JungleTree.off_the_trunks(trees, column):
			spots.append(Vector2((column + 0.5) * tile, floors[column] * tile + 2.0))
	for tree: Dictionary in trees:
		var column: int = tree["column"]
		for lie in JungleTree.decks(tree):
			spots.append(Vector2((column + lie.x + 0.5) * tile,
				floors[column] * tile + 2.0 - lie.y))
	var near := tile * least_gap(false)
	var held: Array = graph.surface.get("wizard_spots", {}).values() + taken
	var out: Array[Vector2] = []
	for spot in spots:
		if held.all(func(other: Vector2) -> bool: return other.distance_to(spot) >= near):
			out.append(spot)
			held.append(spot)
	return out


## One familiar's bell for each school and one more, its school picked by the plan's own rng (so
## the same seed lays the same bells). Named "bell:" and the school, as copies are "copy:".
static func _bell_names(rng: RandomNumberGenerator) -> Array[String]:
	var out: Array[String] = []
	for school in SCHOOLS:
		out.append("bell:" + school)
	out.append("bell:" + SCHOOLS[rng.randi() % SCHOOLS.size()])
	return out


## The copies of a world with no caves, after its unique pages. Stacks come first.
## Uses no dice: the order is fixed by the allotment.
static func _lay_copies(graph: WorldGraph, copies: Array[String], placed: Array) -> void:
	if copies.is_empty():
		return
	var castles: Array = graph.surface["castles"]
	if not castles.is_empty():
		_lay_copies_in_castles(castles, copies, placed)
		return
	_lay_copies_in_the_open(graph, copies, placed)


## A copy's entry: its page, its place (the keys of `where`), and whether it is one of a stack.
static func _add_copy(placed: Array, entry_name: String, where: Dictionary) -> void:
	if entry_name.begins_with("bell:"):
		var bell := {"page": "", "bell": entry_name.get_slice(":", 1), "copy": false, "stack": false}
		bell.merge(where)
		placed.append(bell)
		return
	var is_stack := entry_name.begins_with("stack:")
	var entry := {"page": entry_name.get_slice(":", 1), "copy": not is_stack, "stack": is_stack}
	entry.merge(where)
	placed.append(entry)


## The castle world's copies: the castle spots (castle column and spot) the uniques did not take,
## in the same order the uniques took them.
static func _lay_copies_in_castles(castles: Array, copies: Array[String], placed: Array) -> void:
	var taken := {}
	for entry: Dictionary in placed:
		if entry.has("castle"):
			taken[str([entry["castle_x"], entry["castle"]])] = true
	var open_spots := []
	for k in castles.size() * CASTLE_SPOTS.size():
		var castle_at: int = castles[k % castles.size()]
		var spot: Vector2i = CASTLE_SPOTS[(k / castles.size()) % CASTLE_SPOTS.size()]
		if not taken.has(str([castle_at, spot])):
			open_spots.append([castle_at, spot])
	for entry_name in copies:
		if open_spots.is_empty():
			break  # every castle spot is taken: the rest are dropped
		var where: Array = open_spots.pop_front()
		_add_copy(placed, entry_name, {"room": 0, "castle": where[1], "castle_x": where[0]})


## A world with no caves: its bells and copies lie out in the open, on the columns the uniques did
## not take, as far from every page as the ground allows, never on a pool, a pit or a thicket, and
## no nearer to one than least_gap (not the MIN_APART the uniques keep). The lowest column wins a
## tie, so no dice are used.
static func _lay_copies_in_the_open(graph: WorldGraph, copies: Array[String],
	placed: Array) -> void:
	var taken: Array[int] = []
	for entry: Dictionary in placed:
		if entry.has("x"):
			taken.append(entry["x"])
	var first := SurfaceGen.MARGIN + 6
	var last: int = graph.size.x - SurfaceGen.MARGIN - 6
	for entry_name in copies:
		var best := _farthest_column(taken, range(first, last), graph,
			least_gap(is_copy(entry_name)))
		if best < 0:
			break  # no column is left for it, nor for the copies after it: they are dropped
		_add_copy(placed, entry_name, {"room": 0, "x": best})
		taken.append(best)


## The column of those given that is farthest from every taken column, the lowest on a tie. A column
## nearer than `apart` to one, or in the way of a pond or thicket, is never chosen. -1 when none is
## left.
static func _farthest_column(taken: Array[int], columns, graph: WorldGraph, apart: float) -> int:
	var best := -1
	var best_gap := -1.0
	for column: int in columns:
		if (not _far_from(column, taken, ceili(apart)) or in_the_way(graph, column)
				or _in_a_wreck(graph, column)):
			continue
		var gap := 1.0e9
		for other in taken:
			gap = minf(gap, float(absi(column - other)))
		if gap > best_gap:
			best_gap = gap
			best = column
	return best


## The pages this world lays: its own from the match's allotment, or, with no allotment, every page
## no one was dealt.
static func _pages_to_lay(dealt: Array[Ledger], allotted: Array) -> Array[String]:
	var items: Array[String] = []
	if not allotted.is_empty():
		for entry: String in allotted:
			if not is_copy(entry):  # (copies are laid after the uniques, in plan)
				items.append(entry)
	else:
		for page in every():
			if not dealt.any(func(ledger: Ledger) -> bool: return ledger.knows(page)):
				items.append(page)
	return items


## A world with no caves: some pages lie at the landmarks (a volcano's rim, a mountain's top), the
## rest out in the open, spread along the world.
## `rest` is what is still to be laid; `outdoors` the columns already taken.
static func _lay_in_the_open(graph: WorldGraph, rest: Array[String], outdoors: Array[int],
	placed: Array) -> void:
	var landmarks: Array = graph.surface["landmarks"]
	var wanted := mini(landmarks.size(), rest.size() / 2)
	# where pages lie so far: out in the open, none lies close to another
	var taken: Array[int] = outdoors.duplicate()
	for landmark: int in landmarks:
		if placed.size() - outdoors.size() >= wanted:
			break
		if _far_from(landmark, taken):
			placed.append({"page": rest.pop_back(), "room": 0, "x": landmark})
			taken.append(landmark)
	for column in _spread_columns(graph, rest.size()):
		column = _moved_apart(graph, column, taken)
		taken.append(column)
		placed.append({"page": rest.pop_back(), "room": 0, "x": column})


## Columns of open ground close to the start, away from the castle and the pools, a stretch apart,
## nearest first.
static func _surface_columns(graph: WorldGraph, count: int) -> Array[int]:
	var out: Array[int] = []
	var start: int = graph.surface["start"]
	var castles: Array = graph.surface["castles"]
	for step in 40:
		var column := start + (step / 2 + 1) * 28 * (1 if step % 2 == 0 else -1)
		var clear := (column >= SurfaceGen.MARGIN + 6
			and column < graph.size.x - SurfaceGen.MARGIN - 6)  # (a narrow world ends soon)
		for castle: int in castles:
			clear = clear and (column < castle - 6 or column > castle + SurfaceGen.CASTLE_WIDTH + 6)
		clear = clear and not in_the_way(graph, column) and not _in_a_wreck(graph, column)
		if clear:
			out.append(column)
			if out.size() == count:
				break
	return out


## Columns evenly spread along the surface, each moved off the pools.
static func _spread_columns(graph: WorldGraph, count: int) -> Array[int]:
	var out: Array[int] = []
	var first := SurfaceGen.MARGIN + 10
	var width := graph.size.x - first * 2
	for k in count:
		var column := first + roundi(width * (k + 0.5) / count)
		for pond: Dictionary in graph.surface["ponds"]:
			if column >= pond["a"] - 4 and column <= pond["b"] + 4:
				column = pond["b"] + 5
		# not in the stone: on whichever side of the castle is the nearer
		for castle: int in graph.surface["castles"]:
			if column >= castle - 4 and column <= castle + SurfaceGen.CASTLE_WIDTH + 4:
				column = (castle - 5 if column - castle < SurfaceGen.CASTLE_WIDTH / 2 else castle
						+ SurfaceGen.CASTLE_WIDTH + 5)
		for pit: Dictionary in _pits(graph):
			if column >= pit["a"] - 2 and column <= pit["b"] + 2:
				column = pit["b"] + 3
		out.append(mini(column, graph.size.x - SurfaceGen.MARGIN - 1))
	return out


## True when a column is at least MIN_APART from every one of these.
static func _far_from(column: int, taken: Array[int], min_apart := MIN_APART) -> bool:
	for other in taken:
		if absi(column - other) < min_apart:
			return false
	return true


## The column, or the nearest one to it, to either side, that is far enough from the pages already
## lying and not in the way of a pool or a pit. Where none is, the farthest there is from them.
static func _moved_apart(graph: WorldGraph, column: int, taken: Array[int]) -> int:
	for step in range(0, 200, 4):
		for side in [1, -1]:
			var moved: int = column + step * side
			if (moved > SurfaceGen.MARGIN + 6 and moved < graph.size.x - SurfaceGen.MARGIN - 6
					and _far_from(moved, taken) and not in_the_way(graph, moved)
					and not _in_a_wreck(graph, moved)):
				return moved
	# a narrow world that is full: as far from the rest as it has room for
	var farthest := _farthest_column(taken, range(SurfaceGen.MARGIN + 7,
		graph.size.x - SurfaceGen.MARGIN - 6), graph, least_gap(false))
	return farthest if farthest >= 0 else column


## The pits of mud and the thickets. (The jungle's floor, mud from end to end, is not one: it is
## the ground, and a page lies on it.)
static func _pits(graph: WorldGraph) -> Array:
	var mud: Array = graph.surface["mud"].filter(func(pit: Dictionary) -> bool:
		return not pit.get("floor", false))
	return mud + graph.surface["thorns"]


## True when the column lies by a wreck on the sea floor, where a page could be shut in a hull. (The
## wrecks' own pages lie at their middles, between the two halves: see the landmarks.)
static func _in_a_wreck(graph: WorldGraph, column: int) -> bool:
	return (graph.surface["sea"] as Dictionary).get("wrecks", []).any(
		func(at: int) -> bool: return absi(column - at) <= WRECK_HALF)


## True when a page could not lie at the column: in a pool, or in a pit of mud or a thicket.
static func in_the_way(graph: WorldGraph, column: int, pool_margin := 4) -> bool:
	for span: Dictionary in graph.surface["ponds"]:
		if column >= span["a"] - pool_margin and column <= span["b"] + pool_margin:
			return true
	for span: Dictionary in _pits(graph):
		if span.get("floor", false):
			continue
		if column >= span["a"] - 2 and column <= span["b"] + 2:
			return true
	return false


static func _shuffle(list: Array, rng: RandomNumberGenerator) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var held = list[i]
		list[i] = list[j]
		list[j] = held
