extends GdUnitTestSuite
## Layer: scene (the test stage, a wizard driven by a tape; the stage's slope is the game's own ground generator, SuiteStage.slope).
## Stage 3 probe (docs/handoff/29_authoritative_server.md, Stage 3 first slice; design note 29b section 4): can a wizard's body be advanced
## several ticks inside ONE physics frame and end in exactly the state it reaches when each tick gets its own frame? Prediction and
## replay of unacknowledged inputs need that. The bar is exact equality (the game is deterministic); no tolerance is used here.
##
## Four runs per scenario, each in its own world (two worlds in one physics space would touch each other):
##   mirror  one tick per physics frame, through WizardStep.tick (the movement steps, one game function)
##   real    one tick per physics frame, with the wizard's own _physics_process (the tape plays through it)
##   group2  the mirror, two ticks inside each physics frame
##   group4  the mirror, four ticks inside each physics frame
## `real` must equal `mirror` (the body's own tick and the shared function agree on these scenarios). `group2` and `group4` must equal `mirror` at every
## group's end.
##
## Covered: a walk on flat ground, a jump with its landing, a walk right into a pond (the wading is asked each tick in a replay, as
## WizardStep asks the touchers; issue #3), and a walk left over a slope (the test counts the ticks in the air, on a
## slope and against a wall, and fails if a scenario did not reach the thing it is for). A slow that ends inside a walk is the same in a
## replayed run as in a live one (a condition counted down twice in a replay ends early: issue #75).
## The slope case's grouped runs are compared inside the engine's slack, not exactly (issue #73; the owner's decision on 2026-12-16 was to
## settle it here). A grouped run on a slope leaves a position 1 to 3 float32 steps off the one-per-frame run, and a floor normal about
## 2e-4 off (measured 2026-12-16, seeds 1 and 2), from the same inputs; both are inside the body's own contact slack: position within CharacterBody2D.safe_margin (0.08 px,
## https://github.com/godotengine/godot/blob/4.7.2-stable/scene/2d/physics/character_body_2d.h#L115), normal within FLOOR_ANGLE_THRESHOLD
## (0.01 rad, https://github.com/godotengine/godot/blob/4.7.2-stable/scene/2d/physics/character_body_2d.cpp#L41; the turn is unsigned).
## The fields that differ are position, placed_at and was_last (the position kind) and floor_normal, in seeds 1 and 2. The real run and the copy
## stay exact, and so does every other case. The slope-gated mutant (a 0.25 px nudge on odd frames) is 0.25 px, so it is past the slack and red.
## NOT covered here: a walk into a wall (no scenario reached one), water (Pond, sink and swim), vines (climbing), wooden platforms
## (drop-through), moving ground, and the stamina spent by spells. Those are the next probes; see the report.
## The slope is the stage's (SuiteStage.slope: a hilltop the caster stands on, then a ramp down to the left that stops at the world's dip limit,
## built by the game's ArenaGen and terrain; issue #74 was a ramp that drew below the terrain). Its case is RED until the grouping gap on it is
## fixed (issue #73: two ticks per frame differ from one by 0.000122 px at tick 52 on the rebuilt room). ONLY the clock test
## (test_a_body_set_back_takes_the_servers_world_clock) stays on a real world: the world's clock is its subject, and the stage has no clock.

const SETTLE := 60            # frames the world runs before the tape starts, so the wizard stands on the ground
const WALK_RIGHT_TICKS := 40
const POND_WALK_TICKS := 60  # a walk right into the basin: it reaches the water about tick 38 (the walk runs about 5 px a tick) and stays in it
const JUMP_TICKS := 96      # long enough for the jump to come down and walk on (divisible by 2 and 4)
const WALK_LEFT_TICKS := 88   # divisible by 2 and 4, so both groupings end on a whole group
const SLOPE := 0.5  # rows the ground falls per tile for the walk left: a walk of 88 ticks goes well down it

