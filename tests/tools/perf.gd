extends Node

## Times a generated world while the wizard runs along the surface, then down a tunnel.
##   godot --path . tests/tools/perf.tscn -- seed=11 biome=jungle mode=noai,nosprites
## Prints, each second: frames per second, the median and slowest frame, how many frames took over 20 and over 33 ms,
## and what the engine says it spent. Measurement starts once the world is built (the first second includes warm-up).
## Options: scene=NAME, seed=N, biome=NAME (the first world is that biome), still=1 (the player stands where it is),
## mode=A,B,... (each switched off once, at the first second: see _apply).

var _arena: Node
var _t := 0.0
var _frames := 0
var _worst := 0.0
var _sum := 0.0
var _second := 0
var _modes: Array[String] = []
var _scene := "world"
var _still := false
var _times: PackedFloat64Array = []  # every frame's time this second (seconds), for the median
var _over20 := 0  # frames this second that took more than 20 ms
var _over33 := 0  # frames this second that took more than 33 ms
var _track := false  # track=1: the performance recorder is attached (the overhead proof compares this with the default)
var _seconds := 14.0  # how long the run lasts (seconds=N)
var _cost_sum := 0.0  # the engine's process and physics time, summed over this second, for the mean
var _plan_sum := 0.0  # the planner's own time (track=1: PerfTimer reads it), summed over this second
var _plan_worst := 0.0  # and its worst frame this second
var _ticks_at := 0  # the physics tick count at the last report: the difference is the ticks run this second (more than 60 means a catch-up)


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seconds="):
			_seconds = float(arg.split("=")[1])
		if arg.begins_with("scene="):
			_scene = arg.split("=")[1]
		if arg.begins_with("mode="):
			for one in arg.split("=")[1].split(","):
				_modes.append(one)
		if arg == "still=1":
			_still = true
		if arg.begins_with("seed="):
			state.next_seed = int(arg.split("=")[1])
		if arg == "track=1":
			_track = true
			PerfRecorder.force = true
			PerfRecorder.folder = "user://perf_probe_logs"
		if arg.begins_with("biome="):
			# the first world of the match is this biome, whatever the seed would deal (state.begin takes it)
			state.first_biome = arg.split("=")[1]
	var begun := Time.get_ticks_msec()
	_arena = load("res://scenes/%s.tscn" % _scene).instantiate()
	_arena.state = state
	add_child(_arena)
	print("built in %d ms, biome %s" % [Time.get_ticks_msec() - begun, state.plan()["biome"]])


func _process(delta: float) -> void:
	_t += delta
	_frames += 1
	_sum += delta
	_worst = maxf(_worst, delta)
	_times.append(delta)
	_cost_sum += Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	_plan_sum += PerfTimer.last_seconds(&"planner")
	_plan_worst = maxf(_plan_worst, PerfTimer.last_seconds(&"planner"))
	if delta > 0.020:
		_over20 += 1
	if delta > 0.033:
		_over33 += 1
	if _t > 1.0 and _t - delta <= 1.0:
		for one in _modes:
			_apply(one)
	if _t > 2.0 and not _still and not Input.is_action_pressed("move_right"):
		Input.action_press("move_right")
	if _t > _seconds:
		get_tree().quit()
	if _sum >= 1.0:
		_second += 1
		_report()


func _report() -> void:
	_times.sort()
	var median := _times[_times.size() / 2] * 1000.0 if _times.size() > 0 else 0.0
	print("t=%2d  %3d fps  mean cost %4.2f ms  track %s  median %4.1f ms  over20 %2d  over33 %2d  worst %5.1f ms  process %4.1f ms  physics %4.1f ms  draws %4d  primitives %7d  nodes %d  x=%d" % [_second, _frames, _cost_sum / maxi(_frames, 1) * 1000.0, "on" if _track else "off", median, _over20, _over33, _worst * 1000.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT), int(_arena.player.global_position.x)])
	var ticks := Engine.get_physics_frames()
	print("      planner mean %4.2f ms  worst frame %5.2f ms  physics ticks %d this second" % [_plan_sum / maxi(_frames, 1) * 1000.0, _plan_worst * 1000.0, ticks - _ticks_at])
	_ticks_at = ticks
	_plan_sum = 0.0
	_plan_worst = 0.0
	_frames = 0
	_cost_sum = 0.0
	_sum = 0.0
	_worst = 0.0
	_times.clear()
	_over20 = 0
	_over33 = 0


