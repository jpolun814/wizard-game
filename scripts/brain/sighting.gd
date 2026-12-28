class_name Sighting
extends RefCounted

## What an AI wizard last saw of one thing in the world: where it was and what it showed then, not
## what it is now. A person who looked away does not see a page taken, a ring fade or a portal
## close; they believe the thing is as they last saw it until they look at the place again and it is
## not there (`BrainNotice.known` makes these, and drops one only when its place is seen without
## it).
## A brain must not read a node of the world instead: no test checks this now.

var node_id := 0                   # the thing's instance id: its name while it is believed
var global_position := Vector2.ZERO  # where it was when last seen
var facts := {}                    # what the thing's `sight_facts` said when last seen
var sight_point := Vector2.ZERO    # what `Eyes.sees_node` tests: one test decides both ways
var sight_z := 0                   # and the drawing order it was seen at, which says what covers it
var believed := true               # false once its place has been seen without it


## Takes in what the thing looks like now: it is on the screen.
func look(node: Node) -> void:
	if node is Node2D:
		global_position = (node as Node2D).global_position
		sight_z = (node as Node2D).z_index
		sight_point = (SpellTargets.center_of(node) if node is CollisionObject2D
				else global_position)
	if node.has_method("sight_facts"):
		facts = node.sight_facts()