var _delta := 1.0 / float(maxi(Engine.physics_ticks_per_second, 1))
var _slope := 0.0  # the stage's slope for the next run (0 is flat); a test sets it before it plays
## The engine's contact slack, read by the slope case only (see _outside_slack). The margin is the wizard's own safe margin, read at
## run time (CharacterBody2D default 0.08 px: https://github.com/godotengine/godot/blob/4.7.2-stable/scene/2d/physics/character_body_2d.h#L115).
## The floor angle is the engine's FLOOR_ANGLE_THRESHOLD, 0.01 rad, a C macro this test cannot read, so it is typed here with its source
## (https://github.com/godotengine/godot/blob/4.7.2-stable/scene/2d/physics/character_body_2d.cpp#L41).
const FLOOR_ANGLE := 0.01
var _margin := 0.0  # the wizard's safe margin, set when a stage opens
var _pools := false  # the stage's basins (a water pond and a lava pool) for the next run; a test sets it before it plays
var _slow_for := 0.0  # seconds of slow the body starts with, set once and never refreshed (0 is none); a test sets it before it plays


# -- the tapes ---------------------------------------------------------------

func _walk_right() -> Array[InputRecord]:
	return SuiteTape.walk(1.0, WALK_RIGHT_TICKS)


func _jump_then_walk() -> Array[InputRecord]:
	var tape := SuiteTape.jump(1)  # the jump key goes down on the first tick; the body stands
	tape.append_array(SuiteTape.walk(1.0, JUMP_TICKS - 1))
	return tape


func _walk_left() -> Array[InputRecord]:
	return SuiteTape.walk(-1.0, WALK_LEFT_TICKS)


# -- the copy of the movement steps -----------------------------------------

# -- what is compared --------------------------------------------------------

## The state a replay has to get right: where the body is and how it moves, what it touches, and the counters and timers the steps read
## and change. Every value is compared exactly.
static func snapshot(w: Wizard) -> Dictionary:
	return WizardState.kept(w)  # (the game's copy: see WizardState; the parts' timers are kept too)


## The fields of two snapshots that differ, with how far apart they are (a vector's length, a number's difference, 0 when a flag or
## the Dictionary differs in kind).
static func differences(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for key: String in a:
		if key == "world_ticks":
			continue  # (the world's own clock: a run that groups ticks into frames lets the world count frames)
		var x: Variant = a[key]
		var y: Variant = b[key]
		if x == y:
			continue
		if x is Vector2 and y is Vector2:
			out[key] = (x as Vector2).distance_to(y)
		elif (x is float or x is int) and (y is float or y is int):
			out[key] = absf(float(x) - float(y))
		else:
			out[key] = 0.0
	return out


# -- running a scenario in its own world ------------------------------------

## Opens the test stage (with the slope `_slope` sets), lets it settle, and leaves its caster as the only wizard that moves on its own tape.
## Returns [host, caster]. `own_process` keeps the caster's own _physics_process running (the real run); otherwise the test's loop drives it.
func _open_stage(own_process: bool) -> Array:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.slope = _slope
	stage.pools = _pools
	var host := await SuiteRoom.open_node(self, stage)
	await SuiteRoom.frames(self, SETTLE)
	var w: Wizard = stage.player
	_margin = w.get_safe_margin()
	w.infinite_time = 0.0
	if _slow_for > 0.0:
		w.status.start(&"slow", _slow_for)  # (set after the settle, the same way for every run)
	w.set_physics_process(own_process)
	return [host, w]


## For the clock test only: opens a real world, lets it settle, and leaves the person's wizard as the only one that moves on its own tape.
## Returns [host, person]. `own_process` keeps the wizard's own _physics_process running.
func _open_world(own_process: bool) -> Array:
	var state := MatchState.new()
	state.next_seed = OS.get_environment("WIZARD_SEED").to_int()
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, SETTLE)
	var person: Wizard = null
	for wizard: Wizard in SpellTargets.wizards(host.get_tree()):
		if WizardNet.is_person(wizard):
			person = wizard
	assert_object(person).override_failure_message("the world has no person's wizard to drive").is_not_null()
	for wizard: Wizard in SpellTargets.wizards(host.get_tree()):
		if wizard != person:
			wizard.brain = null  # (the others stand still: this probe is about one body)
	person.infinite_time = 0.0
	person.set_physics_process(own_process)
	return [host, person]


