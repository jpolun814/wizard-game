class_name AirPocket
extends Node2D

## A pocket of air in a wreck on the sea floor (`13_special_worlds.md`): a hollow of the hull that
## the sea has not filled. Whoever stands in it is not under water, so
## they breathe again, and can cast fire and say a chant there. Its origin is the middle of its
## floor. It is only the room of the hull: the sea says no to
## every question about water there (Pond.wet_at).

# how far under its floor line the room still counts: what lies on the floor is at that very height
const FLOOR_LIP := 2.0
const DROP_STEP := 2.0  # how finely the floor under it is felt for, going down
# and how far apart across the room: each feel asks the rock, and the world is loading
const DROP_ACROSS := 8.0
const DROP_MOST := 320.0  # and how far down, at the most

# the room, in pixels: its width, and how high it rises over the floor
var size := Vector2(150.0, 110.0)
# how far under its floor line the floor lies where it dips: the air goes down to it (`reach_down`)
var drop := 0.0


func _ready() -> void:
	add_to_group("air_pockets")


## What an AI wizard that sees it keeps of it (`Sighting`).
func sight_facts() -> Dictionary:
	return {"size": size}


## True when a point of the world lies in the room of the pocket, its floor included.
func has_point(point: Vector2) -> bool:
	return Rect2(global_position + Vector2(-size.x * 0.5, -size.y),
		size + Vector2(0.0, drop + FLOOR_LIP)).has_point(point)


## Takes the air down to the ground under the room, wherever that lies under its floor line: left
## alone, water would lie between the two. `solid` says whether a point of the world is ground.
func reach_down(solid: Callable) -> void:
	var across := ceili(size.x / DROP_ACROSS)
	for k in across + 1:  # (both sides of the room, and evenly between them)
		var x := size.x * (float(k) / across - 0.5)
		var down := 0.0
		while down < DROP_MOST and not solid.call(global_position + Vector2(x, down)):
			down += DROP_STEP
		drop = maxf(drop, down)


## True when a point of the world lies in any air pocket.
static func holds(tree: SceneTree, point: Vector2) -> bool:
	for node: Node in tree.get_nodes_in_group("air_pockets"):
		if (node as AirPocket).has_point(point):
			return true
	return false
