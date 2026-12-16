extends GdUnitTestSuite
## Layer: scene (SuiteStage: flat ground, one wizard, a rival whose AI is off; no world). The in-process form of the effects
## the sweep_check:w3 cases (sinkhole, updraft, vacuum), which the old network check judged over a link before it was removed. Each case is one effect, placed the way the match places it,
## and is run in two roles:
##   server   the server's copy of a person: the wizard's peer is another id, so WizardNet.is_mine is false
##   person   the person's own machine: peer = Net.my_id(), as the spawn code gives it, so WizardNet.is_mine is true
## Both roles keep this machine's authority. Limit: code gated on is_likeness() (WizardBody.drain, pay_max, fall_asleep) is not
## compared. On the stage a body without authority is not driven at all (tried 2026-12-16: every role then differs from tick 0),
## so those gates need the prediction machinery, not this test. The vacuum's drowning path (lungs.tick, drown, lose_max,
## check_death, Mending.lost) has no such gate.
## Both roles must agree tick by tick, and a body set back inside the effect and replayed must reach the same state.
## Each role runs on its own fresh stage, so the ground one role digs cannot reach the other.
## Where a machine's own dig returns early (Terrain.dig, SpellTargets.decides), the person role is handed the server's dig by the
## receiver Terrain.dug, as that machine is (sinkhole).
## Header limits: one effect per case, flat ground, one wizard in the room. The sinkhole's replay starts five ticks after its dig
## (so the first ticks of the fall are replayed); a correction from before the dig is not covered. The vacuum's replay starts
## inside the smother: breath ticks inside WizardStep.tick (wizard_step.gd, then wizard_body.gd tick_timers), so the drowning is
## replayed too.

const Replay := preload("res://tests/scene/movement_replay_test.gd")
const SETTLE_FRAMES := 90
const SHORT_TICKS := 120
const RESTORE_AT := 40  # the replay starts here (for the updraft: the body has risen into the column by then)
# the replay half of a case: NO_REPLAY skips it; REPLAY_MUST_MATCH must match; a number is a known bug (its issue) that keeps it red
const NO_REPLAY := -2
const REPLAY_MUST_MATCH := -1

var _delta := 1.0 / float(maxi(Engine.physics_ticks_per_second, 1))


## One live run on a fresh stage. `place` puts the effect on the stage (it returns the node that acts, or null). `peer` is the
## wizard's id for the run. `dig_tick` and `dig_args`: when the server's dig is handed to the person's machine, the receiver is
## called right after that tick's snapshot with those arguments (the person's run only; -1 for none). Returns what the run recorded.
func _run(peer: int, place: Callable, dig_tick: int, dig_args: Array, ticks: int) -> Dictionary:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.rivals = 1
	var host := await SuiteRoom.open_node(self, stage)
	var arena := host.current as Arena
	# (the rivals' brains go before the settle frames: an awake AI rival cast a Golem on itself during them, and its quake
	# then hurt the person's wizard in one run only)
	for other: Node in arena.get_tree().get_nodes_in_group("wizards"):
		if other is Wizard and other != arena.player:
			(other as Wizard).brain = null
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var wizard := arena.player
	wizard.infinite_time = 0.0
	wizard.peer = peer
	var start := wizard.global_position
	var effect = place.call(arena, wizard, _rival_of(arena, wizard))
	if peer == Net.my_id() and effect != null and "ground" in effect:
		effect.ground = null  # (this machine's own dig returns early: the server's dig arrives through Terrain.dug)
		effect.ridge = null
	await SuiteRoom.frames(self, 2)
	var terrain := arena.terrain()
	var record := {"changed_tick": -1, "args": [], "host": host, "wizard": wizard, "terrain": terrain, "effect": effect}
	var tape: Array[InputRecord] = []
	for tick in ticks:
		tape.append(InputRecord.new())
	SuiteTape.give(wizard, tape)
	wizard.set_physics_process(true)
	var snaps: Array = []
	var probes: Array = []
	var seen := [-1]
	var on_change := func(_area: Rect2) -> void:
		if seen[0] < 0 and effect != null and is_instance_valid(effect) and "half_width" in effect:
			seen[0] = snaps.size() - 1  # (the last snapshot appended: the change came in the frame after it)
			record["args"] = [effect.global_position, effect.half_width, effect.depth, effect.profile]
	terrain.changed.connect(on_change)
	for tick in ticks:
		await wizard.get_tree().physics_frame
		snaps.append(Replay.snapshot(wizard))
		probes.append([wizard.lungs.air, wizard.lungs.holding()])
		# (the server's sinkhole digs after the wizard's tick in its frame, so the person's machine is handed the dig right
		# after the same snapshot)
		if tick == dig_tick and not dig_args.is_empty():
			terrain.dug(dig_args[0], dig_args[1], dig_args[2], dig_args[3])
	wizard.set_physics_process(false)
	terrain.changed.disconnect(on_change)
	record["changed_tick"] = seen[0]
	record["snaps"] = snaps
	record["probes"] = probes
	record["solid"] = _solid_count(terrain, start)  # (the same spot in both roles: where the body began, not where it ended)
	record["smothered"] = wizard.lungs.smothered
	return record


