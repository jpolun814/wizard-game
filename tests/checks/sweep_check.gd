extends Node
## A person's machine against the dedicated server while the server does something to their wizard
## (WIZARD_SCENARIO, done by sweep_server.gd in the server): the person only walks right, and the
## server must not have to keep correcting the machine's prediction. A thing the server decides that
## the machine does not know shows as steady corrections while it lasts (the sweep in
## docs/handoff/29_authoritative_server.md). No lag, so the bar is match_check's. The moment the
## server does it is a correction nothing can avoid (the machine hears of it a moment later), so the
## bar is on the second half of the walk: what is still being corrected after the machine knows.

const WAIT_SECONDS := 60.0
const BAR_PX := 8.0
## With lag (WIZARD_LAG_MS) the bar is a round trip of walking, 150 ms there and back at 300 px/s
## being 90 px, and a margin for a second arrival: the server's word of a thing the machine could
## not know (a lost packet, a hit) reaches it that late.
const LAG_BAR_PX := 130.0
# 'only a large difference is corrected': of the server's words on this wizard, no more than this share is
# taken back and played again (the lockstep match check: 5 of 79; here, 3 to 7 per hundred; with the replay
# not asking the world's slows again: 64 per hundred)
const TAKEN_BACK_SHARE := 0.2
const LAG_TAKEN_BACK_SHARE := 0.4  # with lag and loss, a lost packet takes a run of them back
const PERIOD := 600  # ticks from one thing the server does to the next (sweep_server.gd has the same)
const FIRST := 30  # ticks after the walk begins that the first is done (the server does it 90 ticks after the person arrives)
const HEARD := 150  # ticks after it is done that the bar starts: the machine has heard of it, and its first correction is over
## Where the bar ends for one whose blast is a single arrival timed by the server, one tick either way.
const ENDS_BEFORE := {"supernova": 330}
## The status bubble a person's own wizard must show when the thing was done to it: the server's word
## of it reaches the machine in the snapshot (StatusBubbles), or the person never sees it.
const SHOWS := {"clap": "dazed", "flight": "fleeing", "bramble": "slowed", "mud": "mired",
	"blizzard": "slowed", "vacuum": "holding", "bleed": "bleeding",
	"featherfall": "featherlight", "adrenaline": "adrenaline"}
const END := 570  # and where it ends: before the next one is done
# These walk one way: a thing in the world with an edge (snow) is met by this machine a little before the
# server meets it, because this machine is ahead of the server, so each crossing of its edge is one
# small correction, as in every game that predicts. The walk crosses it once, at the start.
# These stand still this many ticks first, to be where the thing is when it takes hold (a flytrap grows,
# and catches only what stands on it)
## Where one is stood still first, for the walk not to hide a shove: a wizard standing that moves was moved.
const STANDS_FIRST := {"spore": 150, "spring": 150, "mob": 150, "flytrap": 120, "rocketjump": 150, "shadowstep": 150, "featherfall": 150, "wildshape": 150, "tidesurf": 150, "adrenaline": 150, "obsidian": 150, "sneak": 150, "stomp": 150, "push": 150, "waterjet": 150, "tide": 150, "tornado": 150, "scythe": 150, "oak": 150, "sphere": 150, "quake": 150, "icespear": 150, "prison": 150, "whip": 150, "oil": 150, "sinkhole": 150, "updraft": 150, "vacuum": 150, "stonefall": 150, "insects": 150}
const CLIMB_TICKS := 300  # how long the person holds up at a vine
const MOVED_PX := 150.0  # how far the person must have walked in that time, or the walk (into a wall, say) says nothing


