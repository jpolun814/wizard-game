extends GutTest

## The ashlands have their lava lakes in every world of a match, not only in the first (#417).

# the widths of a match's four worlds, and the fewest lakes a world of each has
const FEWEST := {900: 2, 560: 2, 340: 2, 240: 1}
const SEEDS := 100


func test_every_ashlands_has_lakes_clear_of_its_starts() -> void:
	var problems: Array[String] = []
	for width: int in FEWEST:
		var sizes := {}
		var places := {}
		for seed_value in SEEDS:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			_check(SurfaceGen.build(width, "ashlands", rng), width, seed_value, sizes, places,
				problems)
		# neither all alike nor always in the same places
		assert_gt(sizes.size(), 1, "lakes of more than one width at %d" % width)
		assert_gt(places.size(), 10, "lakes in many places at %d" % width)
		gut.p("width %d: lakes of each width %s" % [width, sizes])
	assert_eq(problems.size(), 0, "%d faults\n%s" % [problems.size(),
		"\n".join(problems.slice(0, 20))])


func _check(surface: Dictionary, width: int, seed_value: int, sizes: Dictionary,
	places: Dictionary, problems: Array[String]) -> void:
	var what := "width %d seed %d" % [width, seed_value]
	var floors: PackedInt32Array = surface["floor"]
	var ponds: Array = surface["ponds"]
	if ponds.size() < FEWEST[width]:
		problems.append("%s: %d lakes" % [what, ponds.size()])
	for pond: Dictionary in ponds:
		var a: int = pond["a"]
		var b: int = pond["b"]
		sizes[b - a + 1] = sizes.get(b - a + 1, 0) + 1
		places[a] = true
		# an island at each end, lava two columns wide at most, and dry level shores
		for c in range(a, b + 1):
			var lava: bool = floors[c] > pond["surface"]
			if lava != ((c - a) % 5 >= 3):
				problems.append("%s: the lake %d-%d is not islands and lava in turn" % [what, a, b])
				break
		for c in range(1, SurfaceGen.POOL_PAD + 1):
			if floors[a - c] != pond["surface"] or floors[b + c] != pond["surface"]:
				problems.append("%s: the lake %d-%d has no level shore" % [what, a, b])
				break
		# and no cliff from the ground round them onto a shore
		for c: int in [a - SurfaceGen.POOL_PAD, b + SurfaceGen.POOL_PAD + 1]:
			if absi(floors[c] - floors[c - 1]) > 1:
				problems.append("%s: a step of %d rows at %d" % [what, floors[c] - floors[c - 1], c])
		# a second's run from every start, the middle among them, ends short of the lava
		var run := ceili(Wizard.SPEED / ArenaGen.TILE)
		for start: int in surface["starts"] + [surface["start"]]:
			for c in range(start - run + 1, start + run):
				if c >= a and c <= b and floors[c] > pond["surface"]:
					problems.append("%s: lava at %d, near the start at %d" % [what, c, start])
					break
