class_name PerfRecorder
extends Node

## Writes down how the game ran, beside the match log, for every real match the person plays (in a
## network game too, on the person's own
## machine; never on the dedicated server). One sidecar file a world, in user://perf_logs/, named
## perf_<stem>.jsonl.zst with the same stem as the
## world's match log (`MatchRecorder.stem_for`), and its `t` is the match log's clock, so a reader
## merges the two by time (tools/read_perf.py).
## It is read-only: it never changes the game, never uses Dice and never touches the physics. The
## records (each with `t` and `type`):
## head the window (size, mode, vsync), and whether the render times are measured (they are not on a
## headless run: -1)
## perf every 0.1 s of real time: frames, the frame gaps (gap_min, gap_mean, gap_max, gap_sd, ms),
## over_20, over_25, over_33 (frames over those gaps), process_ms, physics_ms, cpu_ms,
## gpu_ms (means), draws, primitives, nodes, objects, parts (each named part of the game: total ms
## and worst ms in the 0.1 s,
## as [own total, worst]: planner, goals, steering, brains, scenery, portals, liquids, terrain; each
## is its OWN time, nested parts taken out), the context, and the flags (portal opened, page read,
##             world collapsing: whether one happened in the 0.1 s)
## hitch a frame whose gap was over HITCH_MS: the frame's own times and parts, the context, and the
## last few match records (`recent`),
##             so the hitch carries what the game was doing
## lag_mark the person pressed L: the world's age; then the frames of the last LOOKBACK seconds as
## `frame` records
##   counter   the person turned the fps counter (K) on or off
## The context of every record: biome, world (the number of this world in the match), the counts of
## wizards, mobs, shots, clouds, lasting spells,
## fires and dangers alive. Spells, clouds, fires and lasting effects each run their own loop, so
## their cost is seen only through these counts.

const FOLDER := "user://perf_logs"
const SUMMARY_MS := 100.0         # real milliseconds between two `perf` records
const HITCH_MS := 25.0            # a frame over this gap writes a `hitch` record at once
const RING := 700                 # frames kept for a lag mark's lookback (at most 700 entries)
const LOOKBACK := 10.0            # seconds of frames a lag mark writes
const LAG_SPACING_MS := 2000.0    # a second L within this is ignored
const OVER := [20.0, 25.0, 33.0]  # the gaps (ms) whose share of frames the perf records count

## True where an AI tool wants a recording (the game itself records only matches someone plays).
static var force := false
## True where a run of simulated games has not asked for a recording: it must not fill the person's
## folder.
static var silent := false
## Bytes the folder is kept under: the oldest file goes first (the match log has its own budget). A
## check may lower it.
static var budget := 50 * 1024 * 1024
static var folder := FOLDER

var arena: Node
var _log: JsonLog
var _stem_path := ""
var _path := ""
var _match_log: MatchRecorder    # the match log's clock, when a match is written beside this file
var _own_clock := 0.0            # the clock when there is no match log: it counts the same way
var _last_usec := -1
# Circular buffer of RING frames: {t, gap_ms, process_ms, physics_ms, cpu_ms, gpu_ms, parts}
var _ring: Array = []
var _ring_head := 0
var _ring_count := 0
var _win := {}                   # the 0.1 s being summarized (see _reset_window)
var _counts_at := {}             # the MatchRecorder counts at the last summary, for the flags
var _lag_at := -100000.0         # real ms of the last lag mark (-100000: none)
var _headless := false
var _self_us := 0       # microseconds the recorder's own frame work took since the last summary
var _self_frames := 0   # the frames those were
var _counter_layer: CanvasLayer
var _counter: Label
var _settings_mtime := -1
var _settings_check_in := 1.0


## Called by each world as it is built (after MatchRecorder.attach, so the two share the world's
## stem). On dedicated servers, perf logging is live-toggleable by editing GameSettings.PATH.
static func attach(to_arena: Node) -> void:
	if silent and not force:
		return
	if not force and not Net.dedicated and (
		not Library.real_match() or not bool(GameSettings.get_value("record_logs"))
	):
		return
	var recorder := PerfRecorder.new()
	recorder.name = "PerfRecorder"
	recorder.arena = to_arena
	to_arena.add_child.call_deferred(recorder)


## Returns true if the settings file modification time changed since `last_mtime`.
static func settings_changed(path: String, last_mtime: int) -> bool:
	if not FileAccess.file_exists(path):
		return false
	return int(FileAccess.get_modified_time(path)) != last_mtime