## Switches off one of the things the probe can leave out, once, at the first second.
func _apply(mode_name: String) -> void:
	match mode_name:
		"nophys":
			_arena.player.set_physics_process(false)
		"hide":
			for c in _arena.get_children():
				if c is Terrain:
					c.visible = false
		"hiderock":
			for c in _arena.get_children():
				if c is Terrain:
					for d in c.get_children():
						if d is RockWorld:
							d.visible = false
		"hidequad":
			for c in _arena.get_children():
				if c is Terrain:
					for d in c.get_children():
						if d is CaveDraw:
							d.visible = false
		"freeze":
			# the AI wizards are awake but do not move: the cost of their moving is what is left out (a measurement only)
			for w: Wizard in get_tree().get_nodes_in_group("wizards"):
				if w != _arena.player:
					w.movement_enabled = false
		"nocollide":
			# the AI wizards move but touch nothing: the cost of the contacts they make is what is left out (a measurement only)
			for w: Wizard in get_tree().get_nodes_in_group("wizards"):
				if w != _arena.player:
					w.collision_mask = 0
					w.collision_layer = 0
		"norockcol":
			# the rock's collision is switched off (its picture stays): what its concave outline costs is what is left out (a measurement only)
			for c in _arena.get_children():
				if c is Terrain:
					for d in c.get_children():
						for e in d.get_children():
							if e is StaticBody2D:
								e.collision_layer = 0
		"noterraincol":
			for c in _arena.get_children():
				if c is Terrain and c.get("_solid") != null:
					c._solid.collision_layer = 0
		"nospells":
			# the spells, fires, clouds and shots still in the world stop their physics: what they cost is what is left out (a measurement only)
			for group in ["lasting", "fires", "clouds", "shots", "danger"]:
				for n in get_tree().get_nodes_in_group(group):
					n.set_physics_process(false)
		"nohud":
			_arena.hud.visible = false
		"noproc":
			_arena.set_process(false)
			_arena.player.set_process(false)
		"noai":
			# every AI wizard asleep: the cost of the brains is what is left out
			for w: Wizard in get_tree().get_nodes_in_group("wizards"):
				if w != _arena.player and w.brain != null:
					w.brain.dormant = true
		"nosprites":
			# every animated sprite stops (the rings, the trees, the pages' flames)
			for n in _all(_arena):
				if n is AnimatedSprite2D:
					n.pause()
		"noparticles":
			for n in _all(_arena):
				if n is CPUParticles2D:
					n.emitting = false
					n.visible = false
		"nolights":
			for n in _all(_arena):
				if n is PointLight2D:
					n.visible = false
		"noparallax":
			for n in _all(_arena):
				if n is Parallax2D:
					n.visible = false
					n.process_mode = Node.PROCESS_MODE_DISABLED
		"nobackdrops":
			# the biomes not in view are kept on the tree, hidden, and each still animates
			for n in _all(_arena):
				if n is Backdrop and n.modulate.a < 0.5:
					n.visible = false
					n.process_mode = Node.PROCESS_MODE_DISABLED
		"noweather":
			for n in _all(_arena):
				if n is Weather:
					n.visible = false
					n.process_mode = Node.PROCESS_MODE_DISABLED
		"noportal":
			for n in _all(_arena):
				if n is FieldPortal or n is PortalField:
					n.visible = false
					n.process_mode = Node.PROCESS_MODE_DISABLED
		"census":
			# what is in the tree: each node's class, and a script's name when it has one; [process] marks one that runs _process
			var counts := {}
			_census(_arena, counts)
			var keys := counts.keys()
			keys.sort_custom(func(a, b) -> bool: return counts[a] > counts[b])
			for k in keys.slice(0, 40):
				print("census %5d  %s" % [counts[k], k])


## Every node under `node`, the node itself first.
func _all(node: Node) -> Array:
	var out := [node]
	for child in node.get_children():
		out.append_array(_all(child))
	return out


## Counts every node under `node` by its class (and script name).
func _census(node: Node, counts: Dictionary) -> void:
	var key := node.get_class()
	var script: Script = node.get_script()
	if script != null:
		key = script.get_global_name() if script.get_global_name() != &"" else script.resource_path.get_file()
	if node.is_processing():
		key += " [process]"
	counts[key] = counts.get(key, 0) + 1
	for child in node.get_children():
		_census(child, counts)
