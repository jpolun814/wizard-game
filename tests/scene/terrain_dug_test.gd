extends GdUnitTestSuite
## Layer: scene. A pit the server dug (Terrain.dug) is dug in the ground of a match world on a person's machine too: the ground there
## is tiles (a rock world), not the waiting room's line of heights, and a person's own spell digs nothing (Terrain.dig).
## Stays on a real world: the subject is the match world's own ground (tiles), which the stage does not have.


func _solid_count(ground: Terrain, around: Vector2) -> int:
	var count := 0
	for dx in range(-80, 81, 8):
		for dy in range(-40, 121, 8):
			if ground.solid_at(around + Vector2(dx, dy)):
				count += 1
	return count


func test_a_pit_the_server_dug_is_dug_in_a_match_worlds_ground() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 60)
	var world := host.current as World
	var ground := world.terrain()
	var person: Wizard = null
	for each: Wizard in SpellTargets.wizards(get_tree()):
		if WizardNet.is_person(each):
			person = each
	var spot := SpellTargets.surface_over(world.get_world_2d(), person.global_position)
	var before := _solid_count(ground, spot)
	ground.dug(spot, 50.0, 56.0, PackedFloat32Array())
	await SuiteRoom.frames(self, 5)
	var after := _solid_count(ground, spot)
	assert_bool(ground.tiled).override_failure_message("this world's ground is not tiles, so this tests nothing").is_true()
	assert_int(after).override_failure_message("solid points near the pit: %d before, %d after" % [before, after]).is_less(before)
