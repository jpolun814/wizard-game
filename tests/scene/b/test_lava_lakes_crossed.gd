extends GutTest

## A lava lake is a way, not a wall: an AI wizard walking its map's way gets across every one by
## its islands, the widest and the narrowest, without touching the lava (#417). The brain is left
## dormant: what is tested is the map and the legs that follow it, not what it chooses to go for.
## And the narrowest still has to be jumped: walking goes into the lava. (Asked of the lava itself,
## not of the stamina: a pool burns on its own half-second tick, which a quick dip can miss.)

var _host: MatchHost


func after_each() -> void:
	remove_child(_host)
	_host.free()


func test_the_ai_crosses_the_lakes_at_560() -> void:
	await _cross_all(560)


func test_the_ai_crosses_the_lakes_at_340() -> void:
	await _cross_all(340)


func test_the_narrowest_lake_cannot_be_walked() -> void:
	var world := await _world(340, _seed_with(340, -1))
	var lake := _lake_of(world, -1)
	assert_eq(lake["b"] - lake["a"] + 1, 5 * SurfaceGen.LAKE_CHANNELS.x + 3, "the narrowest")
	var wizard := _alone(world)
	await _stand_at(wizard, lake["a"] - 2, lake["surface"])
	var dipped := false
	for _k in 240:
		wizard.pad.walk = 1.0
		await get_tree().physics_frame
		dipped = dipped or _in_lava(wizard)
	assert_true(dipped, "walked into the lava")


## Whether a lava pool has this wizard, as the pool itself judges it.
func _in_lava(wizard: Wizard) -> bool:
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		if pond.molten() and pond.overlaps_body(wizard) and pond.holds(wizard):
			return true
	return false


## The seed, of the first few hundred, whose ashlands of this width have the widest lake (way 1) or
## the narrowest (way -1).
func _seed_with(width: int, way: int) -> int:
	var best := 0
	var most := -1000
	for seed_value in 300:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for pond: Dictionary in SurfaceGen.build(width, "ashlands", rng)["ponds"]:
			var size: int = (pond["b"] - pond["a"] + 1) * way
			if size > most:
				most = size
				best = seed_value
	return best


func _world(width: int, seed_value: int) -> World:
	_host = TestWorlds.host(self)
	_host.state.width_scale = float(width) / MatchState.STAGES[0]["width"]
	_host.state.next_seed = seed_value
	_host.state.first_biome = "ashlands"
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	assert_eq(world.graph.size.x, width)
	# the lakes at rest: no pages or creatures, and nothing that leaps out of the lava
	for node: Node in get_tree().get_nodes_in_group("pages") + get_tree().get_nodes_in_group("mobs"):
		node.free()
	for node: Node in world.find_children("*", "", true, false).filter(
			func(child: Node) -> bool: return child is Eruption or child is LavaSurge):
		node.free()
	for pond: Pond in get_tree().get_nodes_in_group("ponds"):
		pond.ensure_grid()
	return world


func _lake_of(world: World, way: int) -> Dictionary:
	var out: Dictionary = world.graph.surface["ponds"][0]
	for pond: Dictionary in world.graph.surface["ponds"]:
		if (pond["b"] - pond["a"]) * way > (out["b"] - out["a"]) * way:
			out = pond
	return out


## One AI wizard, the others held where nothing comes of them.
func _alone(world: World) -> Wizard:
	var wizard: Wizard = null
	for seat: Wizard in world.seats:
		if wizard == null and seat != world.player:
			wizard = seat
		else:
			seat.untouchable = 1.0e9
			seat.set_physics_process(false)
			seat.global_position = Vector2(-9000.0, -9000.0)
	return wizard


func _stand_at(wizard: Wizard, column: int, row: int) -> void:
	wizard.global_position = Vector2((column + 0.5) * ArenaGen.TILE, row * ArenaGen.TILE - 2.0)
	wizard.velocity = Vector2.ZERO
	await wait_physics_frames(30)


## Across every lake of a world both ways, from the shore to the shore.
func _cross_all(width: int) -> void:
	var world := await _world(width, _seed_with(width, 1))
	var me := _alone(world)
	var floors: PackedInt32Array = world.graph.surface["floor"]
	for lake: Dictionary in world.graph.surface["ponds"]:
		# no one stands in lava: the map's ways go from island to island
		for c in range(lake["a"], lake["b"] + 1):
			if floors[c] > lake["surface"]:
				assert_false(world.nav.can_stand(Vector2i(c, lake["surface"])),
					"the map takes the lava at %d for ground" % c)
		for way: int in [1, -1]:
			var near: int = lake["a"] - 3 if way == 1 else lake["b"] + 3
			var beyond: int = lake["b"] + 3 if way == 1 else lake["a"] - 3
			var said := "width %d, lake %d wide, going %s" % [width, lake["b"] - lake["a"] + 1,
				"east" if way == 1 else "west"]
			await _stand_at(me, near, lake["surface"])
			var path: Array[Vector2i] = world.nav.path(Vector2i(near, floors[near] - 1),
				Vector2i(beyond, floors[beyond] - 1))
			assert_gt(path.size(), 1, "the map has a way: " + said)
			me.brain.route.set_path(path)
			var dipped := false
			# across is standing past the last of the lake, wherever along the far shore
			var far: float = (lake["b"] + 1 if way == 1 else lake["a"]) * ArenaGen.TILE
			var across := false
			var frames := 0
			while not across and frames < 900 and not me.dead:
				_follow(me)
				await get_tree().physics_frame
				dipped = dipped or _in_lava(me)
				across = (me.global_position.x - far) * way >= 0.0 and me.is_on_floor()
				frames += 1
			me.pad.walk = 0.0
			assert_true(across, "it is across: " + said)
			assert_false(dipped, "and never in the lava: " + said)
			gut.p("%s: %d frames" % [said, frames])


## One tick of the legs along the route, as BrainTravel presses the pad from what they ask.
func _follow(wizard: Wizard) -> void:
	var steer: Dictionary = wizard.brain.route.steer(wizard, get_physics_process_delta_time())
	if steer["jump"] and wizard.is_on_floor():
		wizard.pad.jump()
	wizard.pad.walk = steer["dir"] * steer["speed"] / Wizard.SPEED
