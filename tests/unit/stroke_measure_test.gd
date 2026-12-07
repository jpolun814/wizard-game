extends GdUnitTestSuite
## Layer: unit (rules, no world). StrokeMeasure (scripts/gesture/stroke_measure.gd) is pure: points in, answer out. Each test gives a stroke
## whose answer is obvious from the function's own doc comment (a straight line, an L with two legs), and checks the answer.
## Nothing here knows a spell. The file scripts/gesture/stroke_shapes.gd named in the chapter does not exist; the shape reader is
## covered by gesture_reads_itself_test.gd.


func test_the_length_of_a_straight_stroke_is_the_distance_between_its_ends() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(30, 40)])
	assert_float(StrokeMeasure.length(line)).override_failure_message("a 30 by 40 line measured %.2f, not 50" % StrokeMeasure.length(line)).is_equal_approx(50.0, 0.001)


func test_the_length_of_a_stroke_is_all_its_legs_added_up() -> void:
	var stroke := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)])
	assert_float(StrokeMeasure.length(stroke)).override_failure_message("an L of two legs of 10 measured %.2f, not 20" % StrokeMeasure.length(stroke)).is_equal_approx(20.0, 0.001)


func test_a_stroke_with_one_corner_has_that_corner_at_the_bend() -> void:
	var stroke := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)])
	assert_int(StrokeMeasure.corner(stroke)).override_failure_message("the bend of an L is point 1, but corner() said %d" % StrokeMeasure.corner(stroke)).is_equal(1)


func test_a_stroke_of_only_its_two_ends_has_no_corner_between_them() -> void:
	# corner() says -1 when there is nothing between the two points (its doc comment); a midpoint on the line is something between them.
	var line := PackedVector2Array([Vector2(0, 0), Vector2(10, 0)])
	assert_int(StrokeMeasure.corner(line)).override_failure_message("a stroke of only its two ends has a corner at %d" % StrokeMeasure.corner(line)).is_equal(-1)


func test_the_corners_of_a_straight_stroke_are_only_its_ends() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(5, 0), Vector2(10, 0)])
	assert_array(Array(StrokeMeasure.corners(line, 1.0))).override_failure_message("a straight line keeps %s, not its two ends" % str(StrokeMeasure.corners(line, 1.0))).is_equal([0, 2])


func test_the_corners_of_an_l_are_its_two_ends_and_its_bend() -> void:
	var stroke := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)])
	assert_array(Array(StrokeMeasure.corners(stroke, 1.0))).override_failure_message("an L keeps %s, not [0, 1, 2]" % str(StrokeMeasure.corners(stroke, 1.0))).is_equal([0, 1, 2])


func test_moving_a_stroke_into_the_world_moves_every_point_by_the_origin() -> void:
	var stroke := PackedVector2Array([Vector2(1, 1), Vector2(2, 3)])
	var world := StrokeMeasure.to_world(stroke, Vector2(10, 20))
	assert_array(Array(world)).override_failure_message("to_world gave %s" % str(world)).is_equal([Vector2(11, 21), Vector2(12, 23)])
