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


## The live body is run twice from the same start: once as the server's copy of a person (a peer id that is not this machine's, so
## WizardNet.is_mine is false) and once as the person's own machine (peer = Net.my_id(), as the spawn code gives it). The two must
## agree tick by tick. This is the in-process form of what sweep_check:w3 judges over a link: a role-dependent branch in the node.
func test_the_server_and_the_persons_machine_agree_on_the_updraft_lift() -> void:
	var arena := await _room()
	var wizard := arena.player
	wizard.infinite_time = 0.0
	var updraft := Updraft.new()
	arena.add_child(updraft)  # (added after the wizard, so the engine gives the wizard's turn first, then the updraft's, as in a match)
	updraft.global_position = wizard.global_position  # (its _ready finds the ground under this point)
	await SuiteRoom.frames(self, 2)
	var start: Dictionary = Replay.snapshot(wizard)
	wizard.peer = 2  # the server's copy of a person: not this machine's id
	var server_run: Array = await _live(wizard)
	var coverage: Dictionary = Replay.coverage(server_run)
	assert_int(coverage["air"]).override_failure_message(
		"the run never left the ground, so it did not reach the updraft (coverage %s)" % str(coverage)).is_greater(0)
	Replay.restore(wizard, start)
	WizardStep.refresh_contact(wizard)
	wizard.peer = Net.my_id()  # the person's machine: the id the spawn code gives its own wizard
	var person_run: Array = await _live(wizard)
	var problems := Replay.compare("the person's machine against the server", server_run, person_run, 1)
	assert_int(problems.size()).override_failure_message(
		"the updraft lifts a person's wizard differently on their machine (%d ticks differ; first: %s)" % [
			problems.size(), problems[0] if not problems.is_empty() else ""]).is_equal(0)
	# a correction on the person's machine: set back inside the column and replayed as WizardPredict does it, with the
	# updraft's own physics off, so the lift comes only from its touch hook
	updraft.set_physics_process(false)
	Replay.restore(wizard, person_run[RESTORE_AT - 1])
	WizardStep.refresh_contact(wizard)
	wizard.set_physics_process(false)
	wizard.replaying = true
	for tick in range(RESTORE_AT, TICKS):
		await wizard.get_tree().physics_frame
		wizard.replay_back = TICKS - 1 - tick
		WizardStep.tick(wizard, InputRecord.new(), _delta)
	wizard.replaying = false
	wizard.replay_back = 0
	var gaps: Dictionary = Replay.differences(person_run[TICKS - 1], Replay.snapshot(wizard))
	var names := ", ".join(PackedStringArray(gaps.keys()))
	assert_int(gaps.size()).override_failure_message(
		"a body set back inside an updraft replays %d fields differently: %s" % [gaps.size(), names]).is_equal(0)


## One live run: the wizard's own physics ticks, one per physics frame, with the updraft's own turn after them.
func _live(wizard: Wizard) -> Array:
	var tape: Array[InputRecord] = []
	for tick in TICKS:
		tape.append(InputRecord.new())
	SuiteTape.give(wizard, tape)
	wizard.set_physics_process(true)
	var snaps: Array = []
	for tick in TICKS:
		await wizard.get_tree().physics_frame
		snaps.append(Replay.snapshot(wizard))
	wizard.set_physics_process(false)
	return snaps
