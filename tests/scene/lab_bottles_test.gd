extends GdUnitTestSuite
## Layer: scene. The waiting room and spell lab stand the seven familiar bottles on the stone slab at
## the height of the magic mirror, two columns apart (issue #31). Header limit: this proves where the
## bottles are and that each stands on stone. How a wizard gets up to them (by casting) is not tested.


func test_seven_bottles_stand_two_columns_apart_on_the_slab() -> void:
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
		assert_float(bottle.home.y).override_failure_message("a bottle is not at the slab's height").is_equal(float(Lab.SHELF_ROW * ArenaGen.TILE))
		assert_bool(lab._cells.get(Vector2i(int(bottle.home.x / ArenaGen.TILE), Lab.SHELF_ROW), -1) == ArenaGen.STONE) \
			.override_failure_message("a bottle has no stone under it").is_true()
	xs.sort()
	for i in range(1, xs.size()):
		assert_float(xs[i] - xs[i - 1]).override_failure_message("bottles are closer than two columns apart").is_greater_equal(2.0 * ArenaGen.TILE)
