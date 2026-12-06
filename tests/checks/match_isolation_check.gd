extends Check
## Two matches of different seeds, in one process, must not touch each other: whatever one match holds (its state, the shape of its ground, its
## graph, its stats) lives on the match, so a world made after another, or while another is standing, comes out exactly as it does alone.
## First each world is made alone and written down; then the two are made one after the other, and then with the first still standing.
## What is written down is read off each world itself (never through a group, which the whole tree shares).
##
##     godot --headless --path . tests/checks/match_isolation_check.tscn
## It prints PASS or FAIL for each check and exits with code 1 if any failed.

const SEEDS := [13, 1]  # an underground maze, and an open world: their sizes, graphs and floors differ in every figure written down


func _ready() -> void:
	var alone := {}
	for seed_value: int in SEEDS:
		var world := await _make(seed_value)
		alone[seed_value] = _written(world)
		await _remove(world)
	_verdict(alone[SEEDS[0]] != alone[SEEDS[1]], "the two seeds are two different worlds (%s, %s)" % [alone[SEEDS[0]]["biome"], alone[SEEDS[1]]["biome"]])
	for seed_value: int in SEEDS:  # one after the other
		var world := await _make(seed_value)
		_same(alone[seed_value], _written(world), "seed %d, after the other" % seed_value)
		await _remove(world)
	var first := await _make(SEEDS[0])  # and with the first still standing (stopped where it is, so that only the second can change it)
	var first_then := _written(first)
	first.process_mode = Node.PROCESS_MODE_DISABLED
	var second := await _make(SEEDS[1])
	_same(alone[SEEDS[1]], _written(second), "seed %d, with seed %d standing" % [SEEDS[1], SEEDS[0]])
	_same(first_then, _written(first), "seed %d, after seed %d was made beside it" % [SEEDS[0], SEEDS[1]])
	_verdict(first.state != second.state and first.gen != second.gen and first.state.stats != second.state.stats, "the two matches hold nothing between them")
	print("matches keep to themselves" if _failures == 0 else "%d FAILED" % _failures)
	CheckEnd.quit(self, 1 if _failures > 0 else 0)


## A world of this seed, in a match of its own, a few frames old.
func _make(seed_value: int) -> World:
	var held := MatchState.new()
	held.random_start = false
	held.arrive_by_portal = false
	held.next_seed = seed_value
	var world: World = load("res://scenes/world.tscn").instantiate()
	world.state = held
	add_child(world)
	for k in 3:
		await get_tree().process_frame
	return world


func _remove(world: World) -> void:
	world.queue_free()
	await get_tree().process_frame


## What a world is, in figures, read off the world and what it holds.
func _written(world: World) -> Dictionary:
	var pages := 0
	for child in world.get_children():
		if child is PagePickup:
			pages += 1
	return {
		"seed": world.state.seed_base, "stage": world.state.stage, "biome": world.state.current_biome(), "level": world.state.current_level(),
		"size": world.gen.world_size, "right wall": world.gen.right_wall, "sky": world.gen.sky_xl, "spans": world.gen.biome_spans.size(),
		"graph size": world.graph.size, "maze": world.graph.maze, "rooms": world.graph.rooms.size(), "links": world.graph.links.size(),
		"pages": pages, "worlds entered": world.state.stats.world_starts.size(), "seats": world.seats.size(),
	}


func _same(wanted: Dictionary, got: Dictionary, label: String) -> void:
	for key: String in wanted:
		_verdict(wanted[key] == got[key], "%s: %s is as it is alone (%s, then %s)" % [label, key, str(wanted[key]), str(got[key])])