## The match is over (or the person has left it): the file is closed now and packed in the
## background.
static func finish(world: Arena) -> void:
	if world.perf != null:
		world.perf._close()


func _init() -> void:
	process_priority = 1000  # the last thing each frame: the frame's time is then the whole game's
	# it goes on while the world is paused (in a network game the world goes on)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_headless = DisplayServer.get_name() == "headless"
	(arena as Arena).perf = self
	PerfTimer.active = true
	PerfTimer.reset()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	# (the counter and the figures it shows need no file: K works where the log cannot be written)
	_match_log = arena.get_node_or_null("MatchRecorder") as MatchRecorder
	_counts_at = _match_counts()
	_reset_window()
	_make_counter()
	_counter_layer.visible = GameSettings.get_value("perf_counter")
	JsonLog.pack_leftovers(folder)
	JsonLog.keep_under(folder, "perf_", budget)
	_stem_path = "%s/perf_%s" % [folder, MatchRecorder.stem_for(arena)]
	if Net.dedicated:
		_settings_mtime = (int(FileAccess.get_modified_time(GameSettings.PATH))
			if FileAccess.file_exists(GameSettings.PATH) else -1)
		if not _read_record_logs_flag():
			return
	_open_log()


func _open_log() -> void:
	_log = JsonLog.create(_stem_path)
	if _log == null:
		return
	_path = _log.path
	_write("head",
		{"window": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
		"mode": DisplayServer.window_get_mode(),
		"vsync": DisplayServer.window_get_vsync_mode(), "render_timed": not _headless,
			"world": String(arena.name), "biome": _biome()})


static func _read_record_logs_flag() -> bool:
	var cfg := ConfigFile.new()
	if not FileAccess.file_exists(GameSettings.PATH) or cfg.load(GameSettings.PATH) != OK:
		return bool(GameSettings.DEFAULTS["record_logs"])
	return bool(cfg.get_value("options", "record_logs", GameSettings.DEFAULTS["record_logs"]))


func _exit_tree() -> void:
	_close()
	PerfTimer.active = false
	if (arena as Arena).perf == self:
		(arena as Arena).perf = null


func _close() -> void:
	if not _writing():
		return
	_write("end")
	_log.close()
	_log = null


func _writing() -> bool:
	return _log != null and _log.is_open()


## True while this file is being written.
func writing() -> bool:
	return _writing()


## The world's clock: the match log's when a match is written here (the same `t`), else this file's
## own, counted the same way.
func _now() -> float:
	if _match_log != null and _match_log.writing():
		return _match_log.clock()
	return _own_clock


func _process(delta: float) -> void:
	if Net.dedicated:
		_settings_check_in -= delta
		if _settings_check_in <= 0.0:
			_settings_check_in = 1.0
			_poll_live_toggle()
	var began := Time.get_ticks_usec()
	_frame_work(delta)
	# what the recorder itself costs, read by the summary (the overhead proof)
	_self_us += Time.get_ticks_usec() - began
	_self_frames += 1


func _poll_live_toggle() -> void:
	if not settings_changed(GameSettings.PATH, _settings_mtime):
		return
	_settings_mtime = int(FileAccess.get_modified_time(GameSettings.PATH))
	var want := _read_record_logs_flag()
	if not want and _writing():
		_close()
	elif want and not _writing():
		_open_log()


func _frame_work(delta: float) -> void:
	_own_clock += delta
	var now := Time.get_ticks_usec()
	# the part times of the frame that has just gone by (the planner, the brains, ...)
	var parts := PerfTimer.take_frame()
	if _last_usec < 0:
		_last_usec = now
		return
	var gap_ms := (now - _last_usec) / 1000.0
	_last_usec = now
	var frame := {"t": snappedf(_now(), 0.01), "gap_ms": gap_ms,
		"process_ms": _monitor_ms(Performance.TIME_PROCESS),
		"physics_ms": _monitor_ms(Performance.TIME_PHYSICS_PROCESS), "cpu_ms": _render_ms(false),
			"gpu_ms": _render_ms(true), "parts": {}}
	for part in parts:
		frame["parts"][String(part)] = snappedf(int(parts[part]) / 1000.0, 0.01)
	if _ring.size() < RING:
		_ring.resize(RING)
	_ring[_ring_head] = frame
	_ring_head = (_ring_head + 1) % RING
	_ring_count = mini(_ring_count + 1, RING)
	_add_to_window(frame)
	if _writing() and gap_ms > HITCH_MS:
		var hitch := _frame_fields(frame)
		hitch["context"] = _context()
		hitch["recent"] = _recent()
		_write("hitch", hitch)
	if _win["ms"] >= SUMMARY_MS:
		if _writing():
			_summarize()
		_reset_window()
		_show_counter()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var box = arena.get("ritual") if arena != null else null
	if box != null and box.visible:  # the chant box has the keys while it is open
		return
	if event.physical_keycode == KEY_L:
		get_viewport().set_input_as_handled()
		_lag_mark()
	elif event.physical_keycode == KEY_K:
		get_viewport().set_input_as_handled()
		_toggle_counter()


