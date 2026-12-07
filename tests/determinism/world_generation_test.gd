extends GdUnitTestSuite
## Layer: determinism (the same seed must give the same result every time).
## Here: a world built twice from one seed is the same world, for every biome. Nothing in generation may depend on memory addresses, the clock, a global dice
## or the order of a Dictionary built differently; this fails by naming the biome and the part that differs.
## The seed is the runner's (`python tools/test.py --seed N`, WIZARD_SEED, 1 by default): a check must hold for any seed.

const WORLD_WIDTH := MatchState.MIN_TEST_WIDTH  # the narrowest world a test makes, so the whole sweep is quick


func _seed() -> int:
	var named := OS.get_environment("WIZARD_SEED")
	return named.to_int() if named != "" else 1


func _built(biome: String, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return WorldBuilder.make(rng, biome, SurfaceGen.has_halls(biome), Vector2i(WORLD_WIDTH, MatchState.HEIGHT))


## What of a built world can be compared. The ground is a `TileGrid` (an object: its tiles are in `data`, and an object's own hash is its address, which differs
## for every copy), so it is compared by its bytes and its size; everything else in the list is plain data.
func _digest(built: Dictionary, part: String) -> int:
	var value: Variant = built[part]
	if value is TileGrid:
		return hash([value.size, hash(value.data)])
	return hash(value)


func test_every_biome_builds_the_same_world_from_the_same_seed() -> void:
	for biome: String in SurfaceGen.BIOMES:
		var first := _built(biome, _seed())
		var second := _built(biome, _seed())
		for part: String in ["cells", "markers", "spawns", "start", "size", "ponds", "gates"]:
			assert_bool(first.has(part) and second.has(part)) \
				.override_failure_message("%s: the built world has no '%s' (the parts of a built world changed: update this list)" % [biome, part]) \
				.is_true()
			assert_int(_digest(first, part)) \
				.override_failure_message("%s: built twice from seed %d, its '%s' differs" % [biome, _seed(), part]) \
				.is_equal(_digest(second, part))


func test_a_different_seed_makes_a_different_world() -> void:
	# The control for the test above: if every seed gave one world, "the same" would prove nothing.
	var differing := 0
	for biome: String in SurfaceGen.BIOMES:
		if _digest(_built(biome, _seed()), "cells") != _digest(_built(biome, _seed() + 1), "cells"):
			differing += 1
	assert_int(differing) \
		.override_failure_message("seeds %d and %d built the same ground in every biome" % [_seed(), _seed() + 1]) \
		.is_greater(0)
