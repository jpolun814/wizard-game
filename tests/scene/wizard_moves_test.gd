extends GdUnitTestSuite
## Layer: scene (a real scene is loaded and run frame by frame, headless, from the seed).
## Here: the wizard's body in the waiting room does what it is asked. Rules, not numbers: it goes the way it is asked, it leaves the ground when it jumps,
## and it comes down again. Nothing pins a speed or a jump height.
## The room is opened as the game opens it (`SuiteRoom`, under a MatchHost) and the body is handed its input through `wizard.tape_in`
## (see tests/support/suite_tape.gd); keys do not work headless.

const SETTLE_FRAMES := 90  # the wizard is dropped into the room and lands in this many frames


func _wizard() -> Wizard:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	return (host.current as Arena).player


func test_the_wizard_stands_on_the_floor_when_the_room_has_settled() -> void:
	var wizard := await _wizard()
	assert_bool(wizard.is_on_floor()).override_failure_message("the wizard is not on the floor after %d frames" % SETTLE_FRAMES).is_true()


func test_walking_right_goes_right() -> void:
	var wizard := await _wizard()
	var before := wizard.global_position.x
	SuiteTape.give(wizard, SuiteTape.walk(1.0, 30))
	await SuiteRoom.frames(self, 30)
	assert_float(wizard.global_position.x) \
		.override_failure_message("asked to walk right for 30 ticks, the wizard went from x=%.1f to x=%.1f" % [before, wizard.global_position.x]) \
		.is_greater(before)


func test_walking_left_goes_left() -> void:
	var wizard := await _wizard()
	var before := wizard.global_position.x
	SuiteTape.give(wizard, SuiteTape.walk(-1.0, 30))
	await SuiteRoom.frames(self, 30)
	assert_float(wizard.global_position.x) \
		.override_failure_message("asked to walk left for 30 ticks, the wizard went from x=%.1f to x=%.1f" % [before, wizard.global_position.x]) \
		.is_less(before)


func test_standing_asked_goes_nowhere() -> void:
	var wizard := await _wizard()
	var before := wizard.global_position.x
	SuiteTape.give(wizard, SuiteTape.walk(0.0, 30))
	await SuiteRoom.frames(self, 30)
	assert_float(wizard.global_position.x) \
		.override_failure_message("asked to stand, the wizard moved from x=%.1f to x=%.1f" % [before, wizard.global_position.x]) \
		.is_equal_approx(before, 1.0)


func test_a_jump_leaves_the_floor_and_comes_back_down() -> void:
	var wizard := await _wizard()
	var floor_y := wizard.global_position.y
	var highest := floor_y
	SuiteTape.give(wizard, SuiteTape.jump(10))
	for i in 90:  # (a jump lasts well under 90 ticks)
		await SuiteRoom.frames(self, 1)
		highest = minf(highest, wizard.global_position.y)  # (y grows downward)
	assert_float(highest) \
		.override_failure_message("the wizard never rose: floor y=%.1f, highest y=%.1f" % [floor_y, highest]) \
		.is_less(floor_y - 4.0)
	assert_bool(wizard.is_on_floor()) \
		.override_failure_message("the wizard is still in the air 90 ticks after a jump") \
		.is_true()
