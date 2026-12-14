extends Node
## Tool, not a test: prints what a seed deals and lays, so a change to the page lists can be shown not to move the
## unique pages. For each seed: every world's allotted pages (MatchState.page_allotment) and the pages of the first
## world as it is laid (its pickups, by name and column). Run:
##   godot --path . --audio-driver Dummy res://tests/tools/page_dump.tscn -- out=FILE

func _ready() -> void:
	var out := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
	var lines := PackedStringArray()
	var seeds: Array = [1]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seed="):
			seeds = [int(arg.substr(5))]
	for seed_value in seeds:
		var state := MatchState.new()
		state.begin(seed_value)
		# the first world's seed as a match gives it (match_state.seed_for), so the world lays this seed's pages
		state.next_seed = state.seed_for(0, Incantation.seed_count())
		var allot: Dictionary = state.page_allotment(8)
		for k in (allot["worlds"] as Array).size():
			lines.append("SEED %d WORLD %d ALLOTTED %s" % [seed_value, k, ",".join(PackedStringArray(allot["worlds"][k]))])
		lines.append("SEED %d SPARE %s" % [seed_value, ",".join(PackedStringArray(allot["spare"]))])
		var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
		await SuiteRoom.frames(self, 60)
		var pickups := get_tree().get_nodes_in_group(&"pages")
		var laid: Array[String] = []
		for node in pickups:
			if node is PagePickup:
				laid.append("%s@%d" % [(node as PagePickup).page, roundi(node.global_position.x)])
		laid.sort()
		var world := get_tree().get_first_node_in_group(&"world") as World
		var seen := "state.seed_base %d world.seed_value %s" % [state.seed_base, str(world.seed_value) if world != null else "none"]
		lines.append("SEED %d LAID %d (%s) %s" % [seed_value, laid.size(), seen, " ".join(laid)])
		host.queue_free()
		await SuiteRoom.frames(self, 4)
	var text := "\n".join(lines) + "\n"
	if out != "":
		var file := FileAccess.open(out, FileAccess.WRITE)
		file.store_string(text)
	print(text)
	get_tree().quit()
