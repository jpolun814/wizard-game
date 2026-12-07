extends GdUnitTestSuite
## Layer: scene (the match's own rules: its worlds shrink, a page on the floor is picked up, and the last wizard standing wins).
## Here: the four worlds of a match get narrower and the last one has no time limit (`MatchState.STAGES`); a page on the floor is taken by a
## wizard that reads it standing under it (`ledger.count()` rises); and in a real world, when every wizard but the person's is beaten, the
## match is won (`MatchEnd.won`). Rules, not numbers: the test reads the stages and checks they shrink, never a width of the game's.
## One world serves the file, opened once in before() (docs/handoff/32_faster_tests.md, step 5). Its wizards' brains are off: no brain thinks
## here (this file tests the match's rules, not the AI; the soak tests the AI). The page test runs before the win test, which is written last,
## since tests run in the order they are written and the win test beats every rival, the page test's included.

const SETTLE_FRAMES := 60
const WIN_FRAMES := 300

var world: World = null
var person: Wizard = null  # the person's own wizard, found before the brains are turned off (is_person() means no brain)


func before() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	world = host.current as World
	# is_person() is "no brain" (wizard.gd): the person is found first, and then every other wizard's brain is turned off.
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if WizardNet.is_person(wizard):
			person = wizard
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard != person:
			wizard.brain = null  # (no brain thinks: this file tests the match's rules, the soak tests the AI)


func test_the_match_worlds_shrink_and_the_last_has_no_time_limit() -> void:
	var problems := PackedStringArray()
	var stages := MatchState.STAGES
	for index in range(1, stages.size()):
		if stages[index]["width"] >= stages[index - 1]["width"]:
			problems.append("world %d is %s wide, not narrower than world %d (%s)" % [index + 1, stages[index]["width"], index, stages[index - 1]["width"]])
	var last: Dictionary = stages[stages.size() - 1]
	if last["seconds"] != 0.0:
		problems.append("the last world has a time limit of %s, not none (0.0)" % str(last["seconds"]))
	assert_array(problems).override_failure_message("the match's worlds are wrong:\n  %s" % "\n  ".join(problems)).is_empty()


func test_every_page_on_the_floor_is_picked_up_by_a_wizard_that_reads_it_standing_under_it() -> void:
	assert_object(person).override_failure_message("the world has no wizard of the person's").is_not_null()
	var pages := get_tree().get_nodes_in_group("pages")
	assert_int(pages.size()).override_failure_message("the world lays no page on the floor").is_greater(0)
	if person == null or pages.is_empty() or world == null:
		return
	var problems := PackedStringArray()
	for page in pages:
		# (untyped, and checked: a page is freed when it is taken, and a typed loop over a freed page stops the game)
		if not is_instance_valid(page):
			continue
		print("PROGRESS page at x=%.0f y=%.0f" % [page.global_position.x, page.global_position.y])
		# A page the book already holds is not taken (the game's law: PagePickup.take). The test reads only pages the book lacks.
		if not page.gives(person.ledger):
			continue
		var before := person.ledger.count()
		person.global_position = page.global_position + Vector2(0.0, -20.0)
		await SuiteRoom.frames(self, 30)  # (it falls onto the page)
		# A page is taken by reading it: Tab, while the wizard stands under it (PagePickup.take), not by standing still.
		var read := InputRecord.new()
		read.read = true
		SuiteTape.give(person, [read])
		await SuiteRoom.frames(self, 30)
		if person.ledger.count() <= before:
			problems.append("the page at (%.0f, %.0f) was not taken (the wizard holds %d before and %d after reading it)" % [page.global_position.x, page.global_position.y, before, person.ledger.count()])
	# The last page's name is still on the screen after its reading: the game's own timer for it (PageFlight) fires after this room is
	# freed, and it would fire into the next test of the process. So the room is kept until the timers have run out: the flights (one
	# after another, STAGGER apart), then NAME_LIFE on the screen. The game's own constants give the count.
	await SuiteRoom.frames(self, ceili((PageFlight.FLIGHT + PageFlight.NAME_LIFE + PageFlight.STAGGER * pages.size()) * 60.0))
	assert_array(problems) 		.override_failure_message("%d of %d pages could not be picked up:
  %s" % [problems.size(), pages.size(), "
  ".join(problems)]) 		.is_empty()
func test_when_every_other_wizard_is_beaten_the_match_is_won() -> void:
	assert_object(world).override_failure_message("the world did not open").is_not_null()
	if world == null:
		return
	var others := []
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard != person:  # (the person's own wizard is the one left standing)
			others.append(wizard)
	assert_int(others.size()).override_failure_message("the match has no rivals to beat (%d others)" % others.size()).is_greater(0)
	for rival: Wizard in others:
		# A rival that has already been freed (a beaten one fades out of the world) is skipped: a typed loop over it would stop the game.
		if is_instance_valid(rival):
			WizardBody.lose_max(rival, rival.max_stamina + 10.0)  # (the same as a rival who runs out of maximum stamina)
	var match_end: MatchEnd = world.match_end
	# Wait for the match to say it is won (at most WIN_FRAMES): the assertions below say whether it did.
	for frame in WIN_FRAMES:
		if match_end.won:
			break
		await SuiteRoom.frames(self, 1)
	var still_standing := 0
	for rival in others:
		if is_instance_valid(rival) and not rival.dead:
			still_standing += 1
	assert_int(still_standing).override_failure_message("%d rivals still stand after being beaten" % still_standing).is_equal(0)
	assert_bool(match_end.won) \
		.override_failure_message("every other wizard was beaten and the match is not won").is_true()
