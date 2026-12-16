extends GdUnitTestSuite
## Layer: scene (SuiteStage: flat ground, one wizard, a rival; no world). The in-process form of the effects sweep_check:w3 judged
## over a link (sinkhole, updraft, vacuum). Each case is one effect, placed the way the match places it, and is run in two roles:
##   server   the server's copy of a person: the wizard's peer is another id, so WizardNet.is_mine is false
##   person   the person's own machine: peer = Net.my_id(), as the spawn code gives it; the effect's dig, if any, arrives as the
##            receiver call the machine gets (Terrain.dug), because the machine's own dig returns early
## Both roles must agree tick by tick, and a body set back inside the effect and replayed must reach the same state.
## Each role runs on a fresh stage, so the ground one role digs cannot reach the other (movement_replay_test does the same).
## Header limit: one effect per case, flat ground, one wizard in the room. A sinkhole's replay starts five ticks after its dig
## (so the first ticks of the fall are replayed); a correction from before the dig is not covered.

const Replay := preload("res://tests/scene/movement_replay_test.gd")
const SETTLE_FRAMES := 90
const TICKS := 120
const RESTORE_AT := 40  # the replay starts here (for the updraft: the body has risen into the column by then)

var _delta := 1.0 / float(maxi(Engine.physics_ticks_per_second, 1))


## One live run on a fresh stage. `place` puts the effect on the stage (it returns the node that acts, or null). `peer` is the
## wizard's id for the run. `dig_tick` and `dig_args`: when the server's dig is handed to the person's machine, the receiver is
## called at that tick with those arguments (the person's run only; -1 for none). Returns what the run recorded.
func _run(peer: int, place: Callable, dig_tick: int, dig_args: Array) -> Dictionary:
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
	var rival: Wizard = null
	for other: Node in arena.get_tree().get_nodes_in_group("wizards"):
		if other is Wizard and other != wizard:
			rival = other
			(other as Wizard).brain = null
	var effect = place.call(arena, wizard, rival)
	if peer == Net.my_id() and effect != null and "ground" in effect:
		effect.ground = null  # (this machine's own dig returns early: the server's dig arrives through Terrain.dug)
		effect.ridge = null
	await SuiteRoom.frames(self, 2)
	var terrain := arena.terrain()
	var record := {"changed_tick": -1, "args": [], "host": host, "wizard": wizard, "arena": arena, "terrain": terrain}
	var tape: Array[InputRecord] = []
	for tick in TICKS:
		tape.append(InputRecord.new())
	SuiteTape.give(wizard, tape)
	wizard.set_physics_process(true)
	var snaps: Array = []
	var seen := [-1]
	var on_change := func(_area: Rect2) -> void:
		if seen[0] < 0 and effect != null and is_instance_valid(effect) and "half_width" in effect:
			seen[0] = snaps.size() - 1  # (the last snapshot appended: the change came in the frame after it)
			record["args"] = [effect.global_position, effect.half_width, effect.depth, effect.profile]
	terrain.changed.connect(on_change)
	for tick in TICKS:
		await wizard.get_tree().physics_frame
		snaps.append(Replay.snapshot(wizard))
		# (the server's changed signal fires in the frame after the last snapshot appended, so the dig is recorded as that
		# snapshot's index; the person's machine is handed the dig right after the same snapshot)
		if tick == dig_tick and not dig_args.is_empty():
			terrain.dug(dig_args[0], dig_args[1], dig_args[2], dig_args[3])
	wizard.set_physics_process(false)
	terrain.changed.disconnect(on_change)
	record["changed_tick"] = seen[0]
	record["snaps"] = snaps
	record["solid"] = _solid_count(terrain, start)  # (the same spot in both roles: where the body began, not where it ended)
	record["effect"] = effect
	return record


## How much ground there is around the fall: the pit each role digs must be the same pit.
func _solid_count(ground: Terrain, around: Vector2) -> int:
	var count := 0
	for dx in range(-80, 81, 8):
		for dy in range(-40, 121, 8):
			if ground.solid_at(around + Vector2(dx, dy)):
				count += 1
	return count


func _close(run: Dictionary) -> void:
	(run["wizard"] as Wizard).peer = 0
	(run["host"] as MatchHost).queue_free()
	await SuiteRoom.frames(self, 2)


## The replay half of a case: a correction set back inside the effect, replayed as WizardPredict does it (replaying, replay_back),
## with the effect's own physics off, so the effect acts only through its touch hook (or not at all where it has none).
func _replay_matches(run: Dictionary, effect_physics_off: Array, restore_at: int) -> Dictionary:
	var wizard: Wizard = run["wizard"]
	var snaps: Array = run["snaps"]
	for node: Node in effect_physics_off:
		if is_instance_valid(node):
			node.set_physics_process(false)
	Replay.restore(wizard, snaps[restore_at - 1])
	WizardStep.refresh_contact(wizard)
	wizard.set_physics_process(false)
	wizard.replaying = true
	for tick in range(restore_at, TICKS):
		await wizard.get_tree().physics_frame
		wizard.replay_back = TICKS - 1 - tick
		WizardStep.tick(wizard, InputRecord.new(), _delta)
	wizard.replaying = false
	wizard.replay_back = 0
	return Replay.differences(snaps[TICKS - 1], Replay.snapshot(wizard))


func _check_roles(what: String, place: Callable, dig: bool) -> void:
	var server := await _run(2, place, -1, [])
	var server_snaps: Array = server["snaps"]
	var coverage: Dictionary = Replay.coverage(server_snaps)
	assert_int(coverage["air"]).override_failure_message(
		"%s: the run never left the ground, so it did not reach the effect (coverage %s)" % [what, str(coverage)]).is_greater(0)
	var dig_tick: int = server["changed_tick"]
	if dig:
		assert_int(dig_tick).override_failure_message(
			"%s: the server's run changed no ground: the effect did not dig in %d ticks" % [what, TICKS]).is_greater_equal(0)
	var args: Array = server["args"]
	await _close(server)
	var person := await _run(Net.my_id(), place, dig_tick, args)
	assert_int(person["solid"]).override_failure_message("%s: the ground around the fall differs: the server has %d solid samples, the person's machine %d" % [what, server["solid"], person["solid"]]).is_equal(server["solid"])
	var problems := Replay.compare("%s: the person's machine against the server" % what, server_snaps, person["snaps"], 1)
	assert_int(problems.size()).override_failure_message(
		"%s: the person's machine and the server disagree (%d ticks differ; first: %s)" % [
			what, problems.size(), problems[0] if not problems.is_empty() else ""]).is_equal(0)
	var restore_at := maxi(RESTORE_AT, dig_tick + 5) if dig else RESTORE_AT
	var effect_node: Node = person["effect"]
	var gaps := await _replay_matches(person, [effect_node] if effect_node != null else [], restore_at)
	var names := ", ".join(PackedStringArray(gaps.keys()))
	await _close(person)
	assert_int(gaps.size()).override_failure_message(
		"%s: a body set back inside it replays %d fields differently: %s" % [what, gaps.size(), names]).is_equal(0)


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


func test_updraft_the_server_and_the_persons_machine_agree_and_a_replay_matches() -> void:
	await _check_roles("updraft", _place_updraft, false)


func test_sinkhole_the_server_and_the_persons_machine_agree_and_a_replay_matches() -> void:
	await _check_roles("sinkhole", _place_sinkhole, true)
