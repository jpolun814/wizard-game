class_name EffectRoles
extends RefCounted
## Runs one effect in one role on its own fresh stage (SuiteStage, one wizard, the rivals' brains off), and replays a correction
## of it the way WizardPredict does. The effect tests (tests/scene/sweep_effects_replay_test.gd and the files after it) place the
## effect and make the assertions; this returns what was seen and does not judge it. Role: `peer` is the wizard's id for the run:
## 2 is the server's copy of a person (WizardNet.is_mine false), Net.my_id() is the person's own machine (is_mine true).
## Both roles keep this machine's authority: on the stage a body without authority is not driven at all, so code gated on
## is_likeness() is not compared here (see the header of sweep_effects_replay_test.gd).

const Replay := preload("res://tests/scene/movement_replay_test.gd")
const SETTLE_FRAMES := 90

var _test: GdUnitTestSuite
var _delta := 1.0 / float(maxi(Engine.physics_ticks_per_second, 1))


func _init(test: GdUnitTestSuite) -> void:
	_test = test


## One live run. `place` (a Callable taking arena, wizard, rival) puts the effect on the stage and returns the node that acts, or
## null. `dig_tick` and `dig_args`: when the server's dig is handed to this machine, the receiver is called right after that tick's
## snapshot with those arguments (the person's run only; -1 and [] for none). Returns: snaps (one per tick), probes ([air, holding]
## per tick), changed_tick (the snapshot index the ground changed in, or -1), args (the dig's arguments, for the person's run),
## solid (solid samples around the start), effect, wizard, terrain, arena, host.
func run(peer: int, place: Callable, dig_tick: int, dig_args: Array, ticks: int) -> Dictionary:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.rivals = 1
	var host := await SuiteRoom.open_node(_test, stage)
	var arena := host.current as Arena
	# (the rivals' brains go before the settle frames: an awake AI rival cast a Golem on itself during them, and its quake
	# then hurt the person's wizard in one run only)
	for other: Node in arena.get_tree().get_nodes_in_group("wizards"):
		if other is Wizard and other != arena.player:
			(other as Wizard).brain = null
	await SuiteRoom.frames(_test, SETTLE_FRAMES)
	var wizard := arena.player
	wizard.infinite_time = 0.0
	wizard.peer = peer
	var start := wizard.global_position
	var effect = place.call(arena, wizard, rival_of(arena, wizard))
	if peer == Net.my_id() and effect != null and "ground" in effect:
		effect.ground = null  # (this machine's own dig returns early: the server's dig arrives through Terrain.dug)
		effect.ridge = null
	await SuiteRoom.frames(_test, 2)
	var terrain := arena.terrain()
	var record := {"changed_tick": -1, "args": [], "host": host, "wizard": wizard, "terrain": terrain, "effect": effect, "arena": arena}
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
	record["solid"] = solid_count(terrain, start)  # (the same spot in both roles: where the body began, not where it ended)
	return record


## Ends a run: the wizard stops being a person's and its host is freed.
func close(run_record: Dictionary) -> void:
	(run_record["wizard"] as Wizard).peer = 0
	(run_record["host"] as MatchHost).queue_free()
	await SuiteRoom.frames(_test, 2)


## The replay half: the body is set back to the snapshot at `restore_at - 1` and stepped through WizardStep.tick to `ticks`, as
## WizardPredict does it (replaying, replay_back), with the effect's own physics off. Returns the fields that differ from the live
## run's last snapshot (an empty dictionary when the replay matches).
func replay(run_record: Dictionary, effect_physics_off: Array, restore_at: int, ticks: int) -> Dictionary:
	var wizard: Wizard = run_record["wizard"]
	var snaps: Array = run_record["snaps"]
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


## The first tick at which the two runs' breath (air and holding) differ, or -1.
static func breath_gap(server: Dictionary, person: Dictionary) -> int:
	for i in server["probes"].size():
		if server["probes"][i] != person["probes"][i]:
			return i
	return -1


## How much ground there is around the fall: the pit each role digs must be the same pit.
static func solid_count(ground: Terrain, around: Vector2) -> int:
	var count := 0
	for dx in range(-80, 81, 8):
		for dy in range(-40, 121, 8):
			if ground.solid_at(around + Vector2(dx, dy)):
				count += 1
	return count


static func rival_of(arena: Arena, wizard: Wizard) -> Wizard:
	for other: Node in arena.get_tree().get_nodes_in_group("wizards"):
		if other is Wizard and other != wizard:
			return other as Wizard
	return null
