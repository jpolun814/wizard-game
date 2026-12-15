class_name SuiteRoom
extends RefCounted
## Opens a scene the way the game does: under a `MatchHost`, which every scene of the real game has (`MatchHost.shown(tree)` is where world-wide things such as
## the smoke veil are put; with no host it is null and a script fails). Every scene test and soak test opens its scene through here, so that they all run in the
## world the game gives them and not in one the gdUnit4 scene runner makes.
##
## Both functions wait for frames, so call them with `await`:
##     var host := await SuiteRoom.open(self, "res://scenes/lab.tscn")
##     var arena: Arena = host.current
##     await SuiteRoom.frames(self, 60)
## When the test that opened it is over the host is freed (auto_free); call `host.queue_free()` to end a scene sooner.


## Makes a host as a child of `test` (a test file, a GdUnitTestSuite), has it show `scene_path`, and waits until the scene is up. `state` is the
## match it plays (leave empty for a fresh one; set `state.first_biome`, `level` and the like before calling).
##
## Every scene starts from the runner's seed, whatever ran before it in the same Godot process (the runner packs many test files into one
## process: docs/handoff/32_faster_tests.md): the dice of the whole process are reset to the seed (`Dice.reset`, which is there for tests), and a
## world whose seed was not set by the test is the seed's own world. The host is freed when the test that opened it ends (gdUnit4's
## `auto_free`); opened in `before()`, it is freed when the file ends.
static func open(test: Node, scene_path: String, state: MatchState = null) -> MatchHost:
	var host := _host_for(test, state)
	host.go(scene_path)
	await frames(test, 2)  # (the host shows the scene once the frame is over, and the scene readies itself in the next)
	return host


## Opens a scene the test has already made and set up (for a room it designs: see SuiteStage), the same way `open` opens one by path.
## Set the scene's fields before calling this; they are read when it readies.
static func open_node(test: Node, scene: Node, state: MatchState = null) -> MatchHost:
	var host := _host_for(test, state)
	host.show_node(scene)
	await frames(test, 2)
	return host


## Makes the host the scene is shown in, resets the dice to the runner's seed (a scene that pins its own dice does so when it enters the
## tree), and puts the host under the test.
static func _host_for(test: Node, state: MatchState) -> MatchHost:
	var seed_value := OS.get_environment("WIZARD_SEED").to_int()
	Dice.reset(seed_value)
	var host := MatchHost.new()
	if state != null:
		if state.next_seed < 0:
			state.next_seed = seed_value
		host.state = state
	test.add_child(host)
	if test.has_method("auto_free"):
		test.auto_free(host)
	return host


## Waits this many physics frames (the game's own tick: with --fixed-fps 60 each is the same length of game time on any machine).
static func frames(test: Node, count: int) -> void:
	for i in count:
		await test.get_tree().physics_frame