## Marks a lag: the last LOOKBACK seconds of frames are written, and the person sees one word (a key
## with no reply looks broken).
func _lag_mark() -> void:
	if not _writing():
		return
	var real := Time.get_ticks_msec()
	if real - _lag_at < LAG_SPACING_MS:
		return
	_lag_at = real
	var now := _now()
	_write("lag_mark", {"world_age": snappedf(now, 0.01)})
	var start := (_ring_head - _ring_count + RING) % RING
	for i in _ring_count:
		var frame: Dictionary = _ring[(start + i) % RING]
		if frame["t"] >= now - LOOKBACK:
			_write("frame", _frame_fields(frame))
	var player = arena.get("player") if arena != null else null
	if is_instance_valid(player) and arena is Node2D:
		FloatText.spawn(arena, (player as Node2D).global_position + Vector2(0, -40), "Lag marked",
			Color(1.0, 0.9, 0.55))


func _toggle_counter() -> void:
	var on := not bool(GameSettings.get_value("perf_counter"))
	GameSettings.set_value("perf_counter", on)
	_counter_layer.visible = on
	_write("counter", {"on": on})


func _make_counter() -> void:
	_counter_layer = CanvasLayer.new()
	_counter_layer.layer = 100
	add_child(_counter_layer)
	_counter = Label.new()
	_counter.position = Vector2(8, 8)
	_counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_counter.add_theme_font_size_override("font_size", 14)
	_counter.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.8))
	_counter.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	_counter.add_theme_constant_override("outline_size", 3)
	_counter_layer.add_child(_counter)


## The fps and the worst frame of the last second, for the counter: "60  worst 19 ms".
func _show_counter() -> void:
	if not _counter_layer.visible:
		return
	var now := _now()
	var frames := 0
	var worst := 0.0
	var start := (_ring_head - _ring_count + RING) % RING
	for i in _ring_count:
		var frame: Dictionary = _ring[(start + i) % RING]
		if frame["t"] >= now - 1.0:
			frames += 1
			worst = maxf(worst, float(frame["gap_ms"]))
	_counter.text = "%d  worst %d ms" % [frames, roundi(worst)]


func _monitor_ms(monitor: int) -> float:
	return snappedf(Performance.get_monitor(monitor) * 1000.0, 0.01)


## The render time of the last frame, in ms (cpu or gpu). -1 where it is not measured (a headless
## run).
func _render_ms(gpu: bool) -> float:
	if _headless:
		return -1.0
	var viewport := get_viewport().get_viewport_rid()
	var ms := (RenderingServer.viewport_get_measured_render_time_gpu(viewport) if gpu
			else RenderingServer.viewport_get_measured_render_time_cpu(viewport))
	return snappedf(ms, 0.01)


func _reset_window() -> void:
	_win = {"ms": 0.0, "frames": 0, "gap_sum": 0.0, "gap_sq": 0.0, "gap_min": INF, "gap_max": 0.0,
		"process": 0.0, "physics": 0.0,
		"cpu": 0.0, "gpu": 0.0, "cpu_n": 0, "gpu_n": 0, "parts": {}, "over": [0, 0, 0]}


func _add_to_window(frame: Dictionary) -> void:
	var gap: float = frame["gap_ms"]
	_win["ms"] += gap
	_win["frames"] += 1
	_win["gap_sum"] += gap
	_win["gap_sq"] += gap * gap
	_win["gap_min"] = minf(_win["gap_min"], gap)
	_win["gap_max"] = maxf(_win["gap_max"], gap)
	# how many frames went over 20, 25 and 33 ms: the reader gives the share of each
	for k in OVER.size():
		if gap > OVER[k]:
			_win["over"][k] += 1
	_win["process"] += float(frame["process_ms"])
	_win["physics"] += float(frame["physics_ms"])
	if float(frame["cpu_ms"]) >= 0.0:
		_win["cpu"] += float(frame["cpu_ms"])
		_win["cpu_n"] += 1
	if float(frame["gpu_ms"]) >= 0.0:
		_win["gpu"] += float(frame["gpu_ms"])
		_win["gpu_n"] += 1
	for part in frame["parts"]:
		var seen: Array = _win["parts"].get(part, [0.0, 0.0])
		var ms: float = frame["parts"][part]
		_win["parts"][part] = [seen[0] + ms, maxf(seen[1], ms)]