## Plays a tape one tick per physics frame with the copy (`group` 1), or `group` ticks inside each physics frame. Returns the snapshot
## after each tick (group 1) or after each group's last tick.
func _play(tape: Array[InputRecord], group: int) -> Array:
	var opened := await _open_stage(false)
	var host: MatchHost = opened[0]
	var w: Wizard = opened[1]
	var snaps: Array = []
	var index := 0
	while index < tape.size():
		for j in group:
			# (a copy: the step clears a record's edges as the body reads them, and the same tape is played again by the other runs)
			# a frame with a correction is its replayed ticks, then one live tick (WizardPredict.step: reconcile, then the tick): the
			# replayed ticks run with replaying on and the last does not, so the engine's countdown counts once, for the live tick
			w.replaying = j < group - 1
			w.replay_back = group - 1 - j
			WizardStep.tick(w, tape[index + j].duplicate(), _delta)
		w.replaying = false
		w.replay_back = 0
		index += group
		# (the snapshot is taken on the physics frame's signal, after this frame's other nodes: the same point the live run's is, so
		# a timer that counts in the frame is counted the same in both; a pond's wading that lands in the frame is in it)
		await w.get_tree().physics_frame
		snaps.append(snapshot(w))
	host.queue_free()
	await SuiteRoom.frames(self, 2)
	return snaps


## Plays a tape through the wizard's own _physics_process, one tick per physics frame. Returns the snapshot after each tick.
func _play_real(tape: Array[InputRecord]) -> Array:
	var opened := await _open_stage(true)
	var host: MatchHost = opened[0]
	var w: Wizard = opened[1]
	SuiteTape.give(w, tape)
	var snaps: Array = []
	# (the body has taken its tick before the test resumes, so the snapshot after each resume is the state after one more tick)
	for i in tape.size():
		await w.get_tree().physics_frame
		snaps.append(snapshot(w))
	host.queue_free()
	await SuiteRoom.frames(self, 2)
	return snaps


## How much of a run's time the body spent in the air, against a wall, and on ground that is not flat. Used to make sure a scenario
## reached what it is for.
static func coverage(snaps: Array) -> Dictionary:
	var air := 0
	var wall := 0
	var slope := 0
	var landed := 0
	var slowed := 0
	var was_air := false
	for snap: Dictionary in snaps:
		if float(snap["slow_time"]) > 0.0:
			slowed += 1
		if not snap["on_floor"]:
			air += 1
			was_air = true
		elif was_air:
			landed += 1
			was_air = false
		if snap["on_wall"]:
			wall += 1
		if snap["on_floor"] and (snap["floor_normal"] as Vector2).x != 0.0:
			slope += 1
	return {"air": air, "wall": wall, "slope": slope, "landed": landed, "slowed": slowed}


## The problems of a grouped run against the one-per-frame run, with the differences inside the engine's slack taken out (see _outside_slack).
func _compare_within_slack(label: String, expected: Array, actual: Array, every: int) -> PackedStringArray:
	var problems := PackedStringArray()
	for i in actual.size():
		var at := (i + 1) * every - 1
		var diff := _outside_slack(expected[at], actual[i], differences(expected[at], actual[i]))
		if not diff.is_empty():
			var names := ", ".join(diff.keys())
			var largest := 0.0
			for key: String in diff:
				largest = maxf(largest, float(diff[key]))
			problems.append("%s: tick %d differs in %s (largest gap %.6f)" % [label, at, names, largest])
	return problems


## What differs by more than the engine's slack. A position within the safe margin, and a floor normal within the floor angle, is the same
## contact to the engine: it is the place the body is held to, not a different one. Anything else differs as before.
func _outside_slack(a: Dictionary, b: Dictionary, diff: Dictionary) -> Dictionary:
	var out := {}
	for key: String in diff:
		var same := false
		if key in ["position", "placed_at", "was_last"]:
			same = (a[key] as Vector2).distance_to(b[key] as Vector2) <= _margin
		elif key == "floor_normal":
			same = absf((a[key] as Vector2).angle_to(b[key] as Vector2)) <= FLOOR_ANGLE  # (unsigned: a turn either way)
		if not same:
			out[key] = diff[key]
	return out


