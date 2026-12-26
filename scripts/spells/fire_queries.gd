class_name FireQueries
extends RefCounted

## Spatial queries for active fires in the scene tree (cached once per physics frame).

static var _fires: Array = []
static var _fires_frame := -1
static var _fires_count := -1
static var _fires_tree: SceneTree


## Every fire burning, as {at, heat, size, shot}, and `lights` false for one the dark is not lit by.
static func fire_points(tree: SceneTree) -> Array:
	var frame := Engine.get_physics_frames()
	var count := tree.get_nodes_in_group("fires").size()
	if frame == _fires_frame and count == _fires_count and tree == _fires_tree:
		return _fires
	var fires := []
	for node in tree.get_nodes_in_group("fires"):
		if node.has_method("fire_profile"):
			fires.append_array(node.fire_profile())
	_fires = fires
	_fires_frame = frame
	_fires_count = count
	_fires_tree = tree
	return fires


## True when any fire, a fireball in flight included, touches a box in the world.
static func fire_touching(tree: SceneTree, box: Rect2) -> bool:
	for fire in fire_points(tree):
		var at: Vector2 = fire["at"]
		if at.distance_to(at.clamp(box.position, box.end)) < maxf(fire["size"], 0.0) + 8.0:
			return true
	return false


## The heat of the hottest steady fire (not a shot in flight) within reach of a box, or 0.
static func fire_heat_near(tree: SceneTree, box: Rect2, reach: float) -> float:
	var heat := 0.0
	for fire in fire_points(tree):
		if fire["shot"]:
			continue
		var at: Vector2 = fire["at"]
		var nearest := at.clamp(box.position, box.end)
		if at.distance_to(nearest) < reach + fire["size"]:
			heat = maxf(heat, fire["heat"])
	return heat
