extends GutTest

## Every world lays all the pages and copies the match gives it, apart and within reach (#415).

const SEATS := 8


func test_every_biome_lays_every_page_and_copy() -> void:
	var problems: Array[String] = []
	for biome: String in SurfaceGen.BIOMES:
		# the two narrowest stages this biome is ever built at, where room is shortest
		var done := 0
		for stage in [3, 2, 1, 0]:
			var base := _match_with(biome, stage)
			if base < 0:
				continue
			_check(base, stage, biome, problems)
			done += 1
			if done == 2:
				break
		assert_eq(done, 2, "no match builds two stages of %s" % biome)
	assert_eq(problems.size(), 0, "\n".join(problems))


## The first match seed whose world of this stage is of this biome, or -1.
func _match_with(biome: String, stage: int) -> int:
	for base in range(1, 400):
		if MatchState.biome_for(base, stage) == biome:
			return base
	return -1


func _check(base: int, stage: int, biome: String, problems: Array[String]) -> void:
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
	if layout.size() - bells != allotted.size():
		problems.append("%s: laid %d of %d pages" % [what, layout.size() - bells, allotted.size()])
	var sky := biome == "sky"
	var tile := float(ArenaGen.TILE)
	var places: Array[Vector2] = []
	for entry: Dictionary in layout:
		if sky:
			var spot: Vector2 = entry["perch"]
			places.append(spot / tile)
			if not _in_the_air(graph, spot - Vector2(0.0, PagePickup.FLOAT)):
				problems.append("%s: a page out of the sky at %s" % [what, spot])
		elif entry.has("x") and not entry.has("perch"):
			if biome == "ocean" and not entry["x"] in graph.surface["landmarks"]:
				for wreck: int in graph.surface["sea"]["wrecks"]:
					if absi(entry["x"] - wreck) <= Pages.WRECK_HALF:
						problems.append("%s: a page by the wreck at %d, at %d" % [what, wreck, entry["x"]])
			places.append(Vector2(entry["x"] + 0.5, graph.surface["floor"][entry["x"]]))
	var least := CaveSpots.GAP_LEAST if sky else float(WorldPages.CLUSTER_GAP)
	# (the pages of the open, the sea and the sky: elsewhere the places are tiles of their own)
	if sky or graph.surface["trees"].is_empty() and graph.surface["castles"].is_empty() \
			and not SurfaceGen.has_halls(biome):
		for i in places.size():
			for j in i:
				var apart := places[i].distance_to(places[j]) if sky else absf(places[i].x - places[j].x)
				if apart < least - 0.01:
					problems.append("%s: two lie %.1f tiles apart at %s" % [what, apart, places[i]])


func _in_the_air(graph: WorldGraph, point: Vector2) -> bool:
	var tile := float(ArenaGen.TILE)
	var air: Dictionary = graph.surface["air"]
	return Rect2(air["first"] * tile, air["top"] * tile, (air["last"] - air["first"] + 1) * tile,
		(air["bottom"] - air["top"]) * tile).has_point(point)
