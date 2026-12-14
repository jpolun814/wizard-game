extends Node
## Tool, not a test: opens the jungle as a match opens its first world (seed from WIZARD_SEED) and prints where its
## pages lie: the landmark columns, the halls, the columns of every page, and the copies made and laid. Run with
##   WIZARD_SEED=2 godot --path . --audio-driver Dummy res://tests/tools/copies_diag.tscn -- biome=jungle

func _ready() -> void:
	run()


func run() -> void:
	var biome := "jungle"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("biome="):
			biome = arg.substr(6)
	var state := MatchState.new()
	state.first_biome = biome
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 60)
	var world := get_tree().get_first_node_in_group(&"world") as World
	var graph := world.graph
	var halls := 0
	for room in graph.rooms:
		if room["lock"] == -1 and not room.has("surface"):
			halls += 1
	var columns := []
	for node in get_tree().get_nodes_in_group(&"pages"):
		columns.append(roundi(node.global_position.x / float(World.TILE)))
	columns.sort()
	print("DIAG biome %s width %d landmarks %s trees %d halls %d" % [world.state.plan()["biome"], graph.size.x,
		str(graph.surface["landmarks"]), (graph.surface["trees"] as Array).size(), halls])
	print("DIAG page columns %s" % str(columns))
	print("DIAG ponds %d mud %d thorns %d" % [(graph.surface.get("ponds", []) as Array).size(), (graph.surface.get("mud", []) as Array).size(), (graph.surface.get("thorns", []) as Array).size()])
	print("DIAG made %d laid %d" % [world.copies_made, world.copies_laid])
	print("DIAG castles %d" % (graph.surface["castles"] as Array).size() if graph.surface.has("castles") else "DIAG castles 0")
	get_tree().quit()
