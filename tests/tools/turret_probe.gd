extends Node
## Tool, not a test: walks a wizard across a stretch of the tutorial at normal speed, holding the move key the way a
## player does (Input.action_press), with stamina kept full and no veil. The tutorial's strike-down rule is switched off
## for the probe, so the wizard lives through every hit. It prints each bolt a turret fires, and each hit that lands
## (the wizard's damaged signal), with the time and the column, and the smallest gap between hits.
## Used to place the Crimson Veil rows (docs/handoff/32b_levels_build.md step 8).
## Run:  WIZARD_SEED=1 godot --path . --audio-driver Dummy res://tests/tools/turret_probe.tscn -- from=700 to=745


func _ready() -> void:
	var from := 0
	var to := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("from="):
			from = int(arg.substr(5))
		elif arg.begins_with("to="):
			to = int(arg.substr(3))
	run(from, to)


func run(from: int, to: int) -> void:
	var host := await SuiteRoom.open(self, "res://scenes/tutorial.tscn")
	await SuiteRoom.frames(self, 60)
	var arena: Arena = host.current
	var wizard: Wizard = arena.player
	for connection in wizard.damaged.get_connections():
		if connection.callable.get_method() == "_on_player_hurt":
			wizard.damaged.disconnect(connection.callable)
	var bolts := []
	var hits := []
	var clock := [0]
	arena.child_entered_tree.connect(func(node: Node) -> void:
		if node is EnemyBolt:
			bolts.append({"t": clock[0], "col": roundi(node.global_position.x / float(ArenaGen.TILE))}))
	wizard.damaged.connect(func(_amount: int) -> void:
		hits.append({"t": clock[0], "col": roundi(wizard.global_position.x / float(ArenaGen.TILE))}))
	wizard.infinite_time = 1.0e9
	wizard.global_position = arena.ground_below(Vector2(ArenaGen.column_x(from), 0.0))
	await get_tree().physics_frame
	var end_x := float(ArenaGen.column_x(to))
	while wizard.global_position.x < end_x:
		clock[0] += 1
		wizard.stamina = wizard.max_stamina
		Input.action_press("move_right")
		await get_tree().physics_frame
	Input.action_release("move_right")
	print("PROBE from %d to %d: %d bolts fired, %d hits landed" % [from, to, bolts.size(), hits.size()])
	for bolt: Dictionary in bolts:
		print("PROBE bolt at %.2f s, column %d" % [bolt["t"] / 60.0, bolt["col"]])
	for hit: Dictionary in hits:
		print("PROBE hit at %.2f s, column %d" % [hit["t"] / 60.0, hit["col"]])
	var gap := 1.0e9
	for k in range(1, hits.size()):
		gap = minf(gap, (hits[k]["t"] - hits[k - 1]["t"]) / 60.0)
	print("PROBE smallest gap between hits: %s" % ("none" if hits.size() < 2 else "%.2f s" % gap))
	get_tree().quit()
