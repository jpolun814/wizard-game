extends GdUnitTestSuite
## Layer: unit (no tree). The candle bottle and the seven turret columns of Tutorial's Row C lie in their zones (docs/handoff/33b_familiars_build.md step 7).
## Moved from tests/scene/veil_row_c_test.gd: it reads only Tutorial's constants, so it needs no room.
func test_the_candle_bottle_lies_before_row_c_and_after_row_b() -> void:
	assert_int(Tutorial.ROW_C_BOTTLE).is_greater(Tutorial.ROW_B_ZONE.y)
	assert_int(Tutorial.ROW_C_BOTTLE).is_less(Tutorial.ROW_C_ZONE.x)
	assert_int(Tutorial.ROW_C_TURRETS.size()).override_failure_message("Row C should have seven turrets").is_equal(7)
	for col: int in Tutorial.ROW_C_TURRETS:
		assert_bool(col >= Tutorial.ROW_C_ZONE.x and col <= Tutorial.ROW_C_ZONE.y) \
			.override_failure_message("turret column %d lies outside Row C's zone" % col).is_true()

