extends GdUnitTestSuite
## Layer: scene (on the stage, not the waiting room: in the waiting room whoever falls is on their feet again at once, by design, scripts/arena/lab.gd).
## A wizard dies when its maximum stamina is gone (`Wizard._check_death`).
## Here: a wizard drained to no maximum stamina is dead, the `died` signal is sent once, and a dead wizard does not walk when it is handed a tape.
## Rules, not numbers: the test takes away the whole maximum, never a figure of the game's.
##
## One stage serves the file, opened once in before() with two AI rivals (SuiteStage.rivals). The two wizards the tests are about are the
## rivals, not the caster: the caster is the person, and nothing here kills the person. The rivals keep their brains: a dead one does not
## think, and a live one is only drained by the test. The stage holds no other wizard.

const SETTLE_FRAMES := 90
const STILL_STEP := 30   # frames in one window that is looked at for a dead body to be still
const STILL_CAP := 600   # frames a dead body is given to come to rest (10 seconds of game time): after that the test fails
const STILL_PX := 1.0    # a body is at rest when it moves no more than this in one window (the same tolerance as the walk bar below)

var subjects: Array = []  # the two rivals the tests are about, in the order the stage makes them


func before() -> void:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.rivals = 2
	var host := await SuiteRoom.open_node(self, stage)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena := host.current as Arena
	for wizard: Wizard in SpellTargets.wizards(arena.get_tree()):
		if wizard != arena.player:
			subjects.append(wizard)


func _subject(index: int) -> Wizard:
	if index < subjects.size() and is_instance_valid(subjects[index]):
		var wizard: Wizard = subjects[index]
		wizard.infinite_time = 0.0
		# A Second Chance page, armed, saves a wizard from the first drain (Mending.rescue). This test is about the drain, so it is disarmed here.
		wizard.ledger.armed = false
		return wizard
	return null


func test_a_wizard_with_no_maximum_stamina_left_is_dead_and_says_so_once() -> void:
	var wizard := _subject(0)
	assert_object(wizard).override_failure_message("the world has no rival wizard to drain").is_not_null()
	if wizard == null:
		return
	var deaths := [0]
	wizard.died.connect(func() -> void: deaths[0] += 1)
	WizardBody.lose_max(wizard, wizard.max_stamina + 10.0)
	await SuiteRoom.frames(self, 5)
	assert_bool(wizard.dead).override_failure_message("a wizard with no maximum stamina left is not dead").is_true()
	await SuiteRoom.frames(self, 30)
	assert_int(deaths[0]).override_failure_message("the died signal was sent %d times, not once" % deaths[0]).is_equal(1)


func test_a_dead_wizard_does_not_walk_when_handed_a_tape() -> void:
	var wizard := _subject(1)
	assert_object(wizard).override_failure_message("the world has no second rival wizard to drain").is_not_null()
	if wizard == null:
		return
	WizardBody.lose_max(wizard, wizard.max_stamina + 10.0)
	# The fall and the slide from the drain go on for a while on a slope: wait until the body has come to rest, with a cap that fails.
	var rested := false
	for step in range(STILL_CAP / STILL_STEP):
		var before_window := wizard.global_position.x
		await SuiteRoom.frames(self, STILL_STEP)
		if absf(wizard.global_position.x - before_window) <= STILL_PX:
			rested = true
			break
	assert_bool(rested).override_failure_message("the dead body never came to rest (in %d frames)" % STILL_CAP).is_true()
	if not rested:
		return
	# The control: 30 frames with no tape. A dead body still settles a few pixels on its own; that is not walking.
	var start := wizard.global_position.x
	await SuiteRoom.frames(self, 30)
	var settling := wizard.global_position.x - start
	# The same 30 frames, handed a walk to the right: it may settle, but the walk must add nothing.
	SuiteTape.give(wizard, SuiteTape.walk(1.0, 30))
	var asked := wizard.global_position.x
	await SuiteRoom.frames(self, 30)
	var walked := wizard.global_position.x - asked
	assert_float(absf(walked)) \
		.override_failure_message("a dead wizard asked to walk right moved %.1f px with the tape, against %.1f px settling with none" % [walked, settling]) \
		.is_less_equal(absf(settling) + 1.0)
