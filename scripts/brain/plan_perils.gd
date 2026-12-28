class_name PlanPerils
extends RefCounted

## What the planner knows of the things in the way: the flows, the pools and the states that a
## move leaves on a body. It is read at each tile with the body's own states (`buffs`) and says
## what a moment there costs. Reached as `peril` by MovePlan; the states are the plan's own list,
## shared by reference, and only the plan writes them.

# each thing in the way: its node, box, edge, and how it is undone
var items: Array[Dictionary] = []
var waters: Array[Dictionary] = []  # snapshotted water perils: {"box": Rect2, "level": float}
var body := ""     # the form of the body that goes (see FormBody)
var states: Array  # the states the moves of this plan leave on a body (see MovePlan._learn)
var _on_cache := {}  # tile -> what is on it, read once (see on)


func _init(shared_states: Array) -> void:
	states = shared_states


## What lies in the way, the nearest to the way there first. Snapshots all peril properties into
## plain Rect2 / Dictionary / float data on the main thread so search never touches live Nodes
## (safe for WorkerThreadPool and much faster during expansion).
func bear_in_mind(nodes: Array, from: Vector2i, goal: Vector2i) -> void:
	var a := MoveMap.feet(from)
	var b := MoveMap.feet(goal)
	var far := {}
	for node: Object in nodes:
		var box: Rect2 = node.peril_box()
		var middle := box.get_center()
		far[node] = middle.distance_to(Geometry2D.get_closest_point_to_segment(middle, a, b))
	var sorted := nodes.duplicate()
	sorted.sort_custom(func(one: Object, two: Object) -> bool: return far[one] < far[two])
	for node: Object in sorted:
		var whole: Rect2 = node.peril_box()
		# (one that a strike undoes only in part is so many parts, each with a strike of its own)
		var strike: float = node.undone_reach() if node.has_method("undone_reach") else INF
		var parts := 1
		if strike != INF:
			parts = clampi(ceili(whole.size.x / (strike * 2.0)), 1, MovePlan.PERILS_MOST)
		for k in parts:
			var box := Rect2(whole.position.x + whole.size.x * k / parts, whole.position.y,
				whole.size.x / parts, whole.size.y)
			var there := Perils.somewhere_in(node, box)
			var does: Dictionary = node.peril_at(there) if there != Vector2.INF else {}
			# a bear and a golem meet it from as much farther off as they reach past a wizard
			var form := "" if does.get("by_middle", false) else body
			var wide := FormBody.wider(form)
			var edge := box.grow_individual(20.0 + wide if k == 0 else 0.0, 20.0,
				20.0 + wide if k == parts - 1 else 0.0,
				20.0 + maxf(FormBody.height(form) - Wizard.BODY_HEIGHT, 0.0))
			var row: Array = []
			if not does.is_empty():
				row = [items.size(), float(does["harm"]), float(does["pace"]), does.get("jump", true),
					float(does.get("after", 0.0)), String(does.get("shared", "")),
					String(does.get("kind", ""))]
			items.append({"node": node, "box": box, "edge": edge, "undone": node.undone_by(),
				"middle": strike != INF, "does": row, "there": there})
			if node.has_method("is_water") and node.is_water():
				# (over the liquid itself: the middle of its box may be dry)
				var over := there if there != Vector2.INF else box.get_center()
				waters.append({"box": box, "level": node.surface_at(over.x)})

## What goes on at a tile: each thing in the way that is there (reads only snapshotted data).
func on(tile: Vector2i) -> Array:
	if not _on_cache.has(tile):
		var found := []
		var feet := MoveMap.feet(tile) + Vector2(0.0, -6.0)
		for k in items.size():
			var row: Array = items[k]["does"]
			if not row.is_empty() and (items[k]["edge"] as Rect2).has_point(feet):
				found.append(row)
		_on_cache[tile] = found
	return _on_cache[tile]

