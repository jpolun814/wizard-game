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


## One live run on its own fresh stage (each role gets a stage of its own, as movement_replay_test gives each run its own world):
## the wizard's peer is set to `peer` for the run, and put back to 0 before the stage is closed.
func _live_run(peer: int) -> Dictionary:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena := host.current as Arena
	var wizard := arena.player
	wizard.infinite_time = 0.0
	var updraft := Updraft.new()
	arena.add_child(updraft)  # (added after the wizard, so the engine gives the wizard's turn first, then the updraft's, as in a match)
	updraft.global_position = wizard.global_position  # (its _ready finds the ground under this point)
	await SuiteRoom.frames(self, 2)
	wizard.peer = peer
	var snaps: Array = await _live(wizard)
	return {"host": host, "wizard": wizard, "updraft": updraft, "snaps": snaps}


func _close(run: Dictionary) -> void:
	(run["wizard"] as Wizard).peer = 0
	(run["host"] as MatchHost).queue_free()
	await SuiteRoom.frames(self, 2)


## The server's copy of a person (a peer id that is not this machine's, so WizardNet.is_mine is false) and the person's own
## machine (peer = Net.my_id(), as the spawn code gives it) must lift the body the same, tick by tick. This is the in-process
## form of what sweep_check:w3 judges over a link: a role-dependent branch in the node.
func test_the_server_and_the_persons_machine_agree_on_the_updraft_lift() -> void:
	var server := await _live_run(2)
	var coverage: Dictionary = Replay.coverage(server["snaps"])
	assert_int(coverage["air"]).override_failure_message(
		"the run never left the ground, so it did not reach the updraft (coverage %s)" % str(coverage)).is_greater(0)
	await _close(server)
	var person := await _live_run(Net.my_id())
	var problems := Replay.compare("the person's machine against the server", server["snaps"], person["snaps"], 1)
	assert_int(problems.size()).override_failure_message(
		"the updraft lifts a person's wizard differently on their machine (%d ticks differ; first: %s)" % [
			problems.size(), problems[0] if not problems.is_empty() else ""]).is_equal(0)
	# a correction on the person's machine: set back inside the column and replayed as WizardPredict does it, with the
	# updraft's own physics off, so the lift comes only from its touch hook
	var wizard: Wizard = person["wizard"]
	var snaps: Array = person["snaps"]
	(person["updraft"] as Updraft).set_physics_process(false)
	Replay.restore(wizard, snaps[RESTORE_AT - 1])
	WizardStep.refresh_contact(wizard)
	wizard.set_physics_process(false)
	wizard.replaying = true
	for tick in range(RESTORE_AT, TICKS):
		await wizard.get_tree().physics_frame
		wizard.replay_back = TICKS - 1 - tick
		WizardStep.tick(wizard, InputRecord.new(), _delta)
	wizard.replaying = false
	wizard.replay_back = 0
	var gaps: Dictionary = Replay.differences(snaps[TICKS - 1], Replay.snapshot(wizard))
	var names := ", ".join(PackedStringArray(gaps.keys()))
	await _close(person)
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
