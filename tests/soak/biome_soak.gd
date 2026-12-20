extends Node

const WORLD_SCENE := "res://scenes/world.tscn"

var _host: MatchHost
var _biomes: Array[String] = []
var _seed := 1
var _seconds := 9.0
var _players := 4
var _width := 0.45
var _collapse_last := false
var _brawl := false
var _failed := false


func _ready() -> void:
	MatchRecorder.silent = true
	_parse_args()
	Dice.reset(_seed)
	_host = MatchHost.new()
	add_child(_host)
	_run.call_deferred()


func _parse_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("biomes="):
			for part: String in arg.substr(7).split(",", false):
				_biomes.append(part)
		elif arg.begins_with("seed="):
			_seed = int(arg.substr(5))
		elif arg.begins_with("seconds="):
			_seconds = float(arg.substr(8))
		elif arg.begins_with("players="):
			_players = clampi(int(arg.substr(8)), 2, 8)
		elif arg.begins_with("width="):
			_width = float(arg.substr(6))
		elif arg.begins_with("collapse_last="):
			_collapse_last = arg.substr(14) == "1"
		elif arg.begins_with("brawl="):
			_brawl = arg.substr(6) == "1"
	if _biomes.is_empty():
		_biomes.assign(SurfaceGen.BIOMES)


func _run() -> void:
	var tree := get_tree()
	for idx in _biomes.size():
		var biome := _biomes[idx]
		var state := _host.state
		state.hurry = 1.0
		state.pending = false
		state.arrive_by_portal = false
		state.random_start = false
		state.width_scale = _width
		state.first_biome = biome
		state.next_seed = _seed + idx
		_host.go(WORLD_SCENE)
		var world := await _wait_for_world(tree)
		if world == null:
			_fail("biome %s: world failed to load" % biome)
			break
		if world.state.current_biome() != biome:
			_fail("requested biome %s but loaded %s" % [biome, world.state.current_biome()])
			break
		_setup_bots(world)
		var start_casts := _total_casts(world)
		var ticks := int(_seconds * 60.0)
		for tick in ticks:
			await tree.physics_frame
			if not is_instance_valid(world):
				break
			if tick % 30 == 0 and not _check_world(world, biome, tick):
				break
		if _failed:
			break
		var casts := _total_casts(world) - start_casts
		var nodes := tree.get_node_count()
		if _collapse_last and idx == _biomes.size() - 1 and is_instance_valid(world):
			var before_time := world.stage_time
			state.hurry = 0.05
			await tree.physics_frame
			await tree.physics_frame
			if world.stage_time < before_time:
				_fail("biome %s: stage_time went backwards" % biome)
				break
		print("SOAK_BIOME OK %s ticks=%d casts=%d nodes=%d" % [biome, ticks, casts, nodes])
	if not _failed and _brawl:
		await _run_brawl(tree)
	if _failed:
		tree.quit(1)
		return
	print("SOAK PASS")
	tree.quit(0)


func _run_brawl(tree: SceneTree) -> void:
	var state := _host.state
	state.hurry = 1.0
	state.pending = false
	state.arrive_by_portal = false
	state.random_start = false
	state.width_scale = _width
	state.first_biome = "graveyard"
	state.next_seed = _seed + 99
	_host.go(WORLD_SCENE)
	var world := await _wait_for_world(tree)
	if world == null:
		_fail("brawl: world failed to load")
		return
	_setup_bots(world)
	var base := world.player.global_position
	for k in mini(_players, world.seats.size()):
		var w: Wizard = world.seats[k]
		if w == null or not is_instance_valid(w):
			continue
		w.global_position = world.ground_below(base + Vector2(float(k) * 90.0 - 135.0, -200.0))
		w.velocity = Vector2.ZERO
		w.eyes.snap()
		w.ledger = Ledger.of(["Ignite", "Frostbolt", "Push", "Barrier"])
		w.infinite_time = 0.0
		w.stamina = Wizard.MAX_STAMINA
		w.max_stamina = Wizard.MAX_STAMINA
	var start_casts := _total_casts(world)
	var ticks := 600
	for tick in ticks:
		await tree.physics_frame
		if not is_instance_valid(world):
			break
		if tick % 30 == 0 and not _check_world(world, "brawl", tick):
			return
	var casts := _total_casts(world) - start_casts
	if casts <= 0:
		var info := []
		for k in mini(_players, world.seats.size()):
			var w: Wizard = world.seats[k]
			if w != null and is_instance_valid(w):
				info.append("s%d(dead=%s,pos=%s,hp=%.0f,cm=%d)" % [
					k, w.dead, w.global_position, w.max_stamina, w.casts_made
				])
		_fail("brawl: expected AI casts > 0; " + " ".join(info))
		return
	print("SOAK_BRAWL OK ticks=%d casts=%d nodes=%d" % [ticks, casts, tree.get_node_count()])


func _total_casts(world: World) -> int:
	if not is_instance_valid(world):
		return 0
	var total := 0
	for w: Wizard in world.seats:
		if w != null and is_instance_valid(w):
			total += w.casts_made
	return total


func _wait_for_world(tree: SceneTree) -> World:
	for _i in 30:
		await tree.process_frame
		if _host.current is World:
			var world: World = _host.current
			await tree.physics_frame
			await tree.physics_frame
			return world
	return null


func _setup_bots(world: World) -> void:
	world.seat_work.give_player_to_a_brain()
	for k in world.seats.size():
		var w: Wizard = world.seats[k]
		if w == null or not is_instance_valid(w):
			continue
		if k >= _players:
			w.dead = true
			w.set_physics_process(false)
			w.global_position = Vector2(-9000.0, -9000.0)
		elif w.brain is WizardBrain:
			w.brain.set_level(BrainLevel.LEVELS)


func _check_world(world: World, biome: String, tick: int) -> bool:
	var max_x := float(world.gen.world_size.x * ArenaGen.TILE) + 512.0
	var max_y := float(world.gen.world_size.y * ArenaGen.TILE) + 1024.0
	for k in mini(_players, world.seats.size()):
		var w: Wizard = world.seats[k]
		if w == null or not is_instance_valid(w) or w.dead:
			continue
		if not w.global_position.is_finite() or not w.velocity.is_finite():
			_fail("biome %s tick %d seat %d: non-finite pos/vel" % [biome, tick, k])
			return false
		if not is_finite(w.stamina) or not is_finite(w.max_stamina):
			_fail("biome %s tick %d seat %d: non-finite stamina" % [biome, tick, k])
			return false
		if (w.global_position.x < -512.0 or w.global_position.x > max_x
				or w.global_position.y < -1024.0 or w.global_position.y > max_y):
			_fail("biome %s tick %d seat %d: OOB %s" % [biome, tick, k, w.global_position])
			return false
	var nodes := world.get_tree().get_node_count()
	if nodes > 4000:
		_fail("biome %s tick %d: node leak (%d nodes)" % [biome, tick, nodes])
		return false
	return true


func _fail(msg: String) -> void:
	_failed = true
	push_error("SOAK FAIL: " + msg)
	print("SOAK FAIL: " + msg)
