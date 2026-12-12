class_name Rewind
extends RefCounted

## What the world's nodes were on each tick the person's own wizard played, so that a replay can ask
## them (touch, pull_on) as they were on the tick it plays over, not as they are now. Rocket League
## does the same in a correction: "Revert all physics actors to that frame in history", then run
## the frames again (Jared Cone, GDC 2018, slide 159); netfox's RollbackSynchronizer records every
## state property each tick and restores it for a rollback. Here the nodes already ran forward on
## this machine, so what is kept is their own record of those ticks, not a second run of them.
##
## A node in the group "touchers" or "pullers" whose hook reads what changes (an age, a place)
## gives `rewind_state()`, a dictionary of it, and `rewind_to(state)`, which sets it back. One whose
## hook reads nothing that changes, or keeps its own record by tick, says so in a line that starts
## `## Rewind:`. `tests/static/rewinds_what_acts_on_a_body.py` fails on a script with a hook and
## neither.

const GROUPS: Array[StringName] = [&"touchers", &"pullers"]
const KEPT := 240  # ticks of history for each node (what the person's records are kept for)
const HISTORY := &"rewind_history"  # on the node: tick -> state
const LIVE := &"rewind_live"  # on the node, while it is set back: what it is now


## After the person's wizard has played a tick: every node notes what it is on that tick.
static func keep(tree: SceneTree, tick: int) -> void:
	for group: StringName in GROUPS:
		for node: Node in tree.get_nodes_in_group(group):
			if not node.has_method(&"rewind_state"):
				continue
			var history: Dictionary = node.get_meta(HISTORY, {})
			history[tick] = node.rewind_state()
			history.erase(tick - KEPT)
			node.set_meta(HISTORY, history)


## Sets a node back to what it was on a tick the wizard plays over again. False when it had no hand
## in that tick: it was made after it (a cast made ahead of the server's has `made_at`). A node
## with no record of the tick, and not made ahead, stays as it is: it came from the server, which
## had it there.
static func at(node: Node, tick: int) -> bool:
	var history: Dictionary = node.get_meta(HISTORY, {})
	if history.has(tick):
		node.set_meta(LIVE, node.rewind_state())
		node.rewind_to(history[tick])
		return true
	return int(node.get_meta(&"made_at", -1)) < tick


## Puts a node that `at` set back to what it is now.
static func back(node: Node) -> void:
	if node.has_meta(LIVE):
		node.rewind_to(node.get_meta(LIVE))
		node.remove_meta(LIVE)
