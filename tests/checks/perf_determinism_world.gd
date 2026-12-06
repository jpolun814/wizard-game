extends Node

## One seeded world, played for the frames of perf_determinism_check, in a process of its own; it prints one line: DIGEST <digest>.
## The argument track=1 attaches the performance recorder, track=0 does not (the same world otherwise).

const FRAMES := 600


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	var track := "track=1" in OS.get_cmdline_user_args()
	PerfRecorder.folder = "user://perf_determinism_logs"
	MatchRecorder.silent = true  # a match log is not the point: only the performance recorder's effect is
	PerfRecorder.silent = not track
	PerfRecorder.force = track
	Dice.reset(5)
	state.next_seed = 5
	var world: Node = load("res://scenes/world.tscn").instantiate()
	world.state = state
	add_child(world)
	await get_tree().process_frame
	await get_tree().process_frame
	for i in FRAMES:
		await get_tree().physics_frame
	var rows := []
	for w: Wizard in get_tree().get_nodes_in_group("wizards"):
		rows.append([String(w.name), snappedf(w.global_position.x, 0.001), snappedf(w.global_position.y, 0.001), snappedf(w.velocity.x, 0.001),
			snappedf(w.velocity.y, 0.001), snappedf(w.stamina, 0.001)])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return String(a[0]) < String(b[0]))
	var digest := JSON.stringify([rows, world.state.dice.of(["perf_probe"]).state])
	print("DIGEST %s" % digest.md5_text())
	CheckEnd.quit(self)
