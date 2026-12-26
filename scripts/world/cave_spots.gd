class_name CaveSpots
extends RefCounted

## Where things may lie down in the caves: any flat floor underground that a wizard can walk
## and jump to, not only the middles of the halls (there are too few of those for a world's
## pages). Made from the finished tiles and ways, so it is the same on every machine.

# how far under the surface a floor must be to count as a cave, in rows
const DEPTH := 6
# the closest two things may lie, in tiles
const GAP := 8.0
# and where there is not room enough for that, half as close and no closer
const GAP_LEAST := 4.0
# how many places are tried for each thing, the one farthest from the rest being kept:
# chance with no clumps, and no pattern
const TRIES := 12


## Every place to lie, as the open tile just over the floor. `built` is what WorldBuilder made.
static func find(built: Dictionary, nav: WorldNav) -> Array[Vector2i]:
	var surface: PackedInt32Array = built["graph"].surface["floor"]
	var out: Array[Vector2i] = []
	for tile in nav.standing_tiles():
		# level on both sides: nothing lies on a lip or a stair
		if (tile.y >= surface[tile.x] + DEPTH and nav.can_stand(tile + Vector2i.LEFT)
				and nav.can_stand(tile + Vector2i.RIGHT) and not _in_water(tile, built["ponds"])):
			out.append(tile)
	return out


## Picks `count` of `spots`, apart from each other and from what is `taken`: gives back fewer only
## when there is no room left even at GAP_LEAST.
static func scatter(spots: Array[Vector2i], count: int, rng: RandomNumberGenerator,
	taken: Array[Vector2i] = []) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var all := taken.duplicate()
	var apart := GAP
	while out.size() < count and apart >= GAP_LEAST:
		var free := spots.filter(func(spot: Vector2i) -> bool: return _gap(spot, all) >= apart)
		while out.size() < count and not free.is_empty():
			var best: Vector2i = free[rng.randi() % free.size()]
			for _try in TRIES - 1:
				var other: Vector2i = free[rng.randi() % free.size()]
				if _gap(other, all) > _gap(best, all):
					best = other
			out.append(best)
			all.append(best)
			free = free.filter(func(spot: Vector2i) -> bool: return Vector2(spot - best).length() >= apart)
		apart *= 0.5
	return out


static func _gap(spot: Vector2i, taken: Array[Vector2i]) -> float:
	var gap := 1.0e9
	for other in taken:
		gap = minf(gap, Vector2(spot - other).length())
	return gap


static func _in_water(tile: Vector2i, ponds: Array) -> bool:
	return ponds.any(func(pond: Dictionary) -> bool:
		return (tile.x >= pond["a"] and tile.x <= pond["b"] and tile.y >= pond["surface"] - 1
			and tile.y <= pond["surface"] + pond["depth"]))
