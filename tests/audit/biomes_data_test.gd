extends GdUnitTestSuite
## Layer: audit (a loop over every biome, and over the stages of matches made from many seeds).
## Here: every biome has the look the game draws it with, and the order a match deals its worlds in names only biomes, never repeats one of the
## first three worlds, and never leaves the list. Rules, not numbers: nothing pins a world's size or how many pages it has.

const SEEDS := 20  # matches made from seeds 1 to this
const STAGES_CHECKED := 4  # the four worlds of a match (MatchState.STAGES)


func test_there_are_biomes() -> void:
	assert_int(SurfaceGen.BIOMES.size()).override_failure_message("SurfaceGen.BIOMES is empty").is_greater(0)


func test_every_biome_has_a_look_with_tiles() -> void:
	var problems := PackedStringArray()
	for biome: String in SurfaceGen.BIOMES:
		if not SurfaceGen.LOOKS.has(biome):
			problems.append("%s: no entry in SurfaceGen.LOOKS" % biome)
		elif not (SurfaceGen.LOOKS[biome] as Dictionary).has("tiles"):
			problems.append("%s: its look has no 'tiles' (the ground it is drawn with)" % biome)
	assert_array(problems).override_failure_message("%d biomes have no look:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_match_stage_is_a_known_biome() -> void:
	var problems := PackedStringArray()
	for seed_value in range(1, SEEDS + 1):
		for stage in STAGES_CHECKED:
			var biome := MatchState.biome_for(seed_value, stage)
			if not SurfaceGen.BIOMES.has(biome):
				problems.append("seed %d, stage %d gives '%s', which is not a biome" % [seed_value, stage, biome])
	assert_array(problems).override_failure_message("%d match stages name no biome:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_the_first_three_worlds_of_a_match_never_repeat_a_biome() -> void:
	var problems := PackedStringArray()
	for seed_value in range(1, SEEDS + 1):
		var seen := []
		for stage in MatchState.STAGES.size() - 1:
			var biome := MatchState.biome_for(seed_value, stage)
			if seen.has(biome):
				problems.append("seed %d: the world of stage %d is '%s', which an earlier world already was" % [seed_value, stage, biome])
			seen.append(biome)
	assert_array(problems).override_failure_message("%d matches repeat a biome early:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()
