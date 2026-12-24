class_name PlanRide
extends RefCounted

## Where a ride along the ground would end, read off the map and the water on it. That is the same
## for whoever asks, so the map keeps each answer: a plan asks it of every place it looks out from,
## and reading the columns again each time was a third of the planner's time.

const MOST := 44   # columns of water it thinks of going over at once
const FROM := 3    # columns from the water's edge it sets out


## {} where the ride leads nowhere. Else "to" (the tile it ends on) and "k" (columns along); a ride
## over water has "wet_from", "wet_to" and "level" too.
static func of(map: MoveMap, waters: Array, waters_key: int, from: Vector2i, dir: int,
		ride: Dictionary) -> Dictionary:
	# everything of the ride that _read looks at
	var key := [from, dir, waters_key, ride["laid"], ride["floats"], ride["speed"], ride["lasts"],
		ride.get("reads", 0.0), ride.get("steep", INF),
		ride.get("gentle", INF), ride.get("drain", 0.0)]
	if not map.rides.has(key):
		map.rides[key] = _read(map, waters, from, dir, ride)
	return map.rides[key]


static func _read(map: MoveMap, waters: Array, from: Vector2i, dir: int,
		ride: Dictionary) -> Dictionary:
	var row := from.y
	# a ride over water keeps a margin of 0.8 of its reach; over dry ground the wave takes its whole
	# reach (it cannot be stopped early), and only a wall ends it early (see below)
	var margin := 0.8 if ride["laid"] else 1.0
	var most := int(float(ride["speed"]) * float(ride["lasts"]) * margin / MoveMap.TILE)
	var wet_from := INF
	var wet_to := INF
	var level := 0.0
	# the ground under each column walked so far: index k is column k (index 0 is where it starts)
	var tiles: Array[Vector2i] = [from]
	var ys: Array[float] = [MoveMap.feet(from).y]
	var reads := int(float(ride.get("reads", 0.0)) / MoveMap.TILE)  # columns the wave reads ahead
	var dry_k := 0  # the last column a ride over no water reaches
	for k in range(1, mini(most, MOST)):
		var x := from.x + dir * k
		var mid := (x + 0.5) * MoveMap.TILE
		var feet := MoveMap.feet(Vector2i(x, row)).y
		var top := INF
		for water: Dictionary in waters:
			var box: Rect2 = water["box"]
			if mid > box.position.x and mid < box.end.x:
				var at: float = water["level"]
				if at > feet - 10.0 and at < feet + 52.0:
					top = minf(top, at)
		var dry := WorldNav.NONE
		for dy in [0, -1, 1]:
			var tile := Vector2i(x, row + dy)
			if map.can_stand(tile) and MoveMap.feet(tile).y <= top + 6.0:
				dry = tile
				break
		if dry != WorldNav.NONE:
			if wet_from == INF and not ride["laid"]:
				# over dry ground the wave goes on until the slope it reads ahead would break it
				tiles.append(dry)
				ys.append(MoveMap.feet(dry).y)
				row = dry.y
				if reads > 0 and k >= reads:
					var rise := ys[k - reads] - ys[k]  # (y grows downward: a rise ahead is a drop here)
					if rise / (reads * MoveMap.TILE) >= float(ride["steep"]):
						dry_k = k - reads  # the wave breaks on the slope it reads: it stops where it sees it
						break
				dry_k = k
				continue
			row = dry.y
			if wet_from < INF:
				return {"to": dry, "k": k, "wet_from": wet_from, "wet_to": wet_to, "level": level}
		elif top < INF and not map.solid(Vector2i(x, row)) and bool(ride["floats"]):
			# (only a spell that floats can cross water)
			if wet_from == INF:
				if k > FROM:
					# (it walks up to the water first: a dry leg would end at its edge)
					dry_k = 0
					break
				wet_from = mid
				level = top
			wet_to = mid
		else:
			# a wall: the wave reads it `reads` columns ahead and breaks there; a pit ends the
			# ride where it is (conservative: the real wave may run out over a gap)
			if wet_from == INF and not ride["laid"] and reads > 0 and (map.solid(Vector2i(x, row))
					or map.solid(Vector2i(x, row - 1))):
				dry_k = maxi(0, mini(dry_k, k - reads))
			break
	if wet_from == INF and not ride["laid"]:
		dry_k = _spent_at(ys, dry_k, ride)
	if wet_from == INF and dry_k >= 1 and not ride["laid"]:
		return {"to": tiles[dry_k], "k": dry_k}
	return {}


## The column a wave gives out at, of those it would come over: a climb ahead of it takes more of
## its time, the steeper it is. `ys` is the height of the ground at each column.
static func _spent_at(ys: Array[float], last: int, ride: Dictionary) -> int:
	var reads := float(ride.get("reads", 0.0))
	if reads <= 0.0 or float(ride.get("drain", 0.0)) <= 0.0:
		return last
	var column := MoveMap.TILE / float(ride["speed"])  # the seconds one takes on the level
	var spent := 0.0
	for k in last:
		var at := minf(k + reads / MoveMap.TILE, ys.size() - 1.0)
		var next := mini(int(at) + 1, ys.size() - 1)
		var ahead := lerpf(ys[int(at)], ys[next], at - int(at))
		var climb := (ys[k] - ahead) / reads  # (y grows downward)
		if climb <= float(ride.get("gentle", INF)):
			climb = 0.0
		spent += column * (1.0 + climb * float(ride["drain"]))
		if spent > float(ride["lasts"]):
			return k
	return last
