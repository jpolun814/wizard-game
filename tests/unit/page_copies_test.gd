extends GdUnitTestSuite
## Layer: unit. Copies of pages (docs/handoff/32b_levels_build.md step 6): what the allotment gives each world, checked
## for seeds 1, 2 and 3. Checks: the same seed gives the same lists; a world has as many copies as unique pages (the
## share is 1.0); the stacks follow the rule (one for every 10 pages, at least one, at most the copies in threes); no
## chant is copied; nothing a biome cannot use is copied; and the unique pages are exactly the ones an earlier build of
## the allotment gave (pinned below from a dump taken before copies existed). Where copies lie in the world is a placement
## rule, checked in the scene layer, not here.

## The unique pages of stage 1 for seed 1, from the dump taken before copies existed (tests/tools/page_dump.gd).
const PINNED_WORLD_ONE := {
	1: ["chant:double_jump", "Stalagmite", "Jolt", "Mirage", "chant:long_rest", "Spore Puff", "Black Hole", "Supernova", "Water Jet"],
}


func _allotment(seed_value: int) -> Dictionary:
	var state := MatchState.new()
	state.begin(seed_value)
	return state.page_allotment(World.WIZARDS)


func _split(entries: Array) -> Dictionary:
	var uniques: Array[String] = []
	var singles := 0
	var stacks := 0
	for entry: String in entries:
		if entry.begins_with("stack:"):
			stacks += 1
		elif entry.begins_with("copy:"):
			singles += 1
		else:
			uniques.append(entry)
	return {"uniques": uniques, "singles": singles, "stacks": stacks}


func test_the_same_seed_gives_the_same_lists() -> void:
	var first := _allotment(1)
	var again := _allotment(1)
	assert_array(first["spare"]).is_equal(again["spare"])
	assert_array(first["worlds"]).is_equal(again["worlds"])


func test_each_world_has_as_many_copies_as_unique_pages_and_the_stacks_follow_the_rule() -> void:
	for seed_value in [1, 2, 3]:
		var allot := _allotment(seed_value)
		for k in (allot["worlds"] as Array).size():
			var parts := _split(allot["worlds"][k])
			var unique: int = (parts["uniques"] as Array).size()
			var copies: int = int(parts["singles"]) + int(parts["stacks"]) * Pages.STACK_SIZE
			assert_int(copies).override_failure_message("seed %d world %d: %d copies for %d unique pages" % [seed_value, k, copies, unique]) \
				.is_equal(roundi(Pages.COPY_SHARE * unique))
			var stacks := mini(maxi(1, floori((unique + copies) / Pages.STACK_EVERY)), copies / Pages.STACK_SIZE)
			assert_int(int(parts["stacks"])).override_failure_message("seed %d world %d: %d stacks, the rule gives %d" % [seed_value, k, parts["stacks"], stacks]) \
				.is_equal(stacks)


func test_no_chant_is_copied_and_nothing_the_biome_cannot_use_is_copied() -> void:
	var problems := PackedStringArray()
	for seed_value in [1, 2, 3]:
		var state := MatchState.new()
		state.begin(seed_value)
		var allot: Dictionary = state.page_allotment(World.WIZARDS)
		for k in (allot["worlds"] as Array).size():
			var biome := state.biome_of(k)
			for entry: String in allot["worlds"][k]:
				if not Pages.is_copy(entry):
					continue
				var name := entry.get_slice(":", 1)
				if name.begins_with("chant:"):
					problems.append("seed %d world %d copies the chant %s" % [seed_value, k, name])
				if Pages.unusable_in(biome).has(name):
					problems.append("seed %d world %d (%s) copies %s, which it cannot use" % [seed_value, k, biome, name])
	assert_array(problems).override_failure_message("\n".join(problems)).is_empty()


func test_the_unique_pages_of_stage_one_are_the_ones_pinned_before_copies() -> void:
	var allot := _allotment(1)
	var parts := _split(allot["worlds"][0])
	assert_array(parts["uniques"]).is_equal(PINNED_WORLD_ONE[1])