## Whether a thing in the way does nothing to it: it has been put an end to, or a state it has on
## keeps off that kind of harm.
func spared(one: Array, buffs: int) -> bool:
	if one[0] < MovePlan.PERILS_MOST and buffs & (1 << (MovePlan.STATE_BITS + int(one[0]))) != 0:
		return true
	if one[6] != "":
		for k in states.size():
			if buffs & (1 << k) != 0 and BodyStates.TABLE[states[k]["state"]].get("proof", "") == one[6]:
				return true
	return false

## What a moment on a tile costs: [the seconds it is longer by, the harm].
func toll(tile: Vector2i, seconds: float, buffs: int) -> Vector2:
	var slow := 1.0
	var harm := 0.0
	var as_one := {}  # what harms as one, however much of it lies there
	for one: Array in on(tile):
		if spared(one, buffs):
			continue
		slow = minf(slow, one[2])
		if one[5] == "":
			harm += one[1]
		else:
			as_one[one[5]] = maxf(as_one.get(one[5], 0.0), one[1])
	for shared: String in as_one:
		harm += as_one[shared]
	var long := seconds / slow
	return Vector2(long - seconds, harm * long)

## Whether it could jump from a tile, for what is there.
func jumps_from(tile: Vector2i, buffs: int) -> bool:
	for one: Array in on(tile):
		if not one[3] and not spared(one, buffs):
			return false
	return true

## The share of its pace a body has on a tile.
func pace_on(tile: Vector2i, buffs: int) -> float:
	var pace := 1.0
	for one: Array in on(tile):
		if not spared(one, buffs):
			pace = minf(pace, one[2])
	return pace

## What it goes on losing after it has got into what is on a tile (a flame that has caught), coming
## from one where that is not.
func after(from: Vector2i, tile: Vector2i, buffs: int) -> float:
	var harm := 0.0
	for one: Array in on(tile):
		if one[4] <= 0.0 or spared(one, buffs):
			continue
		if not on(from).any(func(was: Array) -> bool: return was[4] > 0.0):
			harm = maxf(harm, one[4])
	return harm

func near(tile: Vector2i, buffs: int) -> bool:
	var feet := MoveMap.feet(tile)
	for k in items.size():
		if k < MovePlan.PERILS_MOST and buffs & (1 << (MovePlan.STATE_BITS + k)) != 0:
			continue
		var box: Rect2 = items[k]["box"]
		if (absf(box.get_center().x - feet.x) < box.size.x * 0.5 + MovePlan.NEAR_PERIL * MoveMap.TILE
				and absf(box.get_center().y - feet.y) < box.size.y * 0.5 + 200.0):
			return true
	return false

## The place in a thing in the way that is nearest to where a body stands.
func near_edge(k: int, feet: Vector2) -> Vector2:
	var box: Rect2 = items[k]["box"]
	return Vector2(clampf(feet.x, box.position.x, box.end.x),
		clampf(feet.y - 10.0, box.position.y, box.end.y))

## Where to strike a thing in the way from there to put an end to it: a little way into it, or at
## its middle when the strike has to reach the whole of a part (or the place nearest that where it
## harms: the middle of a pool run into a pit is dry, and a strike there does nothing).
func strike_at(k: int, feet: Vector2) -> Vector2:
	var box: Rect2 = items[k]["box"]
	var near := near_edge(k, feet)
	if items[k]["middle"]:
		var there: Vector2 = items[k]["there"]
		var middle := box.get_center()
		return Vector2(middle.x, near.y) if there in [middle, Vector2.INF] else there
	return near + Vector2(signf(near.x - feet.x) * minf(box.size.x * 0.5, 40.0), 0.0)

## The harm of the worst thing in the way that it knows of: what it takes where chance may set it
## down in one.
func worst() -> float:
	var best := 0.0
	for one: Dictionary in items:
		var row: Array = one["does"]
		if not row.is_empty():
			best = maxf(best, float(row[1]))
	return best
