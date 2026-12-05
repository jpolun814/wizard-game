extends Node

## The sparring court and its crystals, seen from the player's column (col=, default -30). `-- out=DIR col=N` (needs a window; pass --audio-driver Dummy).

func _ready() -> void:
	var out := "user://court"
	var col := -30
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
		if arg.begins_with("col="):
			col = int(arg.substr(4))
	DirAccess.make_dir_recursive_absolute(out)
	var lab: Node = load("res://scenes/lab.tscn").instantiate()
	add_child(lab)
	for k in 60:
		await get_tree().process_frame
	var player: Wizard = lab.player
	player.global_position = Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(lab._cells, col) - 40.0)
	for k in 60:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out + "/court.png")
	print("saved ", out)
	get_tree().quit()
