extends GdUnitTestSuite
## Layer: scene. What a sealed page draws in a real world (docs/handoff/33b_familiars_build.md step 2). The draw is keyed
## by the match, the stage and the pickup, so the same seed draws the same pages. Header limit: this proves the rules of
## the draw (no page twice, nothing the biome cannot use, the start pile's shape), not the odds over many runs.
## Stays on a real world: the draw is the world's own (WorldPages.draw) and reads the world's biome plan.


func test_the_same_seed_draws_the_same_pages() -> void:
	var first := await _draw_all_sealed_in_jungle()
	var second := await _draw_all_sealed_in_jungle()
	# (each run draws the pickups in one order, by name: the tree's order is not what the draw is keyed by)
	assert_int(first.size()).is_greater(0)
	var differ := ""
	for i in mini(first.size(), second.size()):
		if str(first[i]) != str(second[i]):
			differ = "first difference at pickup %s: run one drew %s, run two drew %s" % [first[i][0], str(first[i][1]), str(second[i][1])]
			break
	assert_str(differ) \
		.override_failure_message("the same seed drew different pages on two runs (%d and %d pickups; %s)" % [first.size(), second.size(), differ]) \
		.is_empty()


func test_no_open_or_locked_page_is_drawn_twice() -> void:
	var seen := {}
	var dupes := []
	var world := await _world("jungle")
	for pickup: PagePickup in _pages_of(world):
		if pickup.sealed != "open" and pickup.sealed != "locked":
			continue
		for page in world.pages.draw(pickup, Ledger.of([])):
			if seen.has(page):
				dupes.append(page)
			seen[page] = true
	assert_array(dupes).override_failure_message("these pages were drawn twice: %s" % str(dupes)).is_empty()


func test_nothing_drawn_is_unusable_in_its_biome() -> void:
	var world := await _world("jungle")
	var banned := Pages.unusable_in(world.state.plan()["biome"])
	var bad := []
	for pickup: PagePickup in _pages_of(world):
		if pickup.sealed == "":
			continue
		for page in world.pages.draw(pickup, Ledger.of([])):
			if banned.has(page):
				bad.append(page)
	assert_array(bad).override_failure_message("unusable here, yet drawn: %s" % str(bad)).is_empty()


func test_a_start_pile_has_one_starter_from_each_kind_and_the_chants() -> void:
	var world := await _world("jungle")
	var checked := 0
	for pickup: PagePickup in _pages_of(world):
		if pickup.sealed != "start":
			continue
		checked += 1
		var drawn := world.pages.draw(pickup, Ledger.of([]))
		for chant in Pages.CHANTS:
			assert_array(drawn).override_failure_message("a start pile lacks %s" % chant).contains([chant])
		var kinds := []
		for kind in [Pages.RANGED, Pages.MOVES, Pages.DEFENCES, Pages.HEALS]:
			var hits := 0
			for page in drawn:
				if kind.has(page):
					hits += 1
			kinds.append(hits)
		assert_array(kinds).override_failure_message("a start pile should hold one of each kind, not %s" % str(kinds)) \
			.is_equal([1, 1, 1, 1])
	assert_int(checked).override_failure_message("the jungle laid no start pile to check").is_greater(0)


func test_a_dark_first_world_has_a_light_in_its_start_pile() -> void:
	var world := await _world("underground")
	var checked := 0
	for pickup: PagePickup in _pages_of(world):
		if pickup.sealed != "start":
			continue
		checked += 1
		var drawn := world.pages.draw(pickup, Ledger.of([]))
		var lit := drawn.any(func(page: String) -> bool: return Pages.LIGHT_MAKERS.has(page))
		assert_bool(lit).override_failure_message("a dark start pile holds no light: %s" % str(drawn)).is_true()
	assert_int(checked).override_failure_message("the underground laid no start pile to check").is_greater(0)


func _draw_all_sealed_in_jungle() -> Array:
	var world := await _world("jungle")
	var sealed: Array = []
	for pickup: PagePickup in _pages_of(world):
		if pickup.sealed != "":
			sealed.append(pickup)
	sealed.sort_custom(func(a: PagePickup, b: PagePickup) -> bool: return String(a.name) < String(b.name))
	var out := []
	for pickup: PagePickup in sealed:
		out.append([String(pickup.name), world.pages.draw(pickup, Ledger.of([]))])
	return out


## The pages of this world only: a second world opened in the same test stays in the tree, and its
## pages are in the same group.
func _pages_of(world: World) -> Array:
	var out := []
	for pickup in get_tree().get_nodes_in_group("pages"):
		if pickup.get_parent() == world:
			out.append(pickup)
	return out


func _world(biome: String) -> World:
	var state := MatchState.new()
	state.first_biome = biome
	state.next_seed = 1  # the match's seed is set, as the soak sets it: an unset one is drawn at random
	# (the host's own world, not the first "world" in the tree: a second world opened in the same test
	# stays in the tree, with its bags already drawn from)
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 1)  # the pages are laid when the world is built: no time for anyone to read one
	var world := host.current as World
	assert_object(world).override_failure_message("no %s world is running" % biome).is_not_null()
	assert_str(world.state.plan()["biome"]).is_equal(biome)
	return world
