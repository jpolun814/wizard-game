extends Node

## The level room, in pictures: the chant zone with its page, the portal after a level is said, and the sparring room. `-- out=DIR`
## (needs a window; pass --audio-driver Dummy).

func _ready() -> void:
	var out := "user://level_room"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
	DirAccess.make_dir_recursive_absolute(out)
	GameSettings.path = "user://level_room_look_options.cfg"
	GameSettings.values = GameSettings.DEFAULTS.duplicate()
	var lab: Lab = load("res://scenes/lab.tscn").instantiate()
	add_child(lab)
	for k in 40:
		await get_tree().process_frame
	var player: Wizard = lab.player
	player.global_position = Vector2(ArenaGen.column_x(-31), ArenaGen.surface_y(lab._cells, -31) - 40.0)
	for k in 30:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/1_zone.png")
	lab.ritual._on_submit("quinque")
	for k in 20:
		await get_tree().process_frame
	player.global_position = Vector2(ArenaGen.column_x(-22), player.global_position.y)
	for k in 30:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/2_portal.png")
	player.global_position = Vector2(ArenaGen.column_x(-33), player.global_position.y)
	for k in 90:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/2b_wall.png")
	player.global_position = Vector2(ArenaGen.column_x(8), ArenaGen.surface_y(lab._cells, 8) - 40.0)  # far enough right that the portal is off the screen: the arrow points at it
	for k in 90:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/2c_arrow.png")
	lab.queue_free()
	await get_tree().process_frame
	var room: Sparring = load("res://scenes/sparring.tscn").instantiate()
	room.state = MatchState.new()
	room.state.sparring_level = 5
	add_child(room)
	for k in 60:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/3_sparring.png")
	get_tree().quit()
