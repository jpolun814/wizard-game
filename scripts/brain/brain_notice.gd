class_name BrainNotice
extends RefCounted

## What stands about an AI wizard that it has set eyes on: obstacles, crossings, statues, portals,
## pockets of air, and what harms. A world and a room hand over the same two
## lists (`closed_gates`, `crossings`); the brain reads them only through here, and knows of nothing
## in them until it has been on its screen in plain sight, as a
## person would (`Eyes.sees_point`: nothing off the screen, behind smoke or unlit in the dark).
## A read that goes round this is a bug; no test checks that now.

const THINGS: Array[StringName] = [&"sentinels", &"field_portals", &"air_pockets"]
const AGAIN := 20  # physics frames between gatherings of what harms (a computing budget)
# the groups it keeps a record of for as long as it believes in a thing (see `known`)
const KEPT: Array[StringName] = [&"pages", &"bottles", &"snails", &"wrecks", &"exit_points",
	&"air_pockets",
	&"thunderclouds", &"field_portals", &"silences", &"food"]

# where things that harm have been seen for the first time since this was last looked at
var news: Array[Rect2] = []
var brain: WizardBrain
var wizard: Wizard


# "gate …" and "cross …" names -> true, and instance ids -> when it first noticed the thing (its
# clock)
var _seen := {}
var _open := {}  # gate name -> whether it was open when last looked at
var _pieces := {}  # a gate's place -> how many of its pieces had gone when last looked at
var _perils := {}  # instance id -> Remembered: what harms or hinders over an area (Perils)
var _portals := {} # instance id -> {"id", "at", "lift"}: each portal it believes still open
var _gates := {}   # gate name -> the gate, as it was handed over when last known to stand
var _live: Array[Node] = []
var _live_at := -1000
# What has been asked about places in this frame, since it last moved: the world does not change
# between one question and the next of one wizard's thinking.
var _frame := -1
var _from := Vector2.INF
var _sees := {}                 # point -> whether it can see it
var _at := {}                   # point -> `perils_at`'s answer
var _boxes: Array[Rect2] = []   # every place anything that harms could be answered of
var _live_nodes: Array[Node] = []
var _live_boxes: Array[Rect2] = []
var _boxed := false
var _groups := {}               # group -> the things of it that bear on places (see `bearing_on`)
var _worked := {}               # what others have worked out from these (see `worked`)
var _kept := {}                 # group -> {instance id -> Sighting}: what it last saw of each thing
var _known := {}                # group -> `known`'s answer for this frame

