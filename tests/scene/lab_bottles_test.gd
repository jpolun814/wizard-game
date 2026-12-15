extends GdUnitTestSuite
## Layer: scene. The waiting room and spell lab stand the seven familiar bottles on a stone shelf that
## follows the floor, two columns apart (issue #31). Header limit: this proves where the bottles are,
## that each stands on its shelf, and that the shelf is within one jump of the floor under it. The
## reach is arithmetic (the jump's height from its constants), not a play-through.


func test_seven_bottles_stand_two_columns_apart() -> void:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, 30)
	var lab: Lab = host.current
	var bottles: Array[FamiliarBottle] = []
	for child: Node in lab.get_children():
		if child is FamiliarBottle:
			bottles.append(child as FamiliarBottle)
	assert_int(bottles.size()).override_failure_message("the lab should hold seven bottles").is_equal(7)
	var xs: Array[float] = []
	for bottle: FamiliarBottle in bottles:
		xs.append(bottle.home.x)
	xs.sort()
	for i in range(1, xs.size()):
		assert_float(xs[i] - xs[i - 1]).override_failure_message("bottles are closer than two columns apart").is_greater_equal(2.0 * ArenaGen.TILE)


func test_each_bottle_stands_on_its_own_shelf_within_one_jump_of_the_floor() -> void:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, 30)
	var lab: Lab = host.current
	var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
	var jump_height := Wizard.JUMP_VELOCITY * Wizard.JUMP_VELOCITY / (2.0 * gravity)
	for col: int in Lab.BOTTLE_COLS:
		var top := lab.shelf_top(lab._cells, col)
		var bottle_y := float(top * ArenaGen.TILE)
		# over the pond a wizard jumps from the water's top (the flat ground line), not the pit's floor
		var over_pond := col >= lab._at(Lab.POND).x and col <= lab._at(Lab.POND).y
		var floor_y := float(ArenaGen.GROUND_Y) if over_pond else ArenaGen.surface_y(lab._cells, col)
		assert_bool(lab._cells.get(Vector2i(col, top), -1) == ArenaGen.STONE) \
			.override_failure_message("column %d: no shelf stone under the bottle" % col).is_true()
		var rise := floor_y - bottle_y
		assert_float(rise).override_failure_message("column %d: the shelf is %.0f px above the floor, more than a jump (%.0f px)" % [col, rise, jump_height]).is_less_equal(jump_height)