func _ready() -> void:
	await get_tree().process_frame
	var host := get_tree().get_first_node_in_group(&"match_host") as MatchHost
	Net.roster_changed.connect(func() -> void:
		if Net.seat_of(multiplayer.get_unique_id()) >= 0 and not host.current is Lab:
			host.go("res://scenes/lab.tscn"))
	Net.join("127.0.0.1")
	var lab: Node = await _wait(func() -> Node: return host.current if host.current is Lab else null)
	if lab == null:
		_end("FAILED never reached the waiting room")
		return
	lab.call("_on_book_touched", lab.get("player"))
	var name_here := WizardNet.name_for(multiplayer.get_unique_id())
	var wizard: Node = await _wait(func() -> Node:
		return null if host.current == null or host.current is Lab else host.current.find_child(name_here, true, false))
	if wizard == null:
		_end("FAILED no match began")
		return
	await get_tree().create_timer(1.0).timeout
	var scenarios := OS.get_environment("WIZARD_SCENARIO").split(",")
	var seen: Array[bool] = []  # for each: whether it reached this machine's copy of the wizard
	seen.resize(scenarios.size())
	var began := Net.input_ticks
	var corrected := {}  # tick -> total corrections so far, at the ticks the bar starts and ends
	var taken := {}  # tick -> [words taken back so far, words in all], at the same ticks
	var shown: Array[bool] = []  # for each: whether its status bubble was drawn on this machine
	shown.resize(scenarios.size())
	var walked: Array[float] = []  # how far the wizard went in each bar's time
	walked.resize(scenarios.size())
	var last := [wizard.global_position]
	var sense := func() -> void:
		var tick := Net.input_ticks - began
		var which := (tick - FIRST) / PERIOD
		if tick >= FIRST and which < scenarios.size() and took_hold(scenarios[which], wizard, tick < FIRST + which * PERIOD + int(STANDS_FIRST.get(scenarios[which], 0)), get_tree()):
			seen[which] = true
		# (the bubble and the body's change are each seen at some time, not at the same tick: a smothered
		# wizard is not pulled in the moment it is told it is holding its breath)
		if which >= 0 and which < scenarios.size() and SHOWS.has(scenarios[which]) \
				and wizard.bubbles.names().has(SHOWS[scenarios[which]]):
			shown[which] = true
		for k in scenarios.size():
			for at: int in [FIRST + k * PERIOD + HEARD, FIRST + k * PERIOD + int(ENDS_BEFORE.get(scenarios[k], END))]:
				if tick == at and not corrected.has(at):
					corrected[at] = Net.snapped_px
					taken[at] = [Net.snaps_applied, Net.snaps_applied + Net.snaps_skipped]
		# (a second to the right and a second back, so that the walk stays on the ground it began on)
		var wanted := "move_right" if (tick / 60) % 2 == 0 else "move_left"
		var other := "move_left" if wanted == "move_right" else "move_right"
		# (what the person does in this scenario's time: the rule is tape_kind, which the fed tests read too)
		var kind := "walk"
		if which >= 0 and which < scenarios.size():
			kind = tape_kind(scenarios[which], tick - FIRST - which * PERIOD)
		if kind == "climb":
			# (this one is climbed: the person stands at the vine and holds up)
			Input.action_release("move_right")
			Input.action_release("move_left")
			Input.action_press("move_up")
		elif kind == "stand":
			Input.action_release("move_right")
			Input.action_release("move_left")
		elif tick >= FIRST and not Input.is_action_pressed(wanted):
			Input.action_release("move_up")
			Input.action_release(other)
			Input.action_press(wanted)
		if which >= 0 and which < scenarios.size() and tick >= FIRST + which * PERIOD + HEARD and tick < FIRST + which * PERIOD + END:
			walked[which] += wizard.global_position.distance_to(last[0])
		last[0] = wizard.global_position
	Net.snapped_px = 0.0
	get_tree().physics_frame.connect(sense)
	Input.action_press("move_right")
	var total := FIRST + scenarios.size() * PERIOD
	while Net.input_ticks - began < total:
		await get_tree().physics_frame
	Input.action_release("move_right")
	Input.action_release("move_left")
	Input.action_release("move_up")
	get_tree().physics_frame.disconnect(sense)
	var failures := 0
	for k in scenarios.size():
		var steady: float = corrected.get(FIRST + k * PERIOD + int(ENDS_BEFORE.get(scenarios[k], END)), -1.0) - corrected.get(FIRST + k * PERIOD + HEARD, 0.0)
		var moved := walked[k]
		print("sweep check: %s: %s, walked %.0f px in all, then %.2f px of corrections (allowed %.0f)" % [
			scenarios[k], "it reached this machine" if seen[k] else "IT NEVER REACHED this machine",
			moved, steady, _bar()])
		if SHOWS.has(scenarios[k]) and not shown[k]:
			print("sweep check: %s: the status bubble '%s' was NEVER DRAWN on this machine" % [
				scenarios[k], SHOWS[scenarios[k]]])
			failures += 1
		if not seen[k] or steady > _bar() or steady < 0.0 or moved < MOVED_PX:
			failures += 1
		# (and what share of the server's words in its time were taken back: a scenario that churns
		# for a few seconds is not lost in the share of a whole game)
		var from: Array = taken.get(FIRST + k * PERIOD + HEARD, [0, 0])
		var to: Array = taken.get(FIRST + k * PERIOD + int(ENDS_BEFORE.get(scenarios[k], END)), from)
		var window: int = int(to[1]) - int(from[1])
		if window > 0 and float(int(to[0]) - int(from[0])) / float(window) > _share():
			print("sweep check: %s: TOO MANY of the server's words were taken back in its time (%d of %d)" % [
				scenarios[k], int(to[0]) - int(from[0]), window])
			failures += 1
	print("sweep check: the server's word on this wizard: %d taken back and played again, %d left alone" % [Net.snaps_applied, Net.snaps_skipped])
	print("sweep check: %d ticks played again in all, %.1f for each correction" % [Net.ticks_replayed,
		float(Net.ticks_replayed) / maxf(float(Net.snaps_applied), 1.0)])
	var words := Net.snaps_applied + Net.snaps_skipped
	if words == 0 or float(Net.snaps_applied) / float(words) > _share():
		print("sweep check: TOO MANY of the server's words were taken back")
		failures += 1
	_end("PASSED" if failures == 0 else "FAILED (%d)" % failures)


