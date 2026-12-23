class_name WasBrainNotice
extends RefCounted

## What stands about an AI wizard that it has set eyes on: statues, portals and pockets of air. The brain reads them only through here, and knows of nothing until it has been on its screen in plain sight, as a
## person would (`Eyes.sees_point`: nothing off the screen, behind smoke or unlit in the dark). `knowledge_check` fails on a read that goes round this.

const THINGS: Array[StringName] = [&"sentinels", &"field_portals", &"air_pockets"]

var _seen := {}  # instance id -> true

var brain: WasWizardBrain
var wizard: Wizard


func _init(owner: WasWizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Takes in what is in view now (see WasBrainExplore.note_sights, which does the same for pages and ground).
func look() -> void:
	for group in THINGS:
		for node: Node2D in wizard.get_tree().get_nodes_in_group(group):
			if wizard.eyes.sees_node(node):
				_seen[node.get_instance_id()] = true


## Whether it has set eyes on this statue, portal or pocket of air.
func has(node: Node) -> bool:
	return _seen.has(node.get_instance_id())
