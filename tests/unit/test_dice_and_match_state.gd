extends GutTest


func test_autoloads_are_available() -> void:
	assert_not_null(get_node_or_null("/root/Sfx"), "Sfx autoload must be loaded")
	assert_not_null(get_node_or_null("/root/Net"), "Net autoload must be loaded")


func test_dice_streams_are_deterministic_per_seed() -> void:
	Dice.reset(0)
	var first := Dice.new()
	first.begin(42)
	var second := Dice.new()
	second.begin(42)
	assert_eq(first.of(["x"]).randi(), second.of(["x"]).randi())
	assert_eq(first.luck_of("Rival1", 3), second.luck_of("Rival1", 3))
	assert_ne(first.luck_of("Rival1", 3), first.luck_of("Rival1", 4))
	assert_ne(first.luck_of("Rival1", 3), first.luck_of("Rival2", 3))


func test_dice_branches_depend_on_cast_luck() -> void:
	Dice.reset(0)
	var dice := Dice.new()
	dice.begin(99)
	var luck := dice.luck_of("Player", 1)
	dice.cast(luck)
	var a := dice.branch().randi()
	dice.cast(luck)
	var b := dice.branch().randi()
	assert_eq(a, b)


func test_match_state_stages_shrink_and_biomes_valid() -> void:
	assert_eq(MatchState.STAGES.size(), 4)
	var prev_width: int = MatchState.STAGES[0]["width"]
	for idx in range(1, MatchState.STAGES.size()):
		var width: int = MatchState.STAGES[idx]["width"]
		assert_lt(width, prev_width, "Stage %d should be narrower than previous" % idx)
		prev_width = width

	for stage_idx in MatchState.STAGES.size():
		var biome_a := MatchState.biome_for(12345, stage_idx)
		var biome_b := MatchState.biome_for(12345, stage_idx)
		assert_eq(biome_a, biome_b)
		assert_true(SurfaceGen.BIOMES.has(biome_a), "Unknown biome: %s" % biome_a)


func test_match_state_width_scale_respects_minimum() -> void:
	var state := MatchState.new()
	state.begin(7)
	state.width_scale = 0.05
	for stage_idx in MatchState.STAGES.size():
		var plan := state.plan_of(stage_idx)
		var width: int = plan["width"]
		assert_gte(width, MatchState.MIN_TEST_WIDTH)


func test_matches_begun_in_one_second_do_not_share_a_log() -> void:
	# two logs of one name are one file, written by both at once
	var stems := {}
	for i in 3:
		var world: World = autofree(World.new())  # (matches side by side, as on a server)
		world.state = MatchState.new()
		stems[MatchRecorder.stem_for(world)] = true
	assert_eq(stems.size(), 3, str(stems.keys()))
	assert_ne(JsonLog.stamp(), JsonLog.stamp())  # (a duel's logs are named by it too)


## An ocean or sky world is built narrow, so it lays the pages of its own width; only the
## underground lays those of a wider world than it is (#411).
func test_each_world_lays_the_pages_of_the_width_it_is_built_at() -> void:
	var state := MatchState.new()
	var seen := {}
	var wrong := {}
	for match_seed in 400:
		state.begin(match_seed)
		var counts := state.page_counts()
		for at in MatchState.STAGES.size():
			var biome := state.biome_of(at)
			var width: int = state.plan_of(at)["width"]
			if biome == "underground":
				width = roundi(MatchState.STAGES[at]["width"] * MatchState.UNDERGROUND_PAGES_SHARE)
			seen["%s %d" % [biome, at]] = true
			var expected := Pages.count_for(biome, width)
			if counts[at] != expected:
				wrong["%s %d" % [biome, at]] = "%d, not %d" % [counts[at], expected]
	assert_eq(wrong, {})
	# every biome a stage can be: the sky and ocean are never first, and the last has open sky
	var reachable := MatchState.STAGES.size() * SurfaceGen.BIOMES.size() - 2 \
			- (SurfaceGen.BIOMES.size() - SurfaceGen.OPEN_BIOMES.size())
	assert_eq(seen.size(), reachable)


## The pages a world does not lay are spares: every world gets all its own, and none is in two.
func test_every_page_is_in_one_world_or_spare() -> void:
	var state := MatchState.new()
	for match_seed in 100:
		state.begin(match_seed)
		var counts := state.page_counts()
		var allotment := state.page_allotment(8)
		var all: Array = allotment["spare"].duplicate()
		for at in MatchState.STAGES.size():
			var unique: Array = allotment["worlds"][at].filter(
					func(entry: String) -> bool: return not Pages.is_copy(entry))
			assert_eq(unique.size(), counts[at], "seed %d stage %d" % [match_seed, at])
			all.append_array(unique)
		var once := {}
		for page: String in all:
			once[page] = true
		assert_eq(once.size(), all.size(), "seed %d deals a page twice" % match_seed)
