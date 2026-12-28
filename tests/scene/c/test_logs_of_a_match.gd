extends GutTest

## What a match writes into its logs, on the game's own path: each world is built under the loading
## screen, and the match goes on by a collapse.

const LAB_SCENE := "res://scenes/lab.tscn"
const MATCH_FOLDER := "user://test_match_logs"
const PERF_FOLDER := "user://test_perf_logs"

var _was := []


func before_each() -> void:
	_was = [MatchRecorder.silent, MatchRecorder.force, MatchRecorder.folder, PerfRecorder.silent,
		PerfRecorder.force, PerfRecorder.folder]
	MatchRecorder.force = true
	MatchRecorder.folder = MATCH_FOLDER
	PerfRecorder.force = true
	PerfRecorder.folder = PERF_FOLDER


func after_each() -> void:
	MatchRecorder.silent = _was[0]
	MatchRecorder.force = _was[1]
	MatchRecorder.folder = _was[2]
	PerfRecorder.silent = _was[3]
	PerfRecorder.force = _was[4]
	PerfRecorder.folder = _was[5]
	JsonLog.wait()
	for folder: String in [MATCH_FOLDER, PERF_FOLDER]:
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute("%s/%s" % [folder, file])


func test_a_match_keeps_one_stamp_and_counts_its_worlds() -> void:
	var host := _host()
	var first := await _world(host, null)
	var one := _stem(first)
	first.stages.collapse()
	var second := await _world(host, first)
	assert_eq(_stem(second), one.replace("_w1", "_w2"), "the next world of the same match")
	# a new match in the same session, with the last one's counts still on the host
	host.state.pending = false
	host.state.next_seed = 12
	host.go(Loading.SCREEN)
	var third := await _world(host, second)
	assert_ne(_stem(third).get_slice("_w", 0), one.get_slice("_w", 0), "a stamp of its own")
	assert_true(_stem(third).ends_with("_w1"), _stem(third))
	# a room the host goes into is no world of the match
	var stamp := host.state.record_stamp
	host.go(LAB_SCENE)
	await wait_physics_frames(4)
	var room := host.current as Arena
	assert_ne(_stem(room).get_slice("_w", 0), stamp, "a room's own")
	assert_eq([host.state.record_stamp, host.state.record_world], [stamp, 1], "the match's as it was")
	remove_child(host)
	host.free()


func test_a_worlds_logs_know_their_biome_from_the_first_line() -> void:
	var host := _host()
	var world := await _world(host, null)
	var biome := host.state.current_biome()
	var heads := [_records(world.recorder._log, "head")[0], _records(world.perf._log, "head")[0]]
	assert_eq([heads[0]["biome"], heads[1]["biome"]], [biome, biome])
	await wait_seconds(0.5)
	var seen := {}
	for window: Dictionary in _records(world.perf._log, "perf"):
		seen["%s %d" % [window["context"]["biome"], int(window["context"]["world"])]] = true
	assert_eq(seen.keys(), ["%s 1" % biome], "every window of the first world")
	remove_child(host)
	host.free()


func test_what_is_recent_is_of_this_world_and_no_heal_crowds_it_out() -> void:
	var host := _host()
	var first := await _world(host, null)
	MatchRecorder.event(first.player, "douse")
	assert_has(_recent_types(first), "douse")
	first.stages.collapse()
	var second := await _world(host, first)
	assert_does_not_have(_recent_types(second), "douse", "from the world before")
	second.player.max_stamina = 50.0
	MatchRecorder.event(second.player, "dig")
	for _tick in 4:
		second.player.heal(1.0)
	assert_has(_recent_types(second), "dig", "pushed out by a heal's ticks")
	assert_does_not_have(_recent_types(second), "heal")
	assert_eq(_records(second.recorder._log, "heal").size(), 4, "each is still in the match log")
	remove_child(host)
	host.free()


func _recent_types(world: World) -> Array:
	return world.perf._recent().map(func(entry: Dictionary) -> String: return entry["type"])


## The records of one type in a log still being written.
func _records(log: JsonLog, type: String) -> Array:
	log.flush()
	var out := []
	for line in FileAccess.get_file_as_string(log.path).split("\n", false):
		var record: Dictionary = JSON.parse_string(line)
		if record["type"] == type:
			out.append(record)
	return out


func _stem(world: Arena) -> String:
	return String(world.get_meta("log_stem", ""))


func _host() -> MatchHost:
	Dice.reset(5)
	var host := MatchHost.new()
	add_child(host)
	host.state.arrive_by_portal = false
	host.state.random_start = false
	host.state.width_scale = 0.35
	host.state.next_seed = 11
	host.go(Loading.SCREEN)
	return host


## The world being built, once it stands and is being recorded, with its AI wizards idle.
func _world(host: MatchHost, previous: World) -> World:
	var until := Time.get_ticks_msec() + 120000
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		var world := host.current as World
		if world != null and world != previous and world.building.done and world.recorder != null \
				and world.perf != null:
			for rival: Wizard in world.rivals:
				if is_instance_valid(rival) and rival.brain != null:
					rival.brain.dormant = true
			await wait_physics_frames(4)
			return world
	fail_test("no world was built")
	return null
