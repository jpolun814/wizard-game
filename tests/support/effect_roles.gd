class_name EffectRoles
extends RefCounted
## Runs one effect in one role on its own fresh stage (SuiteStage, one wizard, the rivals' brains off), and replays a correction
## of it the way WizardPredict does it. The effect tests (tests/scene/sweep_effects_replay_test.gd and the files after it) place the
## effect and make the assertions; this returns what was seen and does not judge it.
##
## Roles. `peer` is the wizard's id for the run: 2 is the server's copy of a person (WizardNet.is_mine false). The person's own
## machine is the "seat" run (options.seat): a SeatPeer makes this machine the id 2 that is not the server, Net.server_drives is on,
## and the wizard is the person's, so its own physics goes through WizardPredict.step, as on a person's machine. The seat is taken
## before the effect is placed (so decides() is false when the effect is made), and its counters start again just before the walk.
##
## The feed (options.feed = the server run's record): each frame the server's own snapshot for that frame is handed to the real
## receive path (Net._receive_snapshot), as the server's packet would be, with no delay. Net's counters (snapped_px, snaps_applied,
## snaps_skipped) are read by the caller. Without the feed the person run is the plain two-role comparison (the w3 cases).
##
## Cadence (options.feed with options.delay): the server sends a snapshot only on its send ticks, NetSnapshot.SEND_EVERY (Net: _ticks %
## SEND_EVERY == 0). The seat is fed a server frame only on those frames, so the share bar's denominator is the link's, not one per tick.
## The walk starts at phase 0 of the server's count.
## Limit (without the feed): both roles keep this machine's authority, so code gated on is_likeness() is not compared. The seat run
## with the feed is the one place a person's wizard is a likeness of the server's word.
##
## options.probe: a Callable(wizard) -> bool run each frame on the run's wizard; the results come back as record["probe"].

const Replay := preload("res://tests/scene/movement_replay_test.gd")
const SweepCheck := preload("res://tests/checks/sweep_check.gd")
const SETTLE_FRAMES := 90

var _test: GdUnitTestSuite
var _delta := 1.0 / float(maxi(Engine.physics_ticks_per_second, 1))
var _kept_peer: MultiplayerPeer = null
var _kept_drives := false
# what the feed writes on Net (an autoload shared by every test in a pack), saved when a seat is taken and put back when it is given up
var _kept_net := {}


func _init(test: GdUnitTestSuite) -> void:
	_test = test


