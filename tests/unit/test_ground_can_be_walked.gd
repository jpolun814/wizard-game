extends GutTest

## The ground of an open world never steps up more than it is meant to, at any width a match has:
## the level shelves the wizards start on lie close together in its last, narrow worlds, and a
## cliff between two of them parted the map (#421).

const WIDTHS := [900, 560, 340, 240]
const JUNGLE_WIDTHS := [86, MatchState.JUNGLE_LEAST]  # (a jungle is narrower: it is tall)
const BIOMES := ["graveyard", "mountains", "jungle", "ashlands", "portals"]
const SEEDS := 10


func test_no_shelf_ends_in_a_cliff() -> void:
	var cliffs: Array[String] = []
	for biome: String in BIOMES:
		for width: int in (JUNGLE_WIDTHS if biome == "jungle" else WIDTHS):
			for seed_value in SEEDS:
				var step := _worst_step(TestSurfaces.of(width, biome, seed_value), width)
				if step.y > 0:
					cliffs.append("%s %d seed %d: %d rows at %d" % [biome, width, seed_value, step.y, step.x])
	assert_eq(cliffs.size(), 0, "%d cliffs\n%s" % [cliffs.size(), "\n".join(cliffs.slice(0, 20))])


## Nor when the world is built and its middle made level: a jungle's pools lie right beside it.
func test_no_cliff_beside_a_jungle_pool() -> void:
	var cliffs: Array[String] = []
	for width: int in [MatchState.JUNGLE_LEAST, 126]:
		for seed_value in 20:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var graph := WorldGraph.build_open(rng, "jungle", Vector2i(width, WorldGraph.FULL.y))
			WorldBuilder.build(graph, rng)
			var step := _worst_step(graph.surface, width)
			if step.y > 0:
				cliffs.append("%d seed %d: %d rows at %d" % [width, seed_value, step.y, step.x])
	assert_eq(cliffs.size(), 0, "\n".join(cliffs))


## [column, rows] of the highest step over what the ground there may take, outside the pools (which
## have their own banks); no rows when there is none.
func _worst_step(surface: Dictionary, width: int) -> Vector2i:
	var floors: PackedInt32Array = surface["floor"]
	var limits: PackedByteArray = surface["limits"]
	var worst := Vector2i.ZERO
	for c in range(SurfaceGen.MARGIN + 1, width - SurfaceGen.MARGIN):
		var rows := absi(floors[c] - floors[c - 1])
		if rows > limits[c] and rows > worst.y and not surface["ponds"].any(
				func(pond: Dictionary) -> bool: return c >= pond["a"] and c <= pond["b"] + 1):
			worst = Vector2i(c, rows)
	return worst
