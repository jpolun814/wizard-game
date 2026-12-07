extends GdUnitTestSuite
## Layer: soak (a real match begun in one biome and left to play itself: eight wizards, all driven by brains, at the hardest level).
## Fails on: a crash or script error (the runner reads the log for those), a wizard with no progress for 20 game seconds, a number that is not a number
## (position, stamina), a wizard far outside the world, nodes that keep piling up. Rules, not numbers: it judges nothing about how well they fight.
##
## How all eight seats become brains: `Net.dedicated` is the game's own switch for a host with nobody at it, whose first seat plays on its own like the others.
## The match is made as the game makes one (`MatchHost`, `MatchState.first_biome`, `next_seed`, `level`, the world scene), with the runner's seed.
##
## A wizard has made PROGRESS when it moved, cast, took a page, or its stamina changed since the last time it did (a wizard that rests to get its stamina
## back, or hides from a threat, is acting). One that did none of these for STUCK_FRAMES in a row is stuck. A dead or fainted wizard is not judged.
## The bar is 20 game seconds and stays 20 (the owner's decision); the match is long enough to find it.

## The biome this job plays: the runner starts one job for each of the nine (tools/test.py, SHARDS) and names it in SUITE_BIOMES. Run alone with no variable, it plays the jungle.
const FRAMES := 1800  # 30 game seconds at 60 frames a second
const STUCK_FRAMES := 1200  # 20 game seconds
const MOVED_ENOUGH := 12.0  # pixels: a wizard that has gone this far from where it last made progress has made some
const SAMPLE_EVERY := 30  # frames between looks at every wizard
const NODE_CEILING := 5000  # nodes in the whole tree; a match that passes this is leaking (measured 2026-12-06: about 1,800 in the jungle, steady from frame 0 to 1500)
const OUT_OF_WORLD_MARGIN := 2000.0  # pixels past the world's edge that a wizard may not be


func _biomes() -> Array[String]:
	var named := OS.get_environment("SUITE_BIOMES")
	var list: Array[String] = []
	for biome in (named if named != "" else "jungle").split(","):
		list.append(biome)
	return list


func _seed() -> int:
	var named := OS.get_environment("WIZARD_SEED")
	return named.to_int() if named != "" else 1


func before_test() -> void:
	Net.dedicated = true  # (set back in after_test: the autoload outlives the test)


func after_test() -> void:
	Net.dedicated = false


func test_a_match_plays_itself_without_trouble() -> void:
	for biome in _biomes():
		await _soak(biome)


func _soak(biome: String) -> void:
	var state := MatchState.new()
	state.first_biome = biome
	state.next_seed = _seed()
	state.level = BrainLevel.LEVELS
	state.random_start = false
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	var world := host.current as World
	assert_object(world).override_failure_message("%s: the world did not load" % biome).is_not_null()
	if world == null:
		return
	# The setup is what the test is worth: eight wizards, every one played by a brain (none by a person).
	await SuiteRoom.frames(self, 2)
	var wizards := get_tree().get_nodes_in_group("wizards")
	assert_int(wizards.size()).override_failure_message("%s: %d wizards in the world, not %d" % [biome, wizards.size(), WorldGraph.PLAYERS]).is_equal(WorldGraph.PLAYERS)
	for wizard: Wizard in wizards:
		assert_bool(wizard.brain != null and not wizard.human) \
			.override_failure_message("%s: %s is not played by a brain" % [biome, wizard.name]) \
			.is_true()
	var casts := {}  # wizard -> casts so far
	world.casting.cast_made.connect(func(_s: String, _o: Vector2, _a: float, caster: Wizard) -> void: casts[caster] = casts.get(caster, 0) + 1)
	var seen := {}  # wizard -> {"at": where it last made progress, "since": the frame, "stamina", "pages", "casts"}
	for frame in FRAMES:
		await get_tree().physics_frame
		if frame % 300 == 0:
			print("PROGRESS %s frame %d, %d nodes" % [biome, frame, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		if frame % SAMPLE_EVERY != 0:
			continue
		for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
			_look_at(biome, world, wizard, frame, seen, casts)
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	assert_int(nodes).override_failure_message("%s: %d nodes in the tree after %d frames, over %d: nodes pile up" % [biome, nodes, FRAMES, NODE_CEILING]).is_less(NODE_CEILING)
	host.queue_free()
	await get_tree().process_frame


func _look_at(biome: String, world: World, wizard: Wizard, frame: int, seen: Dictionary, casts: Dictionary) -> void:
	var who := "%s: %s" % [biome, wizard.name]
	var numbers := [wizard.global_position.x, wizard.global_position.y, wizard.stamina, wizard.max_stamina]
	for number: float in numbers:
		if is_nan(number) or is_inf(number):
			assert_bool(false).override_failure_message("%s: position, stamina or max stamina is %s at frame %d" % [who, number, frame]).is_true()
			return
	var size := world.gen.world_size
	var box := Rect2(Vector2.ZERO, Vector2(size) * float(ArenaGen.TILE)).grow(OUT_OF_WORLD_MARGIN)
	if size != Vector2i.ZERO and not box.has_point(wizard.global_position):
		assert_bool(false).override_failure_message("%s: at %s, far outside the world (%s) at frame %d" % [who, wizard.global_position, size, frame]).is_true()
		return
	if wizard.dead or wizard.fainted:
		seen.erase(wizard)
		return
	var now := {"at": wizard.global_position, "since": frame, "stamina": wizard.stamina, "pages": wizard.ledger.count(), "casts": casts.get(wizard, 0)}
	if not seen.has(wizard):
		seen[wizard] = now
		return
	var before: Dictionary = seen[wizard]
	var progressed: bool = (
		before["at"].distance_to(now["at"]) >= MOVED_ENOUGH
		or not is_equal_approx(before["stamina"], now["stamina"])
		or before["pages"] != now["pages"]
		or before["casts"] != now["casts"]
	)
	if progressed:
		seen[wizard] = now
	elif frame - before["since"] >= STUCK_FRAMES:
		assert_bool(false).override_failure_message("%s: no progress for %d frames (since frame %d), still at %s" % [who, frame - before["since"], before["since"], wizard.global_position]).is_true()
		seen[wizard] = now  # (said once, then judged afresh)