## One live run. `place` (a Callable taking arena, wizard, rival) puts the effect on the stage and returns the node that acts, or
## null. `dig_tick` and `dig_args`: when the server's dig is handed to this machine, the receiver is called right after that tick's
## snapshot with those arguments (-1 and [] for none). `options`: "seat" (bool: this is the person's machine), "walk" (bool: the
## person walks right and left a second each), "feed" (the server run's record, see above). Returns: snaps (one per tick, the
## Replay snapshot), probes ([air, holding] per tick), own (WizardState.snapshot per tick), states (the states the server sends per
## tick), snapped (Net.snapped_px per tick, for the person's run), changed_tick, args, solid, effect, wizard, terrain, host.
func run(peer: int, place: Callable, dig_tick: int, dig_args: Array, ticks: int, options: Dictionary = {}) -> Dictionary:
	var seat: bool = options.get("seat", false)
	if seat:
		peer = SeatPeer.ID
	# (every Net field the feed writes is saved before any of them is zeroed, for every run: close puts them back)
	_kept_net = {"acked": Net.acked, "own_position": Net.own_position, "snaps": Net.snaps, "watching": Net.watching.duplicate(),
		"fall_told": Net._fall_told if is_instance_valid(Net._fall_told) else null, "held": Net._held, "input_ticks": Net.input_ticks, "snapped_px": Net.snapped_px,
		"snaps_applied": Net.snaps_applied, "snaps_skipped": Net.snaps_skipped}
	Net.input_ticks = 0  # (the catch-up count of a cast placed here starts from 0, whatever earlier files left behind)
	Net.snapped_px = 0.0
	Net.snaps_applied = 0
	Net.snaps_skipped = 0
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
	if seat:
		# the person's machine is in place before anything is cast on it: a cast that arrives while decides() is still true would hurt
		# the person here too (a second server), where a match's person only gets the server's word
		_kept_peer = Net.multiplayer.multiplayer_peer
		_kept_drives = Net.server_drives
		Net.snaps = NetSnapshot.Buffer.new()  # (the feed's own buffers: the person's copies are not the ones another test reads)
		Net._held = NetSnapshot.Held.new()
		Net.acked = 0
		Net.watching = []
		Net._fall_told = null
		Net.multiplayer.multiplayer_peer = SeatPeer.new()
		Net.server_drives = true
		wizard.name = WizardNet.name_for(peer)  # (the feed finds the person's wizard by this name, as Net does)
		_test.assert_bool(SpellTargets.decides()).override_failure_message("a seat run places its effect while decides() is true: the person's machine would act as a server").is_false()
	wizard.peer = peer
	var start := wizard.global_position
	var cast_at: int = options.get("cast_at", -1)  # (a cast placed inside the walk, after that tick's frame, as a server's cast is)
	var effect = null if cast_at >= 0 else place.call(arena, wizard, rival_of(arena, wizard))
	if peer == Net.my_id() and effect != null and "ground" in effect and not seat:
		effect.ground = null  # (this machine's own dig returns early: the server's dig arrives through Terrain.dug)
		effect.ridge = null
	await SuiteRoom.frames(_test, 2)
	var terrain := arena.terrain()
	var record := {"changed_tick": -1, "args": [], "host": host, "wizard": wizard, "terrain": terrain, "effect": effect, "seat": seat}
	var tape: Array[InputRecord] = []
	for tick in ticks:
		if options.has("tape"):
			tape.append((options["tape"] as Callable).call(tick))
		else:
			tape.append(walk_record(tick) if options.get("walk", false) else InputRecord.new())
	SuiteTape.give(wizard, tape)
	wizard.set_physics_process(true)
	if seat:
		# the steps taken in the frames before the walk (the seat is in place by then) must not be counted: the feed's acks are numbered
		# from the walk, so the counters and the prediction buffers start again here
		Net.input_ticks = 0
		wizard.input_tick = 0
		wizard.predicted.clear()
		wizard.unacked.clear()
		Net.snapped_px = 0.0
		Net.snaps_applied = 0
		Net.snaps_skipped = 0
	var snaps: Array = []
	var probes: Array = []
	var owns: Array = []
	var states: Array = []
	var snapped: Array = []
	var applied: Array = []
	var skipped: Array = []
	var bubbles: Array = []
	var rivals: Array = []  # where the rival stands each tick: a seat's rival follows the server's (options.rival_feed)
	var probed: Array = []
	var seen := [-1]
	var on_change := func(_area: Rect2) -> void:
		if seen[0] < 0 and effect != null and is_instance_valid(effect) and "half_width" in effect:
			seen[0] = snaps.size() - 1  # (the last snapshot appended: the change came in the frame after it)
			record["args"] = [effect.global_position, effect.half_width, effect.depth, effect.profile]
	terrain.changed.connect(on_change)
	var feed: Dictionary = options.get("feed", {})
	for tick in ticks:
		await wizard.get_tree().physics_frame
		snaps.append(Replay.snapshot(wizard))
		probes.append([wizard.lungs.air, wizard.lungs.holding()])
		owns.append(WizardState.snapshot(wizard))
		states.append(WizardNet.shown_states_of(wizard))
		snapped.append(Net.snapped_px)
		applied.append(Net.snaps_applied)
		skipped.append(Net.snaps_skipped)
		if options.has("probe"):
			probed.append(bool((options["probe"] as Callable).call(wizard, tick)))
		rivals.append(rival_of(arena, wizard).global_position)
		bubbles.append(wizard.bubbles.names().duplicate())  # (a copy: names() is the live list, cleared when the state ends)
		if tick == cast_at:  # (after this tick's record: the placement that matches the real link for every push scenario, see sweep_fed_push_test)
			effect = place.call(arena, wizard, rival_of(arena, wizard))
			record["effect"] = effect
		var arrival: Dictionary = options.get("arrival", {})
		if seat and arrival.has("at") and tick == int(arrival["at"]):
			(arrival["call"] as Callable).call(arena, wizard, rival_of(arena, wizard))
		# the server's word for the frame sent `delay` ticks ago: a link that is that many ticks late (options.delay)
		var src: int = tick - int(options.get("delay", 0))
		# the server sends a snapshot only on its own send ticks (Net: _ticks % NetSnapshot.SEND_EVERY == 0). The walk starts on
		# tick 0 of the server's count (phase 0): the send ticks are the walk's frames that are multiples of SEND_EVERY.
		var sent: bool = src >= 0 and src % NetSnapshot.SEND_EVERY == 0
		if seat and options.has("rival_feed") and sent and src < (options["rival_feed"] as Array).size():
			rival_of(arena, wizard).global_position = (options["rival_feed"] as Array)[src]
		if seat and not feed.is_empty() and sent and src < (feed["own"] as Array).size():
			Net._receive_snapshot(NetSnapshot.encode(src, src + 1, feed["own"][src], {}, PackedStringArray(),
				PackedStringArray(), [], {}, feed["states"][src]))
		# (the server's sinkhole digs after the wizard's tick in its frame, so the person's machine is handed the dig right
		# after the same snapshot)
		if tick == dig_tick and not dig_args.is_empty():
			terrain.dug(dig_args[0], dig_args[1], dig_args[2], dig_args[3])
	wizard.set_physics_process(false)
	terrain.changed.disconnect(on_change)
	record["changed_tick"] = seen[0]
	record["snaps"] = snaps
	record["probes"] = probes
	record["own"] = owns
	record["states"] = states
	record["snapped"] = snapped
	record["applied_at"] = applied
	record["skipped_at"] = skipped
	record["bubbles"] = bubbles
	record["rival"] = rivals
	record["probe"] = probed
	record["applied"] = Net.snaps_applied
	record["skipped"] = Net.snaps_skipped
	record["solid"] = solid_count(terrain, start)  # (the same spot in both roles: where the body began, not where it ended)
	return record


