extends GdUnitTestSuite
## Layer: scene. Copies in an open world (docs/handoff/32b_levels_build.md step 6): a graveyard has no halls and no trees, so
## its copies lie out in the open, and each must stand at least Pages.MIN_APART columns from every other page. The world is
## opened the way a match opens its first world (WIZARD_SEED drives the seed). The graveyard must lay copies, or the test proves
## nothing.
## Stays on a real world: the copies are laid by the world from its seed and biome (world.copy_columns, state.plan).


func test_open_world_copies_keep_their_distance_from_every_page() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	state.next_seed = 1  # a graveyard on some seeds lays no copies: this world is pinned, as page_draw_world_test pins its own
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 60)
	var world := get_tree().get_first_node_in_group(&"world") as World
	assert_str(world.state.plan()["biome"]).is_equal("graveyard")
	assert_int(world.copy_columns.size()).override_failure_message("the graveyard laid no copies: nothing is proved") \
		.is_greater(0)
	for copy_column: int in world.copy_columns:
		# the copy's own entry is in the page list once: every other entry must be far enough away
		var others := world.layout_columns.duplicate()
		others.erase(copy_column)
		for page_column: int in others:
			assert_int(absi(copy_column - page_column)).override_failure_message(
				"copy at column %d is %d columns from a page at %d" % [copy_column, absi(copy_column - page_column), page_column]
			).is_greater_equal(Pages.MIN_APART)
