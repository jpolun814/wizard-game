class_name RiftPlaces
extends RefCounted

## Where a Rift may set a wizard down in a world. Somewhere to stand, far enough off to be worth
## what it costs, and never in rock, in a liquid or past a closing wall. Under the ground it is one
## of the halls; where there are none, any place to stand. No one stands in the sky and the sea has
## no floor to speak of, so there it is one of the places the wizards may start.

const LEAST_FAR := 400.0  # nearer than this the wizard would barely have gone anywhere


## Every place a Rift from here may lead, in the same order on every machine (empty: nowhere).
static func from(world: World, start: Vector2) -> Array[Vector2]:
	var open_air := world.flies() or not world.scenery.sea_plan.is_empty()
	var tiles: Array[Vector2i] = []
	if open_air:
		tiles = world.spawn_tiles
	elif world.graph.rooms.size() > 1:
		for room in world.graph.rooms:
			tiles.append(world.markers[room["id"]])
	else:
		tiles = world.nav.standing_tiles()
	var walls: Array = world.get_tree().get_nodes_in_group("danger").filter(
		func(n: Node) -> bool: return n is ClosingWalls)
	var ponds := world.get_tree().get_nodes_in_group("ponds")
	var out: Array[Vector2] = []
	for tile in tiles:
		var spot := world.stand_at(tile)
		if (spot.distance_to(start) <= LEAST_FAR
				or walls.any(func(wall: ClosingWalls) -> bool: return _past(wall, spot))):
			continue
		# (a place a wizard starts at is over the water or in the air: nothing to look for there)
		if not open_air and (world.in_rock(spot + Vector2(0.0, -24.0))
				or ponds.any(func(pond: Pond) -> bool: return pond.wet_at(spot + Vector2(0.0, -4.0)))):
			continue
		out.append(spot)
	return out


## Past a wall, or so near one that it would soon be.
static func _past(wall: ClosingWalls, spot: Vector2) -> bool:
	return wall.danger_at(spot) or spot.x < wall.safe_left() or spot.x > wall.safe_right()
