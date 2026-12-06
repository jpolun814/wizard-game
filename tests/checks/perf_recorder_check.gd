extends Node

## The performance recorder (PerfRecorder) writes a world's sidecar file: a head, a perf record about every 0.1 s, one hitch record for a frame over
## 25 ms that carries the time of the part that caused it, a lag mark with the 10 s before it (L), the fps counter (K), the budget that removes the
## oldest file, and a file name with the same stem as the world's match log.

const FOLDER := "user://perf_check_logs"
const FIELDS := ["frames", "gap_min", "gap_mean", "gap_max", "gap_sd", "over_20", "over_25", "over_33", "process_ms", "physics_ms", "cpu_ms",
	"gpu_ms", "draws", "primitives", "nodes", "objects", "parts", "context", "portal_opened", "page_read", "collapsing"]


var state := MatchState.new()  # the match this plays: handed to the world before it is added


func _ready() -> void:
	var problems := []
	DirAccess.make_dir_recursive_absolute(FOLDER)
	# an old file, then a newer one, and a budget that only the old one goes over: the oldest must be the one removed
	_fake(FOLDER + "/perf_0000_old.jsonl", 1500)
	OS.delay_msec(1100)  # file times are kept to the second
	_fake(FOLDER + "/perf_0001_newer.jsonl", 1500)
	PerfRecorder.budget = 2000
	PerfRecorder.folder = FOLDER
	PerfRecorder.force = true
	MatchRecorder.force = true
	MatchRecorder.folder = FOLDER
	Dice.reset(5)
	state.next_seed = 5
	var world: Node = load("res://scenes/world.tscn").instantiate()
	world.state = state
	add_child(world)
	var recorder: PerfRecorder = null
	for i in 30:
		await get_tree().process_frame
		recorder = world.get_node_or_null("PerfRecorder") as PerfRecorder
		if recorder != null:
			break
	if recorder == null or not recorder.writing():
		problems.append("no performance recorder is writing")
	else:
		if FileAccess.file_exists(FOLDER + "/perf_0000_old.jsonl"):
			problems.append("the budget kept the oldest file")
		if not FileAccess.file_exists(FOLDER + "/perf_0001_newer.jsonl"):
			problems.append("the budget removed the newer file")
		await get_tree().create_timer(1.5).timeout  # real seconds: about fifteen summaries
		for i in 120:
			await get_tree().process_frame
		# one hitch: a timed part (the planner's name) that takes 60 ms in one frame
		PerfTimer.begin(&"planner")
		OS.delay_msec(60)
		PerfTimer.end(&"planner")
		await get_tree().process_frame
		await get_tree().process_frame
		# L: a lag mark (the key goes to the game as a person's key would)
		_press(KEY_L)
		await get_tree().process_frame
		await get_tree().process_frame
		_press(KEY_L)  # a second L within two seconds is ignored
		await get_tree().process_frame
		# K: the counter goes on, then off again (the setting is put back)
		var before := bool(GameSettings.get_value("perf_counter"))
		_press(KEY_K)
		await get_tree().process_frame
		if bool(GameSettings.get_value("perf_counter")) == before:
			problems.append("K did not change the fps counter")
		_press(KEY_K)
		await get_tree().process_frame
		await get_tree().create_timer(0.3).timeout
	var stem_path := recorder.log_path() if recorder != null else ""
	MatchRecorder.finish(world)
	if recorder != null:
		PerfRecorder.finish(world)
	JsonLog.wait()
	if stem_path != "":
		var packed := stem_path.trim_suffix(JsonLog.PLAIN) + JsonLog.PACKED
		var perf_name := packed.get_file().trim_suffix(JsonLog.PACKED)  # perf_<stamp>_w<n>
		var match_packed := "%s/match_%s%s" % [FOLDER, perf_name.trim_prefix("perf_"), JsonLog.PACKED]
		if not FileAccess.file_exists(match_packed):
			problems.append("no match log with the same stem (%s)" % match_packed)
		var by_type := {}
		for record: Dictionary in JsonLog.read(packed):
			by_type.get_or_add(record["type"], []).append(record)
		for type in ["head", "perf", "hitch", "lag_mark", "frame", "counter", "end"]:
			if not by_type.has(type):
				problems.append("no %s record" % type)
		if by_type.has("perf"):
			if by_type["perf"].size() < 8:
				problems.append("only %d perf records in about 1.5 s" % by_type["perf"].size())
			var first: Dictionary = by_type["perf"][0]
			for field in FIELDS:
				if not first.has(field):
					problems.append("a perf record has no %s" % field)
			if by_type.has("head") and not by_type["head"][0]["render_timed"] and float(first["cpu_ms"]) != -1.0:
				problems.append("headless: the cpu time should be -1")
		if by_type.has("hitch"):
			# the world's own stalls (real time, the brains, the first frames) can add hitch records of their own, so the check counts the one
			# that this check made: the frame with the planner's 60 ms
			var big: Array = by_type["hitch"].filter(func(r: Dictionary) -> bool: return float(r["parts"].get("planner", 0.0)) >= 50.0)
			if big.size() != 1:
				problems.append("%d hitch records carry the 60 ms planner frame (want one)" % big.size())
			elif float(big[0]["gap_ms"]) < 55.0:
				problems.append("the planner hitch shows a gap of only %s ms" % big[0]["gap_ms"])
			print("hitch records: %d in all, the 60 ms one: %s" % [by_type["hitch"].size(), big.size()])
			for h: Dictionary in by_type["hitch"]:
				print("  hitch t=%s gap=%s parts=%s recent=%s" % [h["t"], h["gap_ms"], h["parts"], h["recent"]])
		if by_type.has("lag_mark") and by_type.has("frame"):
			var mark: Dictionary = by_type["lag_mark"][0]
			var lookback: Array = by_type["frame"].filter(func(r: Dictionary) -> bool: return float(r["t"]) >= float(mark["world_age"]) - 10.0)
			if lookback.size() < 10:
				problems.append("the lag mark wrote %d frames (want the 10 s before it)" % lookback.size())
			if by_type["lag_mark"].size() != 1:
				problems.append("%d lag marks (want one: the second L came within 2 s)" % by_type["lag_mark"].size())
		DirAccess.remove_absolute(packed)
	DirAccess.remove_absolute(FOLDER + "/perf_0001_newer.jsonl")
	GameSettings.set_value("perf_counter", false)
	print("PASS the performance recorder writes its file, the hitch, the lag mark, the counter, the budget and the stem" if problems.is_empty()
		else "FAIL performance recorder: " + "; ".join(problems))
	CheckEnd.quit(self)


func _press(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	ev.keycode = keycode
	ev.pressed = true
	Input.parse_input_event(ev)


static func _fake(path: String, size: int) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	var bytes := PackedByteArray()
	bytes.resize(size)
	bytes.fill(120)
	f.store_buffer(bytes)
	f.close()
