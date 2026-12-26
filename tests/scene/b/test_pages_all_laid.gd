extends GutTest

## Every world lays all the unique pages and bells the match gives it (#415), and every copy that
## fits: none nearer than CaveSpots.GAP to a page or a bell (copies that don't fit a world are
## dropped: docs/handoff/32_charging_and_levels.md).

const SEATS := 8
const STAGES := 4
# where the first two stages a biome is built at need not lay a copy:
# ocean stage 2: a floor 170 columns wide, with 7 tiles at most left clear by the uniques and bells;
# jungle stage 1: one tree, whose places the uniques and bells fill. There is room left along its
# boughs, but the places between the trees' own are for uniques and bells alone.
const NO_ROOM := [["ocean", 2], ["jungle", 1]]


func test_every_biome_lays_its_uniques_and_bells_and_keeps_copies_apart() -> void:
	var problems: Array[String] = []
	for biome: String in SurfaceGen.BIOMES:
		var done := 0
		for stage in STAGES:
			var base := _match_with(biome, stage)
			if base < 0:
				continue
			_check(base, stage, biome, done < 2 and not [biome, stage] in NO_ROOM, problems)
			done += 1
		assert_gt(done, 1, "no match builds two stages of %s" % biome)
	assert_eq(problems.size(), 0, "\n".join(problems))


## The first match seed whose world of this stage is of this biome, or -1.
func _match_with(biome: String, stage: int) -> int:
	for base in range(1, 400):
		if MatchState.biome_for(base, stage) == biome:
			return base
	return -1


func _check(base: int, stage: int, biome: String, early: bool, problems: Array[String]) -> void:
	var state := MatchState.new()
	state.begin(base)
	state.stage = stage
	var gen := WorldGen.new(state.seed_for(stage, Incantation.seed_count()), state.plan())
	gen.run()
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value + 7919
	var allotted: Array = state.page_allotment(SEATS)["worlds"][stage]
	var graph: WorldGraph = gen.built["graph"]
	var layout := Pages.plan(graph, rng,
		Pages.starting_deal(base, SEATS, state.biome_of(0)), allotted)
	var what := "%s stage %d seed %d" % [biome, stage, base]
	var bells := layout.filter(func(entry: Dictionary) -> bool: return entry.has("bell")).size()
	if bells != Pages.SCHOOLS.size() + 1:
		problems.append("%s: %d bells" % [what, bells])
	var uniques := allotted.filter(func(page: String) -> bool: return not Pages.is_copy(page)).size()
	var copies := layout.filter(_is_a_copy).size()
	if layout.size() - bells - copies != uniques:
		problems.append("%s: laid %d of %d uniques" % [what, layout.size() - bells - copies, uniques])
	if early and copies == 0 and allotted.size() > uniques:
		problems.append("%s: no copy laid of %d" % [what, allotted.size() - uniques])
	var places: Array[Vector2] = []
	for entry: Dictionary in layout:
		places.append(_place_of(graph, entry))
		if biome == "sky" and not _in_the_air(graph, places.back()):
			problems.append("%s: a page out of the sky at %s" % [what, places.back()])
		if biome == "ocean" and not entry["x"] in graph.surface["landmarks"]:
			for wreck: int in graph.surface["sea"]["wrecks"]:
				if absi(entry["x"] - wreck) <= Pages.WRECK_HALF:
					problems.append("%s: a page by the wreck at %d, at %d" % [what, wreck, entry["x"]])
	for i in places.size():
		for j in i:
			if ((_is_a_copy(layout[i]) or _is_a_copy(layout[j]))
					and places[i].distance_to(places[j]) < CaveSpots.GAP - 0.01):
				problems.append("%s: a copy %.1f tiles from another at %s" % [
					what, places[i].distance_to(places[j]), places[i]])


func _is_a_copy(entry: Dictionary) -> bool:
	return entry.get("copy", false) or entry.get("stack", false)


## Where an entry of a layout lies, in tiles.
func _place_of(graph: WorldGraph, entry: Dictionary) -> Vector2:
	if entry.has("perch"):
		return entry["perch"] / float(ArenaGen.TILE)
	if entry.has("cave"):
		return Vector2(entry["cave"])
	var floors: PackedInt32Array = graph.surface["floor"]
	if entry.has("castle"):
		var column: int = entry["castle_x"] + entry["castle"].x
		return Vector2(column + 0.5, floors[column] - entry["castle"].y)
	return Vector2(entry["x"] + 0.5, floors[entry["x"]])


func _in_the_air(graph: WorldGraph, point: Vector2) -> bool:
	var tile := float(ArenaGen.TILE)
	var air: Dictionary = graph.surface["air"]
	return Rect2(air["first"] * tile, air["top"] * tile, (air["last"] - air["first"] + 1) * tile,
		(air["bottom"] - air["top"]) * tile).has_point(point * tile - Vector2(0.0, PagePickup.FLOAT))
