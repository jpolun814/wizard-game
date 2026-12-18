extends GdUnitTestSuite
## Layer: scene (a real world is run frame by frame, from the seed).
## Here: does an AI wizard come to know of a ring of silence it has never set eyes on? The brain's memory of a ring
## (BrainNotice.has) must be set only by looking at it. Building the AI's kit of spells (MoveQueries.can_go_by_spells)
## must not set it. A ring placed in sight is the control: it must be set, or the probe is blind and the first check
## proves nothing.
## Rules, not numbers: the ring is placed far outside the wizard's screen, and then in its sight.
## Stays on a real world: the brain's map of ways (wizard.nav, a WorldNav) is built only by the world (world.gd), and the stage has none,
## so MoveQueries.can_go_by_spells would answer 'no way' before it looked at any ring.
## One world serves the file, opened once in before() (docs/handoff/32_faster_tests.md, step 5). Two of its wizards keep
## their brains, one for each test, since this file tests the brain's memory; every other wizard's brain is turned off.
## Each test uses its own wizard, and removes its own ring when it ends.

const SETTLE_FRAMES := 30  # the wizards are dropped in and the brains have had a moment to look

var world: World = null
var first: Wizard = null   # the AI wizard the out-of-sight test is about
var second: Wizard = null  # the AI wizard the in-sight control is about


func before_test() -> void:
	Net.dedicated = true  # (set back in after_test: the autoload outlives the test)


func after_test() -> void:
	Net.dedicated = false


func before() -> void:
	var state := MatchState.new()
	state.first_biome = "jungle"
	state.next_seed = 1
	state.level = BrainLevel.LEVELS
	state.random_start = false
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	world = host.current as World
	var brained: Array[Wizard] = []
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard.brain != null and wizard.nav != null:
			brained.append(wizard)
	if brained.size() >= 2:
		first = brained[0]
		second = brained[1]
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard != first and wizard != second:
			wizard.brain = null  # (no brain thinks here but the two this file is about: the soak tests the AI as a whole)


func test_a_ring_out_of_sight_is_not_known_to_the_ai_after_its_kit_is_built() -> void:
	assert_object(first).override_failure_message("the world has no two AI wizards with a brain and a map of ways").is_not_null()
	if first == null or world == null:
		return
	var brain: WizardBrain = first.brain
	var ring := Silence.new()
	world.add_child(ring)
	ring.global_position = first.center() + Vector2(9000.0, 0.0)  # far past any screen
	await SuiteRoom.frames(self, 2)
	assert_bool(first.eyes.sees_point(ring.global_position)) \
		.override_failure_message("the ring far away is in sight: the test does not place it out of sight").is_false()
	var before := brain.notice.has(ring)
	var answer := MoveQueries.can_go_by_spells(brain)
	var after := brain.notice.has(ring)
	ring.queue_free()
	assert_bool(before or after) \
		.override_failure_message("the AI knows of a ring of silence it has never seen (known before building the kit: %s; after: %s; can_go_by_spells said %s)"
			% [before, after, answer]).is_false()


func test_a_ring_in_sight_is_known_to_the_ai_so_the_probe_can_see_marking() -> void:
	assert_object(second).override_failure_message("the world has no two AI wizards with a brain and a map of ways").is_not_null()
	if second == null or world == null:
		return
	var brain: WizardBrain = second.brain
	var seen_at := Vector2.ZERO
	var found := false
	for offset: Vector2 in [Vector2(40, 0), Vector2(-40, 0), Vector2(0, -40), Vector2(80, 0), Vector2(-80, 0)]:
		if second.eyes.sees_point(second.center() + offset):
			seen_at = second.center() + offset
			found = true
			break
	assert_bool(found).override_failure_message("no point near the AI wizard is in its sight, so the control cannot run").is_true()
	if not found:
		return
	var ring := Silence.new()
	world.add_child(ring)
	ring.global_position = seen_at
	await SuiteRoom.frames(self, 2)
	# (the brain looks at its rings when it plans, not every frame, so the same call as the first test is made here:
	# if building the kit marks a ring it sees, this must come out marked)
	MoveQueries.can_go_by_spells(brain)
	var known := brain.notice.has(ring)
	ring.queue_free()
	assert_bool(known) \
		.override_failure_message("a ring in plain sight of the AI is not known to it: the probe cannot tell marking from not marking").is_true()