## Writes the 0.1 s summary: the frame pacing, the render and the parts, with the context and what
## happened.
func _summarize() -> void:
	var n := maxi(int(_win["frames"]), 1)
	var mean: float = _win["gap_sum"] / n
	var sd := sqrt(maxf(_win["gap_sq"] / n - mean * mean, 0.0))
	var counts := _match_counts()
	var flags := {}
	for kind in ["portal", "page"]:
		# whether one happened in this 0.1 s
		flags[kind] = int(counts.get(kind, 0)) > int(_counts_at.get(kind, 0))
	var collapsing := _collapsing()
	var parts := {}
	for part in _win["parts"]:
		parts[part] = [snappedf(_win["parts"][part][0], 0.01), snappedf(_win["parts"][part][1], 0.01)]
	_write("perf",
		{"frames": int(_win["frames"]), "gap_min": snappedf(_win["gap_min"], 0.01),
		"gap_mean": snappedf(mean, 0.01),
		"gap_max": snappedf(_win["gap_max"], 0.01), "gap_sd": snappedf(sd, 0.01),
		"process_ms": snappedf(_win["process"] / n, 0.01),
			"physics_ms": snappedf(_win["physics"] / n, 0.01),
		"cpu_ms": snappedf(_win["cpu"] / _win["cpu_n"], 0.01) if _win["cpu_n"] > 0 else -1.0,
		"gpu_ms": snappedf(_win["gpu"] / _win["gpu_n"], 0.01) if _win["gpu_n"] > 0 else -1.0,
		"bodies": Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS),
			"pairs": Performance.get_monitor(Performance.PHYSICS_2D_COLLISION_PAIRS),
			"islands": Performance.get_monitor(Performance.PHYSICS_2D_ISLAND_COUNT),
			"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			"objects": Performance.get_monitor(Performance.OBJECT_COUNT),
		"self_ms": snappedf(_self_us / 1000.0 / maxi(_self_frames, 1), 0.001), "over_20": _win["over"][0],
			"over_25": _win["over"][1], "over_33": _win["over"][2], "parts": parts, "context": _context(),
			"portal_opened": flags["portal"], "page_read": flags["page"], "collapsing": collapsing})
	_counts_at = counts
	_self_us = 0
	_self_frames = 0


## The context of a record: where the match is and how much is alive.
func _context() -> Dictionary:
	# (the stage, not the worlds the person's stats have counted: a world is counted only once built)
	return {"biome": _biome(), "world": (arena as Arena).state.stage + 1,
		"age": snappedf(_now(), 0.01),
		"wizards": arena.get_tree().get_node_count_in_group("wizards"),
			"mobs": arena.get_tree().get_node_count_in_group("mobs"),
		"shots": arena.get_tree().get_node_count_in_group("shots"),
			"clouds": arena.get_tree().get_node_count_in_group("clouds"),
		"lasting": arena.get_tree().get_node_count_in_group("lasting"),
			"fires": arena.get_tree().get_node_count_in_group("fires"),
		"danger": arena.get_tree().get_node_count_in_group("danger")}


func _biome() -> String:
	return str(arena.get("grade_biome")) if arena != null else ""


func _collapsing() -> bool:
	var stages = arena.get("stages") if arena != null else null
	return stages != null and stages.collapsing()


## What the match log of this world has just written (nothing when there is none).
func _recent() -> Array:
	return _match_log.recent.duplicate(true) if _match_log != null else []


func _match_counts() -> Dictionary:
	return _match_log.counts.duplicate() if _match_log != null else {}


func _frame_fields(frame: Dictionary) -> Dictionary:
	return {"t": frame["t"], "gap_ms": snappedf(frame["gap_ms"], 0.01),
		"process_ms": frame["process_ms"], "physics_ms": frame["physics_ms"],
		"cpu_ms": frame["cpu_ms"], "gpu_ms": frame["gpu_ms"], "parts": frame["parts"]}


func _write(type: String, fields := {}) -> void:
	if _log != null:
		_log.write(_now(), type, fields)
