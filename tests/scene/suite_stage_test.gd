extends GdUnitTestSuite
## Layer: scene. Proves the stage the spell tests use (tests/support/suite_stage.tscn) is what it says: flat ground the whole width, nothing in
## it but the caster, the caster standing on the floor, and the same ground whatever WIZARD_SEED the run was started with. Tests that rely on
## the stage rely on these facts, so they are checked here, not assumed (docs/handoff/31_new_test_suite.md rule 9).
## Limit: this proves the geometry and the empty room, not how any spell looks or feels on it.

const SETTLE_FRAMES := 30


func _open() -> Arena:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	return host.current as Arena


## The top solid row of each column of the map, read from the arena's own cells.
func _tops_of(arena: Arena) -> Dictionary:
	var tops := {}
	for cell: Vector2i in arena.map_cells():
		if not tops.has(cell.x) or cell.y < tops[cell.x]:
			tops[cell.x] = cell.y
	return tops


func test_the_stage_ground_is_flat_across_its_whole_width() -> void:
	var arena := await _open()
	var tops := _tops_of(arena)
	var problems := PackedStringArray()
	var reference: int = tops.get(0, 0)
	for column: int in tops:
		# the walls at both ends rise on purpose: only the ground between them must be flat
		if column < ArenaGen.FIRST_COL or column >= arena.gen.right_wall:
			continue
		if tops[column] != reference:
			problems.append("column %d tops at row %d, not the flat row %d" % [column, tops[column], reference])
	assert_array(problems) \
		.override_failure_message("the stage ground is not flat (%d columns differ):\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()


func test_the_stage_holds_nothing_but_the_caster() -> void:
	var arena := await _open()
	var problems := PackedStringArray()
	for group in ["mobs", "fires", "clouds", "shots", "rocks", "pages", "lasting"]:
		var count := arena.get_tree().get_nodes_in_group(group).size()
		if count != 0:
			problems.append("%d node(s) in group '%s'" % [count, group])
	assert_array(problems) \
		.override_failure_message("the stage is not empty:\n  %s" % "\n  ".join(problems)) \
		.is_empty()


func test_the_caster_stands_on_the_floor() -> void:
	var arena := await _open()
	var wizard: Wizard = arena.player
	var below := wizard.global_position + Vector2(0.0, 40.0)
	assert_bool(arena.terrain().solid_at(below)).override_failure_message(
		"the caster at (%.0f, %.0f) has no ground under it at (%.0f, %.0f)" % [wizard.global_position.x, wizard.global_position.y, below.x, below.y]) \
		.is_true()


func test_the_stage_ground_does_not_depend_on_the_run_seed() -> void:
	var before := await _open()
	var first := _tops_of(before)
	var saved := OS.get_environment("WIZARD_SEED")
	OS.set_environment("WIZARD_SEED", "999")
	var after := await _open()
	var second := _tops_of(after)
	OS.set_environment("WIZARD_SEED", saved)
	assert_bool(first == second).override_failure_message(
		"the stage ground changed with the run's seed (WIZARD_SEED 999 gave a different map)").is_true()
