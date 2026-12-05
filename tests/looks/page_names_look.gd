extends Node

## A picture of pages arriving at once, to see the names and their small drawings beside the wizard: two places' pages are read together,
## and each name rises in its school's color with its shape beside it. Needs a window (pass --audio-driver Dummy).
##
##     godot --path . --audio-driver Dummy tests/looks/page_names_look.tscn -- out=FILE.png

func _ready() -> void:
	var out := "user://page_names.png"
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("out="):
			out = argument.substr(4)
	var room: Tutorial = load("res://scenes/tutorial.tscn").instantiate()
	add_child(room)
	for k in 90:
		await get_tree().physics_frame
	var player: Wizard = room.player
	var pages: Array = get_tree().get_nodes_in_group("pages")
	pages.sort_custom(func(a: PagePickup, b: PagePickup) -> bool: return a.global_position.x < b.global_position.x)
	# Two places read at the same moment: their pages fly to the wizard together.
	room.read_page(pages[0], player)
	room.read_page(pages[1], player)
	for k in 70:
		await get_tree().physics_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()
