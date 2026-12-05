extends Node

## Places one long Bramble stretch on the ground ahead of the player's wizard in a world, then prints the frame times each
## second, as perf.gd does. The AI wizards are awake unless mode=noai.
##   godot --path . tests/tools/bramble_probe.tscn -- seed=11 biome=jungle length=640 mode=noai
## length=0 places none, so the same run can be compared with and without the thicket.

var _arena: Node
var _t := 0.0
var _length := 0.0
var _count := 1  # how many thickets, each _length long, side by side
var _no_ai := false
var _frames := 0
var _over20 := 0
var _over33 := 0
var _worst := 0.0
var _sum := 0.0
var _second := 0
var _placed := false


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("seed="):
			state.next_seed = int(arg.split("=")[1])
		if arg.begins_with("biome="):
			state.first_biome = arg.split("=")[1]
		if arg.begins_with("length="):
			_length = float(arg.split("=")[1])
		if arg.begins_with("count="):
			_count = int(arg.split("=")[1])
		if arg == "mode=noai":
			_no_ai = true
	_arena = load("res://scenes/world.tscn").instantiate()
	_arena.state = state
	add_child(_arena)


func _process(delta: float) -> void:
	_t += delta
	_frames += 1
	_sum += delta
	_worst = maxf(_worst, delta)
	if delta > 0.020:
		_over20 += 1
	if delta > 0.033:
		_over33 += 1
	if _t > 2.0 and not _placed:
		_placed = true
		var player: Wizard = _arena.player
		if _no_ai:
			for w: Wizard in get_tree().get_nodes_in_group("wizards"):
				if w != player and w.brain != null:
					w.brain.dormant = true
		if _length > 0.0:
			for k in _count:
				var x := player.global_position.x + 120.0 + k * (_length + 40.0)
				var y := player.global_position.y
				var bramble := Bramble.new()
				bramble.line = PackedVector2Array([Vector2(x, y), Vector2(x + _length, y)])
				bramble.burn_seconds = 60.0
				_arena.add_child(bramble)
			print("brambles placed: %d of %.0f px" % [_count, _length])
	if _t > 14.0:
		get_tree().quit()
	if _sum >= 1.0:
		_second += 1
		print("t=%2d  %3d fps  worst %5.1f ms  over20 %2d  over33 %2d  process %4.1f ms  physics %5.1f ms  nodes %d" % [_second, _frames, _worst * 1000.0, _over20, _over33, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
		_frames = 0
		_sum = 0.0
		_worst = 0.0
		_over20 = 0
		_over33 = 0