## Compares two runs tick by tick (or group by group) and returns the problems in plain words, one per tick that differs.
static func compare(label: String, expected: Array, actual: Array, every: int) -> PackedStringArray:
	var problems := PackedStringArray()
	for i in actual.size():
		var at := (i + 1) * every - 1
		var diff := differences(expected[at], actual[i])
		if not diff.is_empty():
			var names := ", ".join(diff.keys())
			var largest := 0.0
			for key: String in diff:
				largest = maxf(largest, float(diff[key]))
			problems.append("%s: tick %d differs in %s (largest gap %.6f)" % [label, at, names, largest])
	return problems


## Runs one scenario through all four runs and assert once, with every problem named.
func _check(tape: Array[InputRecord], what: String, slack := false) -> Dictionary:
	var mirror := await _play(tape, 1)
	var real := await _play_real(tape)
	var two := await _play(tape, 2)
	var four := await _play(tape, 4)
	var seen := coverage(mirror)
	print("PROGRESS %s: %d ticks, air %d, wall %d, slope %d, landed %d" % [what, mirror.size(),
		seen["air"], seen["wall"], seen["slope"], seen["landed"]])
	var problems := PackedStringArray()
	problems.append_array(compare("real _physics_process vs the copy", mirror, real, 1))
	if slack:
		problems.append_array(_compare_within_slack("two ticks per frame vs one", mirror, two, 2))
		problems.append_array(_compare_within_slack("four ticks per frame vs one", mirror, four, 4))
	else:
		problems.append_array(compare("two ticks per frame vs one", mirror, two, 2))
		problems.append_array(compare("four ticks per frame vs one", mirror, four, 4))
	assert_int(problems.size()).override_failure_message("%s: %d differences (first: %s). Coverage: %s" % [what, problems.size(),
		problems[0] if not problems.is_empty() else "", seen]).is_equal(0)
	return seen


func test_a_walk_on_flat_ground_is_the_same_in_one_frame_as_in_many() -> void:
	var seen := await _check(_walk_right(), "walk right")
	assert_int(seen["air"]).override_failure_message("the walk scenario left the ground, so it is not a flat walk").is_equal(0)


func test_a_jump_and_its_landing_is_the_same_in_one_frame_as_in_many() -> void:
	var seen := await _check(_jump_then_walk(), "jump then walk")
	# (the scenario must reach the air and come down: otherwise it proves nothing about jumping)
	assert_int(seen["air"]).override_failure_message("the jump scenario never left the ground").is_greater(0)
	assert_int(seen["landed"]).override_failure_message("the jump scenario never landed").is_greater(0)


## A walk right into a pond (the stage's basins: the water is on the right, the lava on the left). The pond soaks and slows a body
## from its own process, so the copy and the real run must see the wading on the same tick (issue #3).
func test_a_walk_into_a_pond_is_the_same_in_one_frame_as_in_many() -> void:
	_pools = true
	var seen := await _check(SuiteTape.walk(1.0, POND_WALK_TICKS), "walk into a pond")
	_pools = false
	assert_int(seen["slowed"]).override_failure_message("the walk never reached the water").is_greater(0)


## The slack is a size of angle, whichever way the normal is turned: a turn of 0.005 rad either way is the same floor, and 0.5 rad is not.
func test_the_floor_slack_is_the_same_turned_either_way() -> void:
	var up := Vector2(0.0, -1.0)
	for turn: float in [0.005, -0.005]:
		var out := _outside_slack({"floor_normal": up}, {"floor_normal": up.rotated(turn)}, {"floor_normal": up.distance_to(up.rotated(turn))})
		assert_bool(out.has("floor_normal")).override_failure_message("a normal turned %.3f rad is inside the floor angle" % turn).is_false()
	for turn: float in [0.5, -0.5]:
		var out := _outside_slack({"floor_normal": up}, {"floor_normal": up.rotated(turn)}, {"floor_normal": up.distance_to(up.rotated(turn))})
		assert_bool(out.has("floor_normal")).override_failure_message("a normal turned %.3f rad is outside the floor angle" % turn).is_true()


## A jump off the flat, landing on the slope and walking down it: the landing is the moment the grouped runs can differ by a
## float step (issue #4). The slack is on, as for the slope walk, and the case must reach the air, land, and stand on the slope.
func test_a_jump_landing_on_a_slope_is_the_same_in_one_frame_as_in_many() -> void:
	_slope = SLOPE
	var tape := SuiteTape.jump(1)  # the jump key goes down on the first tick, as the flat jump does
	tape.append_array(SuiteTape.walk(-1.0, JUMP_TICKS - 1))
	var seen := await _check(tape, "jump onto the slope", true)
	_slope = 0.0
	assert_int(seen["air"]).override_failure_message("the jump never left the ground").is_greater(0)
	assert_int(seen["landed"]).override_failure_message("the jump never landed").is_greater(0)
	assert_int(seen["slope"]).override_failure_message("the jump never landed on the slope").is_greater(0)


