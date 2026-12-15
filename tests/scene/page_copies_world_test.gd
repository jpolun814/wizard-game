extends GdUnitTestSuite
## Layer: scene. Copies in a real world (docs/handoff/32b_levels_build.md step 6). The jungle is opened as a match opens
## its first world (first_biome; the seed comes from WIZARD_SEED, so --seed 2 and --seed 3 give other worlds). Every number
## is read from the opened world: its biome, the copies its allotment made, and the copies it laid. The jungle has room,
## so it must lay every copy it was given. Proves the count. Where the copies lie is the unit test's and the page dump's.
## Stays on a real world: the count of copies it laid is the world's own (copies_made, copies_laid).


func test_the_jungle_lays_every_copy_its_allotment_made() -> void:
	var state := MatchState.new()
	state.first_biome = "jungle"
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 60)
	var world := get_tree().get_first_node_in_group(&"world") as World
	assert_object(world).override_failure_message("no world is running").is_not_null()
	assert_str(world.state.plan()["biome"]).is_equal("jungle")
	assert_int(world.copies_made).override_failure_message("the jungle's allotment made no copies: nothing is proved") \
		.is_greater(0)
	assert_int(world.copies_laid) \
		.override_failure_message("the jungle laid %d copies, its allotment made %d" % [world.copies_laid, world.copies_made]) \
		.is_equal(world.copies_made)
