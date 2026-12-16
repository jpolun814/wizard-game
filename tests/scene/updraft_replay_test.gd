extends GdUnitTestSuite
## Layer: scene (SuiteStage: flat ground, one wizard, one Updraft under it; no world).
## Rule: a body in an updraft's column is lifted on each tick the step asks the updraft about (touch), and a body set back to a
## snapshot inside the column, then replayed, reaches the same state as the run that went straight through. This is the in-process
## form of the updraft part of sweep_check:w3 (sinkhole, updraft, vacuum), which judged it over a link.
## Header limit: flat ground and one updraft; the sinkhole and vacuum parts of w3 are not covered here.
## The replay helpers (snapshot, restore, differences, coverage) are movement_replay_test's own static functions, not a copy.

const Replay := preload("res://tests/scene/movement_replay_test.gd")
const SETTLE_FRAMES := 90
const TICKS := 120
const RESTORE_AT := 40  # the replay starts here: the body has risen into the column by then

var _delta := 1.0 / float(maxi(Engine.physics_ticks_per_second, 1))


func _room() -> Arena:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	return host.current as Arena


func test_a_body_set_back_inside_an_updraft_replays_the_same_state() -> void:
	var arena := await _room()
	var wizard := arena.player
	wizard.infinite_time = 0.0
	var updraft := Updraft.new()
	arena.add_child(updraft)  # (added after the wizard, so the engine gives the wizard's turn first, then the updraft's, as in a match)
	updraft.global_position = wizard.global_position  # (its _ready finds the ground under this point)
	await SuiteRoom.frames(self, 2)
	# live: the wizard's own physics ticks (the step), then the updraft's own physics lifts the body, one tick per physics frame
	var tape: Array[InputRecord] = []
	for tick in TICKS:
		tape.append(InputRecord.new())
	SuiteTape.give(wizard, tape)
	var reference: Array = []
	for tick in TICKS:
		await wizard.get_tree().physics_frame
		reference.append(Replay.snapshot(wizard))
	var coverage: Dictionary = Replay.coverage(reference)
	assert_int(coverage["air"]).override_failure_message(
		"the run never left the ground, so it did not reach the updraft (coverage %s)" % str(coverage)).is_greater(0)
	# a correction: set back inside the column and replayed as WizardPredict does it (replaying, replay_back), with the
	# updraft's own physics off, so the lift comes only from its touch hook, the way a person's machine gets it
	wizard.set_physics_process(false)
	updraft.set_physics_process(false)
	Replay.restore(wizard, reference[RESTORE_AT - 1])
	WizardStep.refresh_contact(wizard)
	wizard.replaying = true
	for tick in range(RESTORE_AT, TICKS):
		await wizard.get_tree().physics_frame
		wizard.replay_back = TICKS - 1 - tick
		WizardStep.tick(wizard, InputRecord.new(), _delta)
	wizard.replaying = false
	wizard.replay_back = 0
	var gaps: Dictionary = Replay.differences(reference[TICKS - 1], Replay.snapshot(wizard))
	var names := ", ".join(PackedStringArray(gaps.keys()))
	assert_int(gaps.size()).override_failure_message(
		"a body set back inside an updraft replays %d fields differently: %s" % [gaps.size(), names]).is_equal(0)
