extends Node

## Tide Surf on a hill, once each way. `WORLD_SEED=4 ... -- out=DIR` (needs a window).


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
	var in_world := OS.get_cmdline_user_args().has("world")
	if in_world:
		state.random_start = false
		state.arrive_by_portal = false
		state.next_seed = int(OS.get_environment("WORLD_SEED")) if OS.get_environment("WORLD_SEED") != "" else 4
	var arena: Node = load("res://scenes/world.tscn" if in_world else "res://scenes/lab.tscn").instantiate()
	arena.state = state
	add_child(arena)
	for k in 40:
		await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(out)
	var shift := -100.0  # the ramp at the left of the start
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("shift="):
			shift = float(arg.substr(6))
	var player: Wizard = arena.player
	player.ledger.learn_all()
	for side in [1.0, -1.0]:
		if in_world and side > 0.0:
			var column := 330
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("column="):
					column = int(arg.substr(7))
			var floors: PackedInt32Array = arena.graph.surface["floor"]
			if OS.get_cmdline_user_args().has("hill"):  # a gentle slope to ride along: the floor rises 4 to 6 rows over 12 columns
				for c in range(60, floors.size() - 60):
					var rise := floors[c - 6] - floors[c + 6]
					if rise >= 2 and rise <= 3 and absi(floors[c - 12] - floors[c + 12]) <= 12 and c > column:
						column = c
						break
			var at := Vector2((column + 0.5) * 32.0, floors[column] * 32.0 - 60.0)
			arena._ground.watch([at] as Array[Vector2], true)
			for k in 15:
				await get_tree().physics_frame
			player.global_position = arena.landing(at)
		elif not in_world and side > 0.0 and not OS.get_cmdline_user_args().has("puddle"):
			player.global_position = arena.landing(player.global_position + Vector2(shift, -40.0))
		if side > 0.0 and OS.get_cmdline_user_args().has("puddle"):  # a shallow sheet of water on level ground, ahead of the rider
			PondQueries.spill(arena, arena._ground, player.global_position + Vector2(120.0, -6.0), 12.0)
			await get_tree().create_timer(4.0).timeout
			player.global_position = arena.landing(player.global_position + Vector2(-20.0, -40.0))
			for pond: Pond in get_tree().get_nodes_in_group("ponds"):
				if pond.grid != null and not pond.lava:
					var xs := player.global_position.x + 120.0
					print("PUDDLE surface_at(x+120)=", pond.grid.surface_at(xs), " rider y=", player.global_position.y, " region=", pond.region())
		player.velocity = Vector2.ZERO
		player.facing = side
		await get_tree().physics_frame
		arena.casting.by("Tide Surf", "caster", player.global_position, 0.0 if side > 0.0 else PI, {"accuracy": 0.9}, player)
		for frame in 16:  # a run of frames a tenth of a second apart, to look at the motion
			await get_tree().create_timer(0.1).timeout
			get_viewport().get_texture().get_image().save_png(out + "/run_%d_%02d.png" % [int(side), frame])
		for node in get_tree().get_nodes_in_group("lasting"):
			if node is TideSurf:
				print("FLOOR ", node._floor)
				node.queue_free()
		player.surf_time = 0.0
		await get_tree().create_timer(0.8).timeout
	get_tree().quit()
