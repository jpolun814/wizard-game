class_name WasBrainNotice
extends RefCounted

## What stands about an AI wizard that it has set eyes on: obstacles, crossings, statues, portals and pockets of air. A world and a room hand over the same two
## lists (`closed_gates`, `crossings`); the brain reads them only through here, and knows of nothing in them until it has been on its screen in plain sight, as a
## person would (`Eyes.sees_point`: nothing off the screen, behind smoke or unlit in the dark). `knowledge_check` fails on a read that goes round this.

const THINGS: Array[StringName] = [&"sentinels", &"field_portals", &"air_pockets"]

var _seen := {}  # "gate …" and "cross …" names, and instance ids -> true

var brain: WasWizardBrain
var wizard: Wizard


func _init(owner: WasWizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Takes in what is in view now (see WasBrainExplore.note_sights, which does the same for pages and ground).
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
				_seen[node.get_instance_id()] = true


## The obstacles still standing that it knows of.
func gates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var world := brain.the_world()
	if world != null:
		for gate: Dictionary in world.closed_gates():
			if _seen.has(_gate_mark(gate)):
				out.append(gate)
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
	if span.grow(WasWizardRoute.TILE * 0.5).has_point(wizard.center()):
		return true
	var inside := span.grow(-2.0)
	for point: Vector2 in [inside.position, Vector2(inside.get_center().x, inside.position.y), Vector2(inside.end.x, inside.position.y), inside.get_center()]:
		if wizard.eyes.sees_point(point):
			return true
	return false
