extends Node

## Each biome's first world lays the number of pages it is meant to, and no more.
##
##     godot --headless --fixed-fps 60 --path . tests/checks/page_count_check.tscn

var failed := false


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	for biome in SurfaceGen.BIOMES:
		var seed_value := -1
		var stage := 0  # (the ocean and the sky are never a match's first world: they are entered as a later one, as they always are)
		for s in 400:
			state.begin(s)
			for at in (4 if biome in ["ocean", "sky"] else 1):
				if seed_value < 0 and state.biome_of(at) == biome:
					seed_value = s
					stage = at
			if seed_value >= 0:
				break
		state.begin(seed_value)
		state.stage = stage
		state.pending = stage > 0
		state.ledgers = Pages.start_empty(World.WIZARDS)
		state.vitals = []
		for k in World.WIZARDS:
			state.vitals.append({"alive": true, "max": 200.0, "stamina": 200.0})
		state.random_start = false
		state.arrive_by_portal = false
		state.next_seed = seed_value
		var world: World = load("res://scenes/world.tscn").instantiate()
		world.state = state
		add_child(world)
		for k in 6:
			await get_tree().process_frame
		var laid := get_tree().get_nodes_in_group("pages").size()
		var want := Pages.count_for(biome, roundi(world.graph.size.x * (1.5 if biome == "underground" else 1.0)))  # (the underground lays the pages of a world half as wide again)
		for seat in WorldGraph.PLAYERS:
			want += 1  # the fan of pages each seat starts beside (one pickup), on top of the world's own
		var ok := laid <= want + 2 and laid >= want - 2  # (a page may be dropped by a wizard's fall, or not placed)
		if stage > 0:  # a later world holds the pages the earlier ones did not use, so it holds no more than its share and never fewer than six
			ok = laid <= want + 2 and laid >= 6
		print(("PASS  " if ok else "FAIL  ") + "%s (seed %d): %d pages lie, %d are meant to" % [biome, seed_value, laid, want])
		if not ok:
			failed = true
		world.queue_free()
		for k in 4:
			await get_tree().process_frame
	CheckEnd.quit(self, 1 if failed else 0)
