extends GdUnitTestSuite
## Layer: scene (every whole screen the game has, opened the way the game opens it, run 30 frames).
## Here: each opens with no script error and has a screen shown. The runner counts a script error as a failure by itself.
## Not yet covered here (said in the report): the screens that are not whole scenes (the spellbook, stats, wizard maker, pause, podium); they
## need the game to make them, and the chapter asks for that setup, so they are left for the owner to decide.

const SCREENS := ["menu", "lab", "intro", "loading", "tutorial", "sparring", "duel", "library", "epilogue"]
const FRAMES := 30

var world_host: MatchHost = null  # the one world of this file, opened once in before() (docs/handoff/32_faster_tests.md, step 5)


func before() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	world_host = await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, FRAMES)
	for wizard: Wizard in SpellTargets.wizards(world_host.get_tree()):
		wizard.brain = null  # (no brain thinks: this file tests that the screens open, the soak tests the AI)


func test_every_whole_screen_opens_and_shows_something() -> void:
	var problems := PackedStringArray()
	for screen in SCREENS:
		print("PROGRESS screen %s" % screen)  # (the runner kills a job whose log is silent for five minutes)
		var host := await SuiteRoom.open(self, "res://scenes/%s.tscn" % screen)
		await SuiteRoom.frames(self, FRAMES)
		if host.current == null:
			problems.append("%s: nothing is shown after %d frames" % [screen, FRAMES])
		host.queue_free()
		await SuiteRoom.frames(self, 2)
	print("PROGRESS world")
	if world_host.current == null:
		problems.append("world: nothing is shown after %d frames" % FRAMES)
	assert_array(problems) \
		.override_failure_message("%d screens did not open:\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()


## The screens that are not whole scenes, made the way the game makes them: the spellbook is made by the arena (scripts/arena/arena.gd), the
## stats screen by the match's end (scripts/arena/match_end.gd). Each is shown, run for 30 frames, and must give no error.
func test_the_spellbook_and_the_stats_screen_open_and_run() -> void:
	var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
	await SuiteRoom.frames(self, 30)
	var arena := host.current as Arena
	assert_object(arena.spellbook).override_failure_message("the arena made no spellbook").is_not_null()
	# The stats screen is made after a match with that match's stats in it (MatchEnd._show_stats sets `data`): a world gives one.
	var world := world_host.current as World
	var stats := StatsScreen.new()
	stats.data = world.state.stats
	world.hud.add_child(stats)
	await SuiteRoom.frames(self, 30)
	assert_bool(is_instance_valid(stats)).override_failure_message("the stats screen was not kept alive for 30 frames").is_true()