## A thing that harms over an area, as it was when last before its eyes: where its screen shows a
## place it answers from what is there, and elsewhere from this.
## It answers everything a thing in `Perils` is asked, so a way is planned with it as with the
## thing.
class Remembered extends RefCounted:
	var node: Node
	var eyes: Eyes
	var box := Rect2()
	var does := {}
	var kind := ""
	var undone: Array = []
	var goes := 0.0
	var reach := INF
	var water := false
	var level := 0.0  # where the water's surface was when last seen
	var gone := false  # it has seen the place without it

	func look(at: Vector2) -> void:
		box = node.peril_box()
		does = node.peril_at(at.clamp(box.position, box.end))
		if does.is_empty():
			does = node.peril_at(box.get_center())
		kind = node.peril_kind() if node.has_method("peril_kind") else ""
		undone = node.undone_by()
		goes = float(node.goes_in()) if node.has_method("goes_in") else 0.0
		reach = float(node.undone_reach()) if node.has_method("undone_reach") else INF
		water = node.has_method("is_water") and node.is_water()
		level = node.surface_at(clampf(at.x, box.position.x, box.end.x)) if water else box.position.y

	func _shown(point: Vector2) -> bool:
		return is_instance_valid(node) and eyes.sees_point(point)

	func peril_at(point: Vector2) -> Dictionary:
		if gone:
			return {}
		if _shown(point):
			return node.peril_at(point)
		if water and point.y < level:
			return {}  # (above the water it saw, there is none)
		return does if box.has_point(point) else {}

	func surface_at(x: float) -> float:
		return node.surface_at(x) if _shown(Vector2(x, level)) else level

	func peril_box() -> Rect2:
		return box

	func peril_kind() -> String:
		return kind

	func undone_by() -> Array:
		return undone

	func goes_in() -> float:
		return goes

	func undone_reach() -> float:
		return reach

	func is_water() -> bool:
		return water


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Takes in what is in view now (see BrainExplore.note_sights, which does the same for pages and
## ground).
func look() -> void:
	var world := brain.the_world()
	if world != null:
		for gate: Dictionary in world.closed_gates():
			if wizard.eyes.sees_point(gate["target"]):
				_seen[_gate_mark(gate)] = true
		for crossing: Dictionary in world.crossings():
			if _in_view(crossing):
				_seen["cross " + String(crossing["key"])] = true
	for group in THINGS:
		for node: Node2D in wizard.get_tree().get_nodes_in_group(group):
			if wizard.eyes.sees_node(node):
				mark(node)


	_look_for_harm()


## What harms is remembered as it was when last seen: one that has come since is not known until
## seen, and one that has gone is believed in until the place is seen without it.
func _look_for_harm() -> void:
	var tree := wizard.get_tree()
	for group: StringName in [&"danger", &"shoals"]:
		for node in tree.get_nodes_in_group(group):
			if node is Node2D and not node.has_method("peril_box") and wizard.eyes.sees_node(node):
				mark(node)
	for node in _gathered():
		if is_instance_valid(node) and _before_eyes(node.peril_box()):
			mark(node)
			var id := node.get_instance_id()
			if not _perils.has(id):
				var fresh := Remembered.new()
				fresh.node = node
				fresh.eyes = wizard.eyes
				_perils[id] = fresh
				news.append((node.peril_box() as Rect2))
			_perils[id].look(wizard.center())
	for id: int in _perils.keys():
		if not is_instance_id_valid(id) and _before_eyes(_perils[id].box):
			_perils[id].gone = true
			_perils.erase(id)
	_forget()


func _forget() -> void:
	_sees.clear()
	_at.clear()
	_boxes.clear()
	_live_nodes.clear()
	_live_boxes.clear()
	_boxed = false
	_groups.clear()
	_worked.clear()
	_known.clear()


func _fresh() -> void:
	var now := Engine.get_physics_frames()
	if now != _frame:
		_frame = now
		_from = wizard.global_position
		_forget()
	elif wizard.global_position != _from:
		_from = wizard.global_position
		_sees.clear()
		_at.clear()
		_worked.clear()


## Somewhere to keep what is worked out about places from what is asked here, for as long as these
## answers stand.
func worked() -> Dictionary:
	_fresh()
	return _worked


func _sees_at(point: Vector2) -> bool:
	var key := Vector2i(floori(point.x / 24.0), floori(point.y / 24.0))
	if not _sees.has(key):
		_sees[key] = wizard.eyes.sees_point(point)
	return _sees[key]


## Whether anything that harms, seen or remembered, takes in a place at all: asked first, as most
## places have nothing near them.
func _near_any(point: Vector2) -> bool:
	if not _boxed:
		_boxed = true
		_boxes.clear()
		_live_nodes.clear()
		_live_boxes.clear()
		for node in _gathered():
			if is_instance_valid(node) and not node.is_queued_for_deletion():
				var box: Rect2 = (node.peril_box() as Rect2).grow(8.0)
				_live_nodes.append(node)
				_live_boxes.append(box)
				_boxes.append(box)
		for row: Remembered in _perils.values():
			_boxes.append(row.box)
	for box in _boxes:
		if box.has_point(point):
			return true
	return false


## Whether any of a thing is in plain sight: asked of several points of what of it lies on the
## screen (as sight tests in engines sample a target), since the point
## nearest may be behind a pit's lip while the rest of it is plain to see.
func _before_eyes(box: Rect2) -> bool:
	var shown := box.intersection(wizard.eyes.rect())
	if not shown.has_area():
		return wizard.eyes.sees_point(wizard.center().clamp(box.position, box.end))
	var points: Array[Vector2] = [wizard.center().clamp(shown.position, shown.end)]
	for across: float in [0.1, 0.5, 0.9]:
		for down: float in [0.1, 0.5]:
			points.append(shown.position + shown.size * Vector2(across, down))
	return points.any(func(point: Vector2) -> bool: return wizard.eyes.sees_point(point))


func _gathered() -> Array[Node]:
	var now := Engine.get_physics_frames()
	if now - _live_at > AGAIN or now < _live_at:
		_live_at = now
		_live = Perils.all(wizard.get_tree())
	return _live


## The things that harm over an area that it has set eyes on.
func perils_known() -> Array:
	return _perils.values()


## What it takes a place to do to whoever is there (`peril_at`'s answers): from what is there when
## it can see the place, and from memory when not.
func perils_at(point: Vector2) -> Array[Dictionary]:
	_fresh()
	var key := Vector2i(floori(point.x / 24.0), floori(point.y / 24.0))
	if _at.has(key):
		return _at[key]
	var out: Array[Dictionary] = []
	_at[key] = out
	if not _near_any(point):
		return out
	if _sees_at(point):
		for i in _live_nodes.size():
			var node := _live_nodes[i]
			if (_live_boxes[i].has_point(point) and is_instance_valid(node)
					and not node.is_queued_for_deletion()):
				var does: Dictionary = node.peril_at(point)
				if not does.is_empty():
					out.append(does)
		return out
	for row: Remembered in _perils.values():
		if (row.box.has_point(point) and not row.does.is_empty()
				and not (row.water and point.y < row.level)):
			out.append(row.does)
	return out


## The things of a group that bear on a place: those it has set eyes on, and those on its screen
## now (a thing off its screen that it has never seen does not bear on a place for it, even one it
## can see).
func bearing_on(group: StringName, _point: Vector2) -> Array:
	_fresh()
	if not _groups.has(group):
		_groups[group] = wizard.get_tree().get_nodes_in_group(group).filter(
			func(node: Node) -> bool:
				return (_seen.has(node.get_instance_id())
					or (node is Node2D and wizard.eyes.sees_node(node as Node2D))))
	return _groups[group]


## The obstacles still standing that it knows of.
func gates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var world := brain.the_world()
	if world != null:
		var closed: Array = world.closed_gates()
		var standing := {}
		for gate: Dictionary in closed:
			var mark: Variant = _gate_mark(gate)
			standing[mark] = true
			if _seen.has(mark):
				_gates[mark] = gate
		for mark_of: Variant in _gates.keys():
			if not standing.has(mark_of) and wizard.eyes.sees_point(_gates[mark_of]["target"]):
				_gates.erase(mark_of)
		out.assign(_gates.values())
	return out


## The crossings it knows of.
func crossings() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var world := brain.the_world()
	if world != null:
		for crossing: Dictionary in world.crossings():
			if _seen.has("cross " + String(crossing["key"])):
				out.append(crossing)
	return out


## The maximum stamina the food it knows of would give it, if it ate it all.
func food_held() -> float:
	var total := 0.0
	for food: SeenPage in known(&"food"):
		total += food.feeds()
	return total


## The things of a group that it knows of, as it last saw each: a `Sighting` of a thing on its
## screen now is what the thing is now, and of one it has looked away from is what it was when it
## looked. A thing that has been taken, has faded or has moved out of sight is believed to be there
## still until it sees the place without it (a person looking away does not see a page read). Every
## part that decides asks here, never the world itself.
func known(group: StringName) -> Array:
	_fresh()
	if _known.has(group):
		return _known[group]
	var held: Dictionary = _kept.get_or_add(group, {})
	var shown := {}
	for node: Node in wizard.get_tree().get_nodes_in_group(group):
		if node is Node2D and not wizard.eyes.sees_node(node as Node2D):
			continue
		var id := node.get_instance_id()
		if not held.has(id):
			held[id] = _record(node)
		(held[id] as Sighting).look(node)
		shown[id] = true
	for id: int in held.keys():
		if not shown.has(id) and wizard.eyes.sees_point((held[id] as Sighting).sight_point):
			(held[id] as Sighting).believed = false  # (it has looked at the place, and it is not there)
			held.erase(id)
	var out := held.values()
	_known[group] = out
	return out


## Drops what it believes of a thing it has stood on and found gone (a page read away while it
## looked
## the other way is believed until then: see `known`). Wherever the thing was kept.
func forget_thing(id: int) -> void:
	for group: StringName in _kept.keys():
		var held: Dictionary = _kept[group]
		if held.has(id):
			(held[id] as Sighting).believed = false
			held.erase(id)
	_known.clear()


## Starts what it keeps of a thing it has set eyes on.
func _record(node: Node) -> Sighting:
	var row: Sighting = (SeenPage.new() if node is PagePickup or node.is_in_group(&"food")
			else Sighting.new())
	row.node_id = node.get_instance_id()
	if not _seen.has(row.node_id):
		_seen[row.node_id] = brain.clock
		_forget()
	return row


## A thing noticed some other way than by lying on its screen (a page by its glow).
func mark(node: Node) -> void:
	if not _seen.has(node.get_instance_id()):
		_seen[node.get_instance_id()] = brain.clock
		_forget()
	for group: StringName in KEPT:
		var held: Dictionary = _kept.get_or_add(group, {})
		if node.is_in_group(group) and not held.has(node.get_instance_id()):
			var row := _record(node)
			row.look(node)
			held[row.node_id] = row


## Whether a gate is open, as far as it has seen: one it is not looking at is as it was when it last
## did.
func gate_open(_entry: Dictionary, target: Vector2, live: bool) -> bool:
	var key: Vector2 = target
	if wizard.eyes.sees_point(target):
		_open[key] = live
	return _open.get(key, false)


## How many pieces of a gate have gone, as far as it has seen: a gate it is not looking at is as it
## was when it last did (a person sees the pieces fall, not the count).
func gate_pieces_gone(entry: Dictionary, target: Vector2) -> int:
	if wizard.eyes.sees_point(target):
		_pieces[target] = (entry.get("gone", []) as Array).count(true)
	return _pieces.get(target, 0)


## The portals it believes open, as {"id", "at", "lift"}: one that has closed out of its sight is
## still there to it until it sees the place.
func portals() -> Array:
	for portal: Sighting in known(&"field_portals"):
		if not portal.facts.get("closing", false):
			_portals[portal.node_id] = {"id": portal.node_id, "at": portal.global_position,
				"lift": portal.facts.get("lift", 0.0)}
	for id: int in _portals.keys():
		if not portal_there(_portals[id]):
			_portals.erase(id)
	return _portals.values()


## Whether a portal it is after is still there, as far as it has seen.
func portal_there(portal: Dictionary) -> bool:
	if not wizard.eyes.sees_point(portal["at"]):
		return true
	var node := (instance_from_id(portal["id"]) as FieldPortal if is_instance_id_valid(portal["id"])
		else null)
	return node != null and not node.is_closing()


## Seconds since it first noticed a thing.
func known_for(id: int) -> float:
	return brain.clock - float(_seen.get(id, brain.clock))


## Whether it has set eyes on this statue, portal or pocket of air.
func has(node: Node) -> bool:
	return _seen.has(node.get_instance_id())


func _gate_mark(gate: Dictionary) -> String:
	return brain.gates.gate_key(gate)


## A crossing is seen by its statue, or by any of its brink; and one it is in is felt, dark or not.
func _in_view(crossing: Dictionary) -> bool:
	if crossing.get("post") != null and wizard.eyes.sees_point(crossing["post"].center()):
		return true
	if not crossing.has("span"):
		return false
	var span: Rect2 = crossing["span"]
	if span.grow(WizardRoute.TILE * 0.5).has_point(wizard.center()):
		return true
	var inside := span.grow(-2.0)
	for point: Vector2 in [inside.position, Vector2(inside.get_center().x, inside.position.y),
		Vector2(inside.end.x, inside.position.y), inside.get_center()]:
		if wizard.eyes.sees_point(point):
			return true
	return false