## One record of a walk: right for a second, then left for a second, as sweep_check walks (so the walk stays on the ground it began on).
static func walk_record(tick: int) -> InputRecord:
	var rec := InputRecord.new()
	rec.walk = 1.0 if (tick / 60) % 2 == 0 else -1.0
	return rec


## Ends a run: the wizard stops being a person's and its host is freed. A seat run also gives back the peer and the server flag it changed.
func close(run_record: Dictionary) -> void:
	(run_record["wizard"] as Wizard).peer = 0
	if run_record.get("seat", false):
		Net.multiplayer.multiplayer_peer = _kept_peer
		Net.server_drives = _kept_drives
	Net.acked = _kept_net["acked"]
	Net.own_position = _kept_net["own_position"]
	Net.snaps = _kept_net["snaps"]
	Net.watching = _kept_net["watching"]
	Net._fall_told = _kept_net["fall_told"] if is_instance_valid(_kept_net["fall_told"]) else null  # (a wizard of an earlier run may be freed by now)
	Net._held = _kept_net["held"]
	Net.input_ticks = _kept_net["input_ticks"]
	Net.snapped_px = _kept_net["snapped_px"]
	Net.snaps_applied = _kept_net["snaps_applied"]
	Net.snaps_skipped = _kept_net["snaps_skipped"]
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
	wizard.set_physics_process(false)  # (before the wait: the wizard's own tick must not run in the frame that waits)
	# the correction comes at the start of a frame, as WizardPredict.step does it: the body is set back, the ticks from restore_at
	# on are replayed in that one frame with the last one live (reconcile's shape), and the snapshot is taken on the frame's signal
	await wizard.get_tree().physics_frame
	Replay.restore(wizard, snaps[restore_at - 1])
	WizardStep.refresh_contact(wizard)
	for tick in range(restore_at, ticks):
		wizard.replaying = tick < ticks - 1
		wizard.replay_back = ticks - 1 - tick
		WizardStep.tick(wizard, InputRecord.new(), _delta)
	wizard.replaying = false
	wizard.replay_back = 0
	await wizard.get_tree().physics_frame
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


## The bar as sweep_check judges it, between two ticks of a run: the corrections in px (from `from` to `to`), the walk in px, the
## share of the server's words taken back in that time, and whether the state's bubble was drawn (only states in SweepCheck.SHOWS).
## One rule for every fed case, so a fed test and the old check cannot judge the same run differently.
static func judge(person: Dictionary, from: int, to: int, state: String) -> Dictionary:
	var snapped: Array = person["snapped"]
	var owns: Array = person["own"]
	var steady := float(snapped[to - 1]) - float(snapped[from - 1])
	var walked := 0.0
	for t in range(from, to):
		walked += (owns[t]["position"] as Vector2).distance_to(owns[t - 1]["position"] as Vector2)
	var taken := int(person["applied_at"][to - 1]) - int(person["applied_at"][from - 1])
	var words := taken + int(person["skipped_at"][to - 1]) - int(person["skipped_at"][from - 1])
	var shown := not SweepCheck.SHOWS.has(state)  # (a state with no bubble in the check has nothing to show)
	for names: Array in person["bubbles"]:
		if names.has(SweepCheck.SHOWS.get(state, "")):
			shown = true
			break
	return {"steady": steady, "walked": walked, "share": float(taken) / float(maxi(words, 1)), "shown": shown}
