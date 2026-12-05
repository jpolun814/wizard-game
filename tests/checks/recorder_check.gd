extends Node

## The match recorder writes a world: every wizard, the person's keys and hands, a cast, a blow and the things in the world, and closes the file at the end.

var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	var dir := "user://recorder_check_logs"
	MatchRecorder.force = true
	MatchRecorder.folder = dir
	Dice.reset(5)
	state.next_seed = 5
	var world: Node = load("res://scenes/world.tscn").instantiate()
	world.state = state
	add_child(world)
	await get_tree().create_timer(2.0).timeout
	var recorder: MatchRecorder = world.get_node_or_null("MatchRecorder")
	var ok := recorder != null and recorder._recording()
	var path := recorder._path if recorder != null else ""
	var packed := path.trim_suffix(JsonLog.PLAIN) + JsonLog.PACKED
	if ok:
		var d := InputEventKey.new()
		d.physical_keycode = KEY_D
		d.keycode = KEY_D
		d.pressed = true
		recorder._input(d)
		world.player.stamina = 150.0
		MatchStats.of(world.player).strike(world.player)
		world.player.take_damage(3)
		world.player.daze_time = 2.0
		world.caster.cast_resolved.emit("Ignite", "directional", world.player.center(), 0.0, {})
		world.ritual.finished.emit("minimap", 0.9, false)
		await get_tree().create_timer(0.6).timeout
		MatchRecorder.finish(world)
	JsonLog.wait()
	var by_type := {}
	for record: Dictionary in JsonLog.read(packed):
		by_type.get_or_add(record["type"], []).append(record)
	for type in ["head", "wizard", "person", "mouse", "controls", "key", "hit", "object", "cast", "states", "chant", "terrain", "terrain_row", "end"]:
		if not by_type.has(type):
			print("no ", type, " record")
			ok = false
	if ok:
		var me: int = world.player.get_instance_id()
		ok = by_type["key"].any(func(r: Dictionary) -> bool: return r["key"] == "D" and r["down"]) \
			and by_type["cast"].any(func(r: Dictionary) -> bool: return int(r["id"]) == me and r["spell"] == "Ignite") \
			and by_type["states"].any(func(r: Dictionary) -> bool: return int(r["id"]) == me and r["states"].has("dazed")) \
			and not recorder._recording()
	var bytes := FileAccess.get_file_as_bytes(packed)
	ok = ok and bytes.size() > 4 and bytes.decode_u32(0) == 0xFD2FB528 and not FileAccess.file_exists(path)  # a real Zstandard file, and the plain one gone
	DirAccess.remove_absolute(packed)
	print("PASS the match recorder writes wizards, hands, blows and the world" if ok else "FAIL match recorder")
	get_tree().quit()
