extends GutTest

## The jungle has water again, clear of its giant trees, with a way out of every pool (#250).

const WIDTHS := [86, 56]


func test_every_jungle_has_pools_clear_of_its_trees() -> void:
	var problems: Array[String] = []
	var sizes := {}
	for width: int in WIDTHS:
		for seed_value in 300:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			_check(SurfaceGen.build(width, "jungle", rng), width, seed_value, sizes, problems)
		# not all alike
		assert_gt(sizes.size(), 3, "pools of one size or another at %d" % width)
	assert_eq(problems.size(), 0, "\n".join(problems.slice(0, 20)))


func _check(surface: Dictionary, width: int, seed_value: int, sizes: Dictionary,
	problems: Array[String]) -> void:
	var what := "width %d seed %d" % [width, seed_value]
	var floors: PackedInt32Array = surface["floor"]
	if surface["ponds"].is_empty():
		problems.append("%s: no pool" % what)
	for pond: Dictionary in surface["ponds"]:
		var a: int = pond["a"]
		var b: int = pond["b"]
		sizes[b - a + 1] = true
		for tree: Dictionary in surface["trees"]:
			if a <= tree["column"] + JungleTree.FOOTPRINT and b >= tree["column"] - JungleTree.FOOTPRINT:
				problems.append("%s: the pool %d-%d is under the tree at %d" % [what, a, b,
					tree["column"]])
		if floors[a - 1] != pond["surface"] or floors[b + 1] != pond["surface"]:
			problems.append("%s: the pool %d-%d has no level shore" % [what, a, b])
		var deepest := 0
		for c in range(a, b + 1):
			deepest = maxi(deepest, floors[c] - pond["surface"])
		# deep enough for its piranhas to live in
		if deepest * ArenaGen.TILE < Piranhas.DEEP_ENOUGH:
			problems.append("%s: the pool %d-%d is %d rows deep" % [what, a, b, deepest])
	# a row to a column at the most, so a wizard walks out of any of it
	for c in range(1, floors.size()):
		if absi(floors[c] - floors[c - 1]) > 1:
			problems.append("%s: a step of %d rows at %d" % [what, floors[c] - floors[c - 1], c])