func _rival_of(arena: Arena, wizard: Wizard) -> Wizard:
	for other: Node in arena.get_tree().get_nodes_in_group("wizards"):
		if other is Wizard and other != wizard:
			return other as Wizard
	return null


## How much ground there is around the fall: the pit each role digs must be the same pit.
func _solid_count(ground: Terrain, around: Vector2) -> int:
	var count := 0
	for dx in range(-80, 81, 8):
		for dy in range(-40, 121, 8):
			if ground.solid_at(around + Vector2(dx, dy)):
				count += 1
	return count


func _close(run: Dictionary) -> void:
	var wizard: Wizard = run["wizard"]
	wizard.peer = 0
	(run["host"] as MatchHost).queue_free()
	await SuiteRoom.frames(self, 2)


## The replay half of a case: a correction set back inside the effect, replayed as WizardPredict does it (replaying, replay_back),
## with the effect's own physics off, so the effect acts only through its touch hook or the body's own tick.
func _replay_matches(run: Dictionary, effect_physics_off: Array, restore_at: int, ticks: int) -> Dictionary:
	var wizard: Wizard = run["wizard"]
	var snaps: Array = run["snaps"]
	for node: Node in effect_physics_off:
		if is_instance_valid(node):
			node.set_physics_process(false)
	Replay.restore(wizard, snaps[restore_at - 1])
	WizardStep.refresh_contact(wizard)
	wizard.set_physics_process(false)
	wizard.replaying = true
	for tick in range(restore_at, ticks):
		await wizard.get_tree().physics_frame
		wizard.replay_back = ticks - 1 - tick
		WizardStep.tick(wizard, InputRecord.new(), _delta)
	wizard.replaying = false
	wizard.replay_back = 0
	return Replay.differences(snaps[ticks - 1], Replay.snapshot(wizard))


## `expect_air`: the run must leave the ground (updraft, sinkhole). `dig`: the server's run must change the ground, and the
## person's machine is handed that dig. `restore_at` is where the replay starts.
func _check_roles(what: String, place: Callable, dig: bool, expect_air: bool, expect_drown: bool, ticks: int, restore_at: int, replay: int) -> void:
	var server := await _run(2, place, -1, [], ticks)
	var server_snaps: Array = server["snaps"]
	assert_bool(server["effect"] != null).override_failure_message("%s: the effect was not placed" % what).is_true()
	if expect_air:
		var coverage: Dictionary = Replay.coverage(server_snaps)
		assert_int(coverage["air"]).override_failure_message(
			"%s: the run never left the ground, so it did not reach the effect (coverage %s)" % [what, str(coverage)]).is_greater(0)
	if expect_drown:
		var breathless := -1
		var smothered_at := -1
		for i in server["probes"].size():
			if smothered_at < 0 and bool(server["probes"][i][1]):
				smothered_at = i
			if breathless < 0 and float(server["probes"][i][0]) <= 0.0:
				breathless = i
		assert_int(smothered_at).override_failure_message("%s: the wizard never held its breath (the effect did not reach the person)" % what).is_greater_equal(0)
		assert_int(breathless).override_failure_message("%s: the air never ran out in %d ticks, so no drowning was reached" % [what, ticks]).is_greater_equal(0)
	var dig_tick: int = server["changed_tick"]
	if dig:
		assert_int(dig_tick).override_failure_message(
			"%s: the server's run changed no ground: the effect did not dig in %d ticks" % [what, ticks]).is_greater_equal(0)
	var args: Array = server["args"]
	await _close(server)
	var person := await _run(Net.my_id(), place, dig_tick, args, ticks)
	assert_int(person["solid"]).override_failure_message(
		"%s: the ground around the fall differs: the server has %d solid samples, the person's machine %d" % [
			what, server["solid"], person["solid"]]).is_equal(server["solid"])
	var problems := Replay.compare("%s: the person's machine against the server" % what, server_snaps, person["snaps"], 1)
	assert_int(problems.size()).override_failure_message(
		"%s: the person's machine and the server disagree (%d ticks differ; first: %s)" % [
			what, problems.size(), problems[0] if not problems.is_empty() else ""]).is_equal(0)
	var breath_gap := -1
	for i in server["probes"].size():
		if server["probes"][i] != person["probes"][i]:
			breath_gap = i
			break
	assert_int(breath_gap).override_failure_message(
		"%s: breath differs between the roles from tick %d: server %s, person %s" % [
			what, breath_gap, str(server["probes"][breath_gap]) if breath_gap >= 0 else "",
			str(person["probes"][breath_gap]) if breath_gap >= 0 else ""]).is_equal(-1)
	if replay == NO_REPLAY:
		await _close(person)
		return
	var effect_node: Node = person["effect"]
	var replay_from := maxi(RESTORE_AT, dig_tick + 5) if dig else restore_at  # (after a dig: five ticks on, so the fall is replayed)
	var gaps := await _replay_matches(person, [effect_node] if effect_node != null else [], replay_from, ticks)
	var names := ", ".join(PackedStringArray(gaps.keys()))
	await _close(person)
	var known := "" if replay == REPLAY_MUST_MATCH else " (a known bug, red on purpose until #%d is decided)" % replay
	assert_int(gaps.size()).override_failure_message(
		"%s: a body set back inside it replays %d fields differently: %s%s" % [what, gaps.size(), names, known]).is_equal(0)


