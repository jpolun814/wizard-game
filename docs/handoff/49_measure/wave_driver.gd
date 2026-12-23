extends SceneTree

## Scratch measurement for #49 (not part of the game; delete when done). Runs the duel scene,
## then casts Tide Surf once from a wizard on flat-ish ground through the arena's spawner, and logs
## where the wave starts and ends. Run:  godot --headless --path . -s docs/handoff/49_measure/wave_driver.gd

var _elapsed := 0.0
var _cast := false
var _start_x := 0.0
var _wave: Node = null
var _last_log := 0.0
var _gone := false
var _last_x := 0.0


func _initialize() -> void:
	root.add_child.call_deferred((load("res://ai_tools/arena/ai_arena.tscn") as PackedScene).instantiate())


func _process(delta: float) -> bool:
	_elapsed += delta
	var arena := _find_arena(root)
	if arena == null:
		if _elapsed > 5.0 and _elapsed < 5.1:
			for node: Node in root.find_children("*", "", true, false):
				if node.get_script() != null:
					print("WAVEDRV node %s %s" % [node.name, node.get_script().resource_path])
		return false
	if not _cast and _elapsed > 4.0:
		var wizards := get_nodes_in_group("wizards")
		print("WAVEDRV arena found, %d wizards" % wizards.size())
		for w: Node in wizards:
			if w.get("dead") == false and (w as Node2D).is_inside_tree():
				_start_x = (w as Node2D).global_position.x
				print("WAVEDRV cast from x=%.1f" % _start_x)
				arena.get("spawner").call("spawn", "Tide Surf", "directional", (w as Node2D).global_position,
					0.0, {"held": 0}, w)
				_cast = true
				break
	for node: Node in root.find_children("*", "", true, false):
		if node.get_script() != null and String(node.get_script().resource_path).ends_with("tide_surf.gd"):
			_wave = node
	if _wave != null and not is_instance_valid(_wave) and not _gone:
		_gone = true
		print("WAVEDRV wave gone at t=%.2f, last x=%.1f" % [_elapsed, _last_x])
	if _wave != null and is_instance_valid(_wave):
		_last_x = (_wave as Node2D).global_position.x
	if _wave != null and is_instance_valid(_wave) and _elapsed - _last_log > 0.2:
		_last_log = _elapsed
		print("WAVEDRV wave x=%.1f" % (_wave as Node2D).global_position.x)
	return false


func _find_arena(node: Node) -> Node:
	if node.get_script() != null and String(node.get_script().resource_path).ends_with("scripts/arena/world.gd"):
		return node
	for child: Node in node.get_children():
		var found := _find_arena(child)
		if found != null:
			return found
	return null