## What the machine's own copy of the wizard shows when the thing was done to it (state the server sent).
## Whether the effect has taken hold on this wizard, as the check reads it. Static, so a fed test on a person's machine asks the same
## question (tests/scene/sweep_fed_test.gd and sweep_fed_push_test.gd); the tree is the one the wizard is in.
static func took_hold(scenario: String, w: Wizard, standing: bool, tree: SceneTree) -> bool:
	match scenario:
		"calm":
			# (in the open sky the server must have the person flying, as their machine does: both falling
			# together is no correction at all, so only this shows it)
			return OS.get_environment("WIZARD_BIOME") != "sky" or w.flying
		"alight":
			return w.burning_time > 0.0
		"bleed":
			return Hemorrhage.on(tree, w) != null
		"mud":
			return w.sink_time > 0.0
		"liana":
			return w.vine.hanging()
		"blizzard":
			return w.slow_time > 0.0
		"flytrap":
			return w.root_time > 0.0
		"gust", "blackhole", "supernova":
			return w.launched
		"spore":
			return w.slow_time > 0.0
		"frostbridge", "icemelt":
			return IceSheet.under(tree, w.global_position)
		"stair":
			return tree.get_nodes_in_group("world").any(func(world: Node) -> bool:
				return world.get_children().any(func(node: Node) -> bool:
					return node is SwingStair and node.ends.any(func(end: Vector2) -> bool:
						return end.distance_to(w.global_position) < 300.0)))
		"stonewall":
			return w.is_on_wall() or anything(w, standing)
		"stonefall":
			return tree.get_nodes_in_group("rocks").any(
				func(rock: Node2D) -> bool: return rock.global_position.distance_to(w.global_position) < 400.0)
		"rocketjump", "shadowstep", "featherfall", "wildshape", "tidesurf", "adrenaline", "obsidian", "sneak":
			return anything(w, standing) or w.haste_time > 0.0 or w.obsidian_time > 0.0 or w.feather_time > 0.0
		"mob":
			return anything(w, standing)
		"stomp":
			return w.stuck_time > 0.0 or w.root_time > 0.0
		"push", "waterjet", "tide", "tornado", "scythe", "oak", "sphere", "quake", "icespear", "prison", "whip", "oil", "sinkhole", "updraft", "vacuum", "insects":
			return anything(w, standing)
		"spring":
			return w.bubbles.names().has("wet") and w.stamina > 0.0
		"geyser":
			return w.launched or w.velocity.y < -100.0
		"headwind":
			return w.slow_time > 0.0
		"clap":
			return w.daze_time > 0.0
		"flight":
			return w.fear_time > 0.0
		"bramble":
			return w.slow_time > 0.0
	return false


## Whatever the world can do to a walk, as the machine's copy shows it.
## What the person does `since` ticks after the scenario's first hold (negative before it): "climb" a vine, "stand" still, or "walk".
## Static, so the check's key presses and a fed test's tape are the same rule.
static func tape_kind(scenario: String, since: int) -> String:
	if scenario == "liana" and since >= 0 and since < CLIMB_TICKS:
		return "climb"
	if since < int(STANDS_FIRST.get(scenario, 0)):
		return "stand"
	return "walk"


static func anything(w: Wizard, standing: bool) -> bool:
	return (w.launched or w.slow_time > 0.0 or w.root_time > 0.0 or w.stuck_time > 0.0
		or w.daze_time > 0.0 or w.sink_time > 0.0 or w.velocity.length() > 400.0
		or (standing and w.velocity.length() > 60.0))


func _end(verdict: String) -> void:
	print("sweep check: " + verdict)
	get_tree().quit(0 if verdict == "PASSED" else 1)


func _wait(look: Callable) -> Variant:
	var limit := get_tree().create_timer(WAIT_SECONDS)
	while limit.time_left > 0.0:
		var found: Variant = look.call()
		if found != null:
			return found
		await get_tree().process_frame
	return null


## The bar for this run: the no-lag one, or the lag one when the line is made to lag.
func _bar() -> float:
	return LAG_BAR_PX if OS.get_environment("WIZARD_LAG_MS") != "" else BAR_PX


func _share() -> float:
	return LAG_TAKEN_BACK_SHARE if OS.get_environment("WIZARD_LAG_MS") != "" else TAKEN_BACK_SHARE