func _place_updraft(arena: Arena, wizard: Wizard, _rival: Wizard) -> Node:
	var updraft := Updraft.new()
	arena.add_child(updraft)  # (added after the wizard, so the engine gives the wizard's turn first, then the updraft's, as in a match)
	updraft.global_position = wizard.global_position  # (its _ready finds the ground under this point)
	return updraft


## The sinkhole as the match casts it: a U drawn at the caster's feet, from the rival (sweep_server's line for "sinkhole").
func _place_sinkhole(arena: Arena, wizard: Wizard, rival: Wizard) -> Node:
	var at := wizard.center()
	var line := PackedVector2Array([at + Vector2(-60, 40), at + Vector2(0, 40), at + Vector2(60, 40)])
	var info := {"rect": Rect2(at + Vector2(-60, -40), Vector2(120, 80)), "start": at, "extent": Vector2(120, 80),
		"accuracy": 1.0, "line": line, "length": 120.0}
	arena.casting.casts_to_persons("Sinkhole", "shape", at, 0.0, info, rival, 0)
	var holes := arena.find_children("*", "Sinkhole", true, false)
	return holes[0] as Node if not holes.is_empty() else null


## The vacuum as sweep_server casts it: the rival casts it at the person (sweep_server lines 189-191).
func _place_vacuum(arena: Arena, wizard: Wizard, rival: Wizard) -> Node:
	var at := wizard.center()
	var info := {"rect": Rect2(at + Vector2(-60, -40), Vector2(120, 80)), "start": at, "extent": Vector2(120, 80),
		"accuracy": 1.0, "line": PackedVector2Array([at]), "length": 0.0}
	arena.casting.casts_to_persons("Vacuum", "positional", at, 0.0, info, rival, 0)
	var vacuums := arena.find_children("*", "Vacuum", true, false)
	return vacuums[0] as Node if not vacuums.is_empty() else null


func test_updraft_the_server_and_the_persons_machine_agree_and_a_replay_matches() -> void:
	await _check_roles("updraft", _place_updraft, false, true, false, SHORT_TICKS, RESTORE_AT, REPLAY_MUST_MATCH)


func test_sinkhole_the_server_and_the_persons_machine_agree_and_a_replay_matches() -> void:
	# (the replay starts five ticks after the dig, so the first ticks of the fall are replayed: see the header)
	await _check_roles("sinkhole", _place_sinkhole, true, true, false, SHORT_TICKS, -1, REPLAY_MUST_MATCH)


## Long enough to run out of breath and drown: Lungs.BREATH seconds, then the drowning starts.
func _vacuum_ticks() -> int:
	return ceili((Lungs.BREATH + 1.0) * float(Engine.physics_ticks_per_second))


## Must stay green: the server's and the person's copies agree on the vacuum, the breath and the drowning.
func test_vacuum_the_server_and_the_persons_machine_agree_on_breath_and_drowning() -> void:
	await _check_roles("vacuum", _place_vacuum, false, false, true, _vacuum_ticks(), RESTORE_AT, NO_REPLAY)


## RED ON PURPOSE: a correction does not restore breath (issue #72). Stays red until the owner decides how to fix it.
func test_vacuum_a_replay_of_a_correction_matches_known_breath_bug_72() -> void:
	await _check_roles("vacuum", _place_vacuum, false, false, true, _vacuum_ticks(), RESTORE_AT, 72)
