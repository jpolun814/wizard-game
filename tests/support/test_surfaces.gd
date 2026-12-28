class_name TestSurfaces
extends RefCounted

## The ground of a world by its width, biome and seed, made once for all the tests that look at it.
## A test only reads it.

static var _made := {}


static func of(width: int, biome: String, seed_value: int) -> Dictionary:
	var key := [width, biome, seed_value]
	if not _made.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		_made[key] = SurfaceGen.build(width, biome, rng)
	return _made[key]
