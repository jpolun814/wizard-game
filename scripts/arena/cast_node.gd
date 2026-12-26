class_name CastNode
extends Node

## One cast, as the server owns it (see CastSpawn): it holds what the cast's recipe made, is seen
## only by the machines that were in the scene when it was cast, and on the server frees itself
## when everything it made is gone, which ends the copies on the other machines.

var made: Array = []
var visible_to: Array = []
# the machines that were here when it was cast, as the spawn data says them: it is new to these, and
# to no other, so one that leaves the scene is taken out
var _new_to: Array = []
var _seen := MultiplayerSynchronizer.new()


func _ready() -> void:
	_seen.name = &"Seen"
	_seen.replication_config = SceneReplicationConfig.new()
	# (seen by the machines in the scene when it was cast, for as long as they are still in it: one
	# that has gone to another scene has no node to be told about)
	_seen.add_visibility_filter(
		func(peer: int) -> bool: return visible_to.has(peer) and Net.is_here(peer))
	Net.scenes_changed.connect(_scenes_changed)
	add_child(_seen)
	_seen.update_visibility()


## Who it is sent to as it is cast (the array of the spawn data itself, which the spawner sends on).
func see(heard: Array) -> void:
	_new_to = heard
	visible_to = heard.duplicate()


## From now on this person's machine has it too (see CastSpawn.show_to).
func show_to(peer: int) -> void:
	if not visible_to.has(peer):
		visible_to.append(peer)
	_seen.update_visibility()


func _scenes_changed() -> void:
	if is_inside_tree() and multiplayer.is_server():
		for peer: int in _new_to.duplicate():
			if not Net.is_here(peer):
				_new_to.erase(peer)
				visible_to.erase(peer)
	_seen.update_visibility()


func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server():
		return
	for node: Variant in made:
		if is_instance_valid(node) and not (node as Node).is_queued_for_deletion():
			return
	queue_free()


## What the cast made ends now, on a machine that was told the server's cast is over.
func end_made() -> void:
	for node: Variant in made:
		if not is_instance_valid(node) or (node as Node).is_queued_for_deletion():
			continue
		if (node as Node).has_method(&"end"):
			node.call(&"end")
		else:
			(node as Node).queue_free()
