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
		var world: Arena = autofree(Arena.new())
		world.state = MatchState.new()
		stems[MatchRecorder.stem_for(world)] = true
	assert_eq(stems.size(), 3, str(stems.keys()))
	assert_ne(JsonLog.stamp(), JsonLog.stamp())  # (a duel's logs are named by it too)
