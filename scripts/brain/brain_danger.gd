class_name BrainDanger
extends RefCounted

## What can hurt an AI wizard where it stands or where it means to go: lava and the volcanoes that
## feed it, thorns it has no fire for, piranhas, and
## anything else that is in the "danger" group. A place on its screen is answered from what is
## there; any other from what it has seen (`BrainNotice`).

var brain: WizardBrain
var wizard: Wizard


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Where a volcano that is awake (or lava from one that is still running and cooling) lies within
## reach of a point, or Vector2.INF.
func volcano_near(point: Vector2, reach: float) -> Vector2:
	var best := Vector2.INF
	var best_gap := reach
	for node in brain.notice.bearing_on(&"danger", point):
		var source := node as Node2D
		if (source == null
				or not ((node is Eruption and node.is_awake())
				or (node is Pond and node.cools and node.molten()))):
			continue
		var gap := absf(source.global_position.x - point.x)
		if gap < best_gap:
			best = source.global_position
			best_gap = gap
	return best


## True while lava is burning it: that is never walked on through.
func scorched() -> bool:
	if wizard.lava_proof():
		return false
	for node in wizard.get_tree().get_nodes_in_group("danger"):
		if node is Pond and node.molten() and PondQueries.touches(node, Touching.of(wizard)):
			return true
	return false


## True over a volcano that is awake, or lava from one that still runs: it passes, and nothing walks
## on into it meanwhile.
func lethal_at(point: Vector2) -> bool:
	for node in brain.notice.bearing_on(&"danger", point):
		if (((node is Eruption and node.is_awake()) or (node is Pond and node.cools and node.molten()))
				and node.danger_at(point)):
			return true
	return _shoal_at(point)


## The points a second the game takes there from whoever stands, where a danger says so itself; 0
## with none that does.
func known_rate(point: Vector2) -> float:
	var most := 0.0
	for node in brain.notice.bearing_on(&"danger", point):
		if node.has_method("harm_a_second") and _takes_me(node, point):
			most = maxf(most, node.harm_a_second())
	return most


## True where standing would cost something: a spell or a hazard at work there, piranhas, or spikes
## and thorns that lie in wait.
func hurts_at(point: Vector2) -> bool:
	if in_danger(point) or in_shoal(point):
		return true
	return brain.notice.perils_on_me(point).any(func(does: Dictionary) -> bool:
		return float(does.get("harm", 0.0)) > 0.0)


## True in water with piranhas in it, where its own body would be: they bite whatever part of it is
## there.
func in_shoal(point: Vector2) -> bool:
	if _shoal_at(point):
		return true
	for off in FormBody.asked(FormBody.of(wizard)):
		if _shoal_at(point + off):
			return true
	return false


## Whether there are piranhas at a point.
func _shoal_at(point: Vector2) -> bool:
	# water with fish in it is not waded
	for shoal: Piranhas in brain.notice.bearing_on(&"shoals", point):
		if shoal.alive() and shoal.is_biting_at(point):
			return true
	return false


## Where in a box it knows of anything that kills (see `lethal_at`) or burns, as boxes: asked
## before the places of the box are asked one by one. An awake volcano may reach any of it.
func burning_in(box: Rect2) -> Array[Rect2]:
	for node in brain.notice.bearing_on(&"danger", box.get_center()):
		if node is Eruption and node.is_awake():
			return [box]
	return brain.notice.burns_in(box)


## True while it stands in water with piranhas in it: it gets out by the nearest bank, hopping the
## edge when it must.
func bitten() -> bool:
	return in_shoal(wizard.global_position + Vector2(0.0, -6.0)) or in_shoal(wizard.center())


func in_danger(point: Vector2) -> bool:
	for node in brain.notice.bearing_on(&"danger", point):
		if _takes_me(node, point) and not _harmless(node):
			return true
	return false


## Whether a thing that harms takes in the place its own body would be: a bear or a golem is asked
## of all of it, unless the thing takes a body by its middle alone (group "by_middle").
func _takes_me(node: Node, point: Vector2) -> bool:
	if node.danger_at(point):
		return true
	var form := FormBody.of(wizard)
	if form == "" or node.is_in_group(&"by_middle"):
		return false
	# (lava says yes of a step below too, for whoever would fall in: a wide body's sides may hang
	# over a pit and stay dry, so they are asked only where they would be in it)
	var pool := node as Pond
	for off in FormBody.asked(form):
		if (pool.molten() and PondQueries.would_touch(pool, point + off) if pool != null
				else node.danger_at(point + off)):
			return true
	return false


## True for a danger that says itself that it takes nothing from anyone, like mud: standing in it
## costs no strength.
func _harmless(node: Node) -> bool:
	return node.has_method("harm_a_second") and node.harm_a_second() <= 0.0


## Single-pass replacement for calling known_rate, lethal_at, and in_danger separately on a point:
## returns Vector3(known_rate, 1.0 if lethal else 0.0, 1.0 if in_danger else 0.0).
func danger_summary(point: Vector2) -> Vector3:
	var rate := 0.0
	var lethal := 0.0
	var any := 0.0
	# (a box is looked into as much farther off as its body reaches)
	var form := FormBody.of(wizard)
	var wide := FormBody.wider(form)
	var over := maxf(FormBody.height(form) - Wizard.BODY_HEIGHT, 0.0)
	for row: Array in _danger_rows():
		var node: Node = row[0]
		if (row[1] != null
				and not (row[1] as Rect2).grow_individual(wide, 0.0, wide, over).has_point(point)):
			continue
		if not _takes_me(node, point) or _harmless(node):
			continue
		any = 1.0
		if node.has_method("harm_a_second"):
			rate = maxf(rate, node.harm_a_second())
		if (node is Eruption and node.is_awake()) or (node is Pond and node.cools and node.molten()):
			lethal = 1.0
	if lethal == 0.0 and in_shoal(point):
		lethal = 1.0
	return Vector3(rate, lethal, any)


## The dangers it knows of, each with the box it takes in (null for one that says none): asked for
## once, and kept as long as the notice's other answers are, since places are asked about by the
## thousand.
func _danger_rows() -> Array:
	var worked: Dictionary = brain.notice.worked()
	if not worked.has("danger_rows"):
		var rows := []
		for node in brain.notice.bearing_on(&"danger", Vector2.ZERO):
			rows.append([node, node.peril_box() if node.has_method("peril_box") else null])
		worked["danger_rows"] = rows
	return worked["danger_rows"]


func clear_line(from: Vector2, to: Vector2) -> bool:
	var query := PhysicsRayQueryParameters2D.create(from, to)
	query.collision_mask = 1
	return wizard.get_world_2d().direct_space_state.intersect_ray(query).is_empty()