func test_a_walk_down_a_slope_is_the_same_in_one_frame_as_in_many() -> void:
	_slope = SLOPE
	# the grouped runs may differ inside the engine's slack (see FLOOR_ANGLE and _outside_slack); the real run and the copy do not
	var seen := await _check(_walk_left(), "walk left", true)
	_slope = 0.0
	assert_int(seen["slope"]).override_failure_message("the walk left never stood on a slope").is_greater(0)


## Sets the body back to a snapshot (the game's copy, WizardState.restore).
static func restore(w: Wizard, snap: Dictionary) -> void:
	WizardState.restore(w, snap)


## Diverges a body on one tape, sets it back to tick `start - 1` of the reference run, and replays ticks `start` .. `start + group - 1` of
## the scenario inside ONE physics frame. Returns the fields that differ from the reference after the replay, with the gaps.
func _restore_run(diverge: Array[InputRecord], scenario: Array[InputRecord], reference: Array, start: int, group: int) -> Dictionary:
	var opened := await _open_stage(false)
	var host: MatchHost = opened[0]
	var w: Wizard = opened[1]
	for rec: InputRecord in diverge:
		await w.get_tree().physics_frame
		WizardStep.tick(w, rec.duplicate(), _delta)
	# the correction comes at the start of a frame, as WizardPredict.step does it: the body is set back, then the ticks from the record
	# on are replayed in that one frame, the last one live (reconcile's shape), and the snapshot is taken on the frame's signal
	await w.get_tree().physics_frame
	restore(w, reference[start - 1])
	WizardStep.refresh_contact(w)  # (the contact the body is left with is refreshed before the replay reads it)
	for j in group:
		w.replaying = j < group - 1
		w.replay_back = group - 1 - j
		WizardStep.tick(w, scenario[start + j].duplicate(), _delta)
	w.replaying = false
	w.replay_back = 0
	await w.get_tree().physics_frame
	var after := snapshot(w)
	host.queue_free()
	await SuiteRoom.frames(self, 2)
	return differences(reference[start + group - 1], after)


func _restore_check(scenario: Array[InputRecord], start: int, group: int, what: String, diverge: Array[InputRecord]) -> void:
	var reference := await _play(scenario, 1)
	var gaps := await _restore_run(diverge, scenario, reference, start, group)
	var names := ", ".join(gaps.keys())
	print("PROGRESS restore %s at tick %d, %d ticks in one frame: %d fields differ (%s)" % [what, start, group, gaps.size(), names])
	for key: String in gaps:
		print("PROGRESS   %s gap %s" % [key, str(gaps[key])])
	assert_int(gaps.size()).override_failure_message("restore %s: %d fields differ after the replay: %s" % [what, gaps.size(), names]).is_equal(0)


func test_a_body_set_back_on_the_ground_replays_the_same_in_one_frame() -> void:
	await _restore_check(_walk_right(), 16, 4, "on the ground, walking", SuiteTape.walk(-1.0, 30))


## The snap a server gives: the client's body has landed while the server's is in the air, so the contact the body is left with is wrong.
func test_a_body_that_landed_set_back_in_the_air_replays_the_same_in_one_frame() -> void:
	await _restore_check(_jump_then_walk(), 20, 4, "in the air, from a landed body", SuiteTape.walk(-1.0, 30))


## Control for the case above: the diverged body is also in the air when it is set back, so the contact it is left with is right.
func test_a_body_in_the_air_set_back_in_the_air_replays_the_same_in_one_frame() -> void:
	var diverge := SuiteTape.jump(1)
	diverge.append_array(SuiteTape.walk(-1.0, 20))
	await _restore_check(_jump_then_walk(), 20, 4, "in the air, from an airborne body", diverge)


