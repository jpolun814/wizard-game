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
	for group in ["mobs", "fires", "clouds", "shots", "rocks", "pages", "lasting", "ponds", "bottles"]:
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
	var luck_first := before.state.dice.luck_of("probe", 0)
	var saved := OS.get_environment("WIZARD_SEED")
	OS.set_environment("WIZARD_SEED", "999")
	var after := await _open()
	var second := _tops_of(after)
	var luck_second := after.state.dice.luck_of("probe", 0)
	OS.set_environment("WIZARD_SEED", saved)
	assert_bool(first == second).override_failure_message(
		"the stage ground changed with the run's seed (WIZARD_SEED 999 gave a different map)").is_true()
	assert_int(luck_second).override_failure_message(
		"the stage's spell luck changed with the run's seed (%d, then %d): the pinned dice are not pinned" % [luck_first, luck_second]) \
		.is_equal(luck_first)


func test_a_stage_opened_with_a_ceiling_has_rock_overhead_and_one_without_has_none() -> void:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.ceiling_reach = 3
	var host := await SuiteRoom.open_node(self, stage)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena := host.current as Arena
	var caster_column := floori(arena.player.global_position.x / float(ArenaGen.TILE))
	var missing := PackedStringArray()
	for col in range(caster_column - 3, caster_column + 4):
		for row in [-3, -2]:
			if arena.map_cells().get(Vector2i(col, row), -1) != ArenaGen.STONE:
				missing.append("(%d, %d)" % [col, row])
	assert_array(missing).override_failure_message("the ceiling is missing rock at %s" % str(missing)).is_empty()
	var plain := await _open()
	var plain_rock := 0
	for col in range(caster_column - 3, caster_column + 4):
		for row in [-3, -2]:
			if plain.map_cells().get(Vector2i(col, row), -1) == ArenaGen.STONE:
				plain_rock += 1
	assert_int(plain_rock).override_failure_message("a stage with no ceiling has %d rock cells overhead" % plain_rock).is_equal(0)


## A pool with `pools` set is a hollow basin in the ground that holds its liquid. Two things are checked, and both can fail: the middle of
## each basin is open (no rock there), and the pool holds liquid at that point once its grid is made. Without the basin the rock is solid
## there, so the first check fails.
func test_pools_are_hollow_basins_that_hold_their_liquid() -> void:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.pools = true
	var host := await SuiteRoom.open_node(self, stage)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena := host.current as Arena
	var problems := PackedStringArray()
	for lava in [false, true]:
		var name := "lava" if lava else "water"
		var pond := _pond_of(arena, lava)
		if pond == null:
			problems.append("no %s pond in the group 'ponds'" % name)
			continue
		pond.ensure_grid()  # (wet_at answers from the pool's rectangle until its grid is made, so the grid is made first)
		await SuiteRoom.frames(self, SETTLE_FRAMES)
		var middle := Vector2(pond.global_position.x + pond.width / 2.0,
			pond.global_position.y + SuiteStage.POOL_ROWS * ArenaGen.TILE / 2.0)
		if arena.terrain().solid_at(middle):
			problems.append("the %s basin is rock at its middle %s: no hollow was dug" % [name, str(middle)])
		if not pond.wet_at(middle):
			problems.append("the %s pond holds no liquid at %s" % [name, str(middle)])
	assert_array(problems) \
		.override_failure_message("the pools are not basins that hold their liquid:\n  %s" % "\n  ".join(problems)) \
		.is_empty()


func _pond_of(arena: Arena, lava: bool) -> Pond:
	for node in arena.get_tree().get_nodes_in_group("ponds"):
		var pond := node as Pond
		if pond != null and pond.lava == lava:
			return pond
	return null


## Rivals are AI wizards with brains, as many as asked. Without the rivals' creation the count is one, so this fails if the opt-in does nothing.
func test_rivals_are_ai_wizards_with_brains_as_many_as_asked_and_none_otherwise() -> void:
	var asked: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	asked.rivals = 2
	var host := await SuiteRoom.open_node(self, asked)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena := host.current as Arena
	var wizards := SpellTargets.wizards(arena.get_tree())
	assert_int(wizards.size()).override_failure_message("two rivals asked, %d wizards in the room (want 3: the caster and two)" % wizards.size()).is_equal(3)
	for wizard: Wizard in wizards:
		if wizard != arena.player:
			assert_bool(wizard.brain != null).override_failure_message("a rival has no brain: it would stand still as the caster does").is_true()
			assert_bool(wizard.human).override_failure_message("a rival is marked as a person").is_false()


func test_a_plain_stage_has_only_the_caster() -> void:
	var arena := await _open()
	assert_int(SpellTargets.wizards(arena.get_tree()).size()) \
		.override_failure_message("a plain stage has %d wizards, not only the caster" % SpellTargets.wizards(arena.get_tree()).size()).is_equal(1)


## Bottles are made one for each school asked, on the ground, and not endless: a bond uses one up. A plain stage has none.
func test_bottles_are_made_one_for_each_school_asked_and_none_are_endless() -> void:
	var asked: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	asked.bottles = PackedStringArray(["Fire", "Water"])
	var host := await SuiteRoom.open_node(self, asked)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena := host.current as Arena
	var made := arena.get_tree().get_nodes_in_group("bottles")
	assert_int(made.size()).override_failure_message("two schools asked, %d bottles in the room" % made.size()).is_equal(2)
	var schools: Array = []
	for bottle: FamiliarBottle in made:
		schools.append(bottle.school)
		assert_bool(bottle.endless).override_failure_message("a stage bottle (%s) is endless: a bond would not use it up" % bottle.school).is_false()
	assert_array(schools).override_failure_message("the bottles are %s, not Fire and Water" % str(schools)).contains_exactly(["Fire", "Water"])


## Each rival stands on the floor, inside the room, and within the stated gap of the caster (either side).
func test_each_rival_stands_on_the_floor_beside_the_caster() -> void:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.rivals = 3
	var host := await SuiteRoom.open_node(self, stage)  # checked where they are placed: the rivals walk once the frames run
	var arena := host.current as Arena
	var caster := arena.player
	var reach := float(3 / 2 + 1) * SuiteStage.RIVAL_GAP + 1.0  # three rivals: two on one side at most
	var problems: Array[String] = []
	for wizard: Wizard in SpellTargets.wizards(arena.get_tree()):
		if wizard == caster:
			continue
		var below := wizard.global_position + Vector2(0.0, 40.0)
		if not arena.terrain().solid_at(below):
			problems.append("a rival at x %.0f has no ground under it" % wizard.global_position.x)
		var stood := arena.ground_below(wizard.global_position)
		if wizard.global_position.distance_to(stood) > 1.0:
			problems.append("a rival at (%.0f, %.0f) stands %.0f px off the ground" % [wizard.global_position.x, wizard.global_position.y, wizard.global_position.distance_to(stood)])
		if absf(wizard.global_position.x - caster.global_position.x) > reach:
			problems.append("a rival at x %.0f is more than %.0f px from the caster at x %.0f" % [wizard.global_position.x, reach, caster.global_position.x])
	assert_array(problems).override_failure_message("rivals misplaced: %s" % str(problems)).is_empty()
	assert_int(SpellTargets.wizards(arena.get_tree()).size()).is_equal(4)