## A condition that is counted down only by the engine (and, in a replay, by the step) must end on the same tick in a replayed run as in a live
## one. Nothing here refreshes it (no pond), so a replay that counts it down twice ends it early and the runs part.
const SLOW_FOR := 0.5  # ends about tick 30 of the 40-tick walk: inside it


func test_a_condition_counted_down_in_a_replay_ends_when_it_does_live() -> void:
	_slow_for = SLOW_FOR
	var seen := await _check(_walk_right(), "a slowed walk")
	_slow_for = 0.0
	assert_int(seen["slowed"]).override_failure_message("the slow never ended inside the walk").is_between(1, WALK_RIGHT_TICKS - 1)


## The same for a set-back body that is slowed (issue #75: the countdown is restored, then counted once per replayed tick).
func test_a_slowed_body_set_back_replays_the_same_in_one_frame() -> void:
	_slow_for = SLOW_FOR
	await _restore_check(_walk_right(), 20, 4, "slowed, walking", SuiteTape.walk(-1.0, 30))
	_slow_for = 0.0


## What slows the walk is the server's to put on a person (a pond slows whoever wades in it), and the machine replays the body with what the server says:
## a body set back to a snapshot of a slowed one walks at the slowed pace, or it runs ahead of the server by a few pixels at every snapshot and is
## pulled back (the jitter the owner saw wading, 2026-12-11).
func test_a_body_set_back_to_a_slowed_snapshot_walks_the_slowed_pace() -> void:
	var opened := await _open_stage(false)
	var w: Wizard = opened[1]
	var free := WizardMotion.walking_speed(w)
	for field: String in ["slow_time", "haste_time", "obsidian_time", "daze_time", "stuck_time"]:
		w.set(field, 0.3)
		var held := snapshot(w)
		w.set(field, 0.0)
		assert_float(float(held.get(field, -1.0))).override_failure_message("%s is in the snapshot of a body" % field).is_equal(0.3)
		restore(w, held)
		assert_float(float(w.get(field))).override_failure_message("%s is set back with the body" % field).is_equal(0.3)
		w.set(field, 0.0)
	w.slow_time = 0.3
	assert_float(WizardMotion.walking_speed(w)).override_failure_message("a slowed body walks slower").is_less(free)
	(opened[0] as MatchHost).queue_free()
	await SuiteRoom.frames(self, 2)


## The shape a wizard has taken changes how it walks (a bear runs faster), and the person's own copy is not told of it by anything but the
## server's word of the body: set back to a snapshot of a bear, the body is a bear.
func test_a_body_set_back_to_a_bears_snapshot_is_a_bear() -> void:
	var opened := await _open_stage(false)
	var w: Wizard = opened[1]
	var held := snapshot(w)
	held["bear_on"] = true
	restore(w, held)
	assert_bool(w.bear.on).override_failure_message("the bear shape is set back with the body").is_true()
	held["bear_on"] = false
	restore(w, held)
	assert_bool(w.bear.on).is_false()
	(opened[0] as MatchHost).queue_free()
	await SuiteRoom.frames(self, 2)


## Time stuck in the ground is counted in the tick, as the rest, so that a machine that plays a tick twice counts it twice: not by the frame
## (it ran down by the frame's length, which is not a tick's).
func test_time_stuck_in_the_ground_is_counted_in_the_tick() -> void:
	var opened := await _open_stage(false)
	var w: Wizard = opened[1]
	w.stuck_time = 1.0
	WizardBody.tick_timers(w, 0.25)
	assert_float(w.stuck_time).override_failure_message("a tick takes its length off").is_equal(0.75)
	(opened[0] as MatchHost).queue_free()
	await SuiteRoom.frames(self, 2)


## What moves in the world (the wind, the swinging stairs, the snow) moves by the world's clock, which the server tells
## a person's machine in the word of their body: a body set back to a snapshot sets the clock too.
func test_a_body_set_back_takes_the_servers_world_clock() -> void:
	var opened := await _open_world(false)
	var w: Wizard = opened[1]
	var held := snapshot(w)
	var told := World.ticks_of(w.get_tree()) + 50
	held["world_ticks"] = told
	restore(w, held)
	assert_int(World.ticks_of(w.get_tree())).override_failure_message("the world's clock is set back with the body").is_equal(told)
	(opened[0] as MatchHost).queue_free()
	await SuiteRoom.frames(self, 2)
