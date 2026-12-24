extends GutTest

## Where a world puts its wizards at the start, and its creatures round them.

var _host: MatchHost


func before_each() -> void:
	_host = TestWorlds.host(self)


func after_each() -> void:
	remove_child(_host)
	_host.free()


func test_no_rival_starts_on_the_players_own_place_in_a_jungle() -> void:
	var world := await _first_world()
	var shared := 0
	for seed_value in 8:
		_take_the_places_of(world, seed_value, "jungle", 1)
		for start in world.spawn_tiles:
			world.start_tile = start
			var places := world.places()
			shared += 1 if places.slice(1).has(places[0]) else 0
	assert_eq(shared, 0, "starts with a rival on the player's place")


func test_eight_wizards_have_eight_places_to_stand_in_every_castle() -> void:
	# (the last stage's width holds one castle: only the debug panel builds it)
	for stage in MatchState.STAGES.size():
		var state := MatchState.new()
		state.stage = stage
		state.forced_biome = "castle"
		var plan := state.plan()
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		var built := WorldBuilder.make(rng, "castle", plan["caves"],
			Vector2i(plan["width"], MatchState.HEIGHT))
		var spawns: Array[Vector2i] = built["spawns"]
		var shut := WorldBuilder.shut(built)
		var nav := WorldNav.new()
		nav.build(shut["cells"], built["size"].y, shut["barred"], spawns[0], shut["climbs"],
			spawns.slice(1))
		var distinct := {}
		for tile in spawns:
			distinct[tile] = true
			assert_true(nav.can_stand(tile), "stage %d: nowhere to stand at %s" % [stage, tile])
		assert_eq(distinct.size(), World.WIZARDS, "stage %d: places given twice" % stage)


## (the third world's castles have no floor from which even a knight would not notice someone)
func test_castles_have_ground_floor_creatures_that_notice_nobody_at_the_start() -> void:
	var world := await _first_world()
	for stage: int in 2:
		for seed_value in 3:
			_raise_again(world, seed_value, "castle", stage)
			# (the ground floors come first, and then the knights of the floors above)
			var giants := 2
			var knights: int = [6, 3][stage]  # (the second world has floor for five creatures)
			var ground: Array[Mob] = world.creatures.dead.slice(0, giants + knights)
			var kinds := ground.map(func(mob: Mob) -> String: return mob.kind)
			assert_eq([kinds.count("giant"), kinds.count("knight")], [giants, knights])
			var columns := {}
			for mob in ground:
				columns[floori(mob.global_position.x / World.TILE)] = true
				_assert_notices_nobody(world, mob)
			assert_eq(columns.size(), ground.size(), "two on one spot")


## (the last world's graveyard has no ground from which one would not notice someone)
func test_graveyards_have_skeletons_that_notice_nobody_at_the_start() -> void:
	var world := await _first_world()
	for stage: int in 3:
		for seed_value in 3:
			_raise_again(world, seed_value, "graveyard", stage)
			assert_eq(world.creatures.dead.size(), [10, 6, 3][stage])
			for mob in world.creatures.dead:
				_assert_notices_nobody(world, mob)


## The wizard at this machine is on the far side of the world: under the dedicated server that is
## the server's own, and everyone else is a wizard like this rival (#309).
func test_a_crypts_skeleton_keeps_its_post_and_goes_for_whichever_wizard_comes_near() -> void:
	_host.state.width_scale = 0.6  # (the small world of the other tests has no room for a crypt)
	var world := await _first_world()
	var guards := world.creatures.dead.filter(func(mob: Mob) -> bool: return not mob.roams)
	assert_gt(guards.size(), 0, "no crypt has a skeleton")
	var guard: Mob = guards[0]
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		wizard.set_physics_process(false)
		wizard.global_position = Vector2(world.view_limits.size.x - 200.0, 200.0)
	await wait_physics_frames(40)
	var post := guard.global_position.x
	await wait_physics_frames(60)
	assert_almost_eq(guard.global_position.x, post, 7.0, "it left its post for nobody near")
	var near := Vector2(-150.0, 0.0)
	world.rivals[0].global_position = guard.global_position + near
	await wait_physics_frames(60)
	assert_eq(guard.player, world.rivals[0] as Node2D)
	assert_lt(guard.global_position.x, post - 30.0, "it did not go for the one beside it")


## Raises a world's creatures again, on the ground plan of another.
func _raise_again(world: World, seed_value: int, biome: String, stage: int) -> void:
	for mob in world.creatures.dead:
		mob.free()
	world.creatures.dead.clear()
	_take_the_places_of(world, seed_value, biome, stage)
	world.creatures.raise()


func _assert_notices_nobody(world: World, mob: Mob) -> void:
	for start in world.spawn_tiles:
		assert_gt(absf((start.x + 0.5) * World.TILE - mob.global_position.x),
			Mob.GUARD_NOTICE if mob.guards else Mob.ROAM_NOTICE, "a %s notices someone" % mob.kind)


## Gives a world the ground plan and starting places of another, with nothing built from them.
func _take_the_places_of(world: World, seed_value: int, biome: String, stage: int) -> void:
	var state := MatchState.new()
	state.stage = stage
	state.forced_biome = biome
	var plan := state.plan()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var built := WorldBuilder.make(rng, biome, plan["caves"],
		Vector2i(plan["width"], MatchState.HEIGHT))
	world.graph = built["graph"]
	world.spawn_tiles = built["spawns"]
	world.seed_value = seed_value


func _first_world() -> World:
	_host.state.first_biome = "graveyard"
	_host.go(TestWorlds.WORLD_SCENE)
	var world := await TestWorlds.built(_host)
	assert_not_null(world, "no world was built")
	return world


## Every ramp out of a floor can be walked under the lid that carries the floor over it.
func test_no_ramp_of_the_underground_is_shut_by_its_own_lid() -> void:
	var asked := 0
	var shut := []
	for seed_value in range(1, 13):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var built := WorldBuilder.make(rng, "underground", true, Vector2i(360, MatchState.HEIGHT))
		for link: Dictionary in (built["graph"] as WorldGraph).links:
			if link.get("inside_a", false) and not link.has("steps"):
				asked += 1
				if _least_room_under_the_lid(built["cells"], link) < WorldBuilder.HEADROOM:
					shut.append([seed_value, link["pa"]])
	assert_gt(asked, 100)
	assert_eq(shut, [], "ramps shut, as [seed, mouth]")


## The fewest open tiles over the ramp's floor in the columns the lid covers.
func _least_room_under_the_lid(cells: TileGrid, link: Dictionary) -> int:
	var way := signi(link["pb"].x - link["pa"].x)
	var line := WorldGraph.floor_line(link)
	var least := WorldBuilder.HEADROOM
	for k in range(WorldBuilder.LID_GAP, WorldBuilder.LID_SPAN):
		var column: int = link["pa"].x + way * k
		var room := 0
		while room < least and not cells.has(Vector2i(column, _line_at(line, column) - 1 - room)):
			room += 1
		least = mini(least, room)
	return least


## The row of a tunnel's floor in a column, along the line it was laid on (0 past its end).
func _line_at(line: PackedVector2Array, column: int) -> int:
	for k in line.size() - 1:
		var across := line[k + 1].x - line[k].x
		var part := (column - line[k].x) / across if across != 0.0 else -1.0
		if part >= 0.0 and part <= 1.0:
			return roundi(lerpf(line[k].y, line[k + 1].y, part))
	return 0


## The ground the scenery, the pages and the creatures are laid by is the ground that was carved.
func test_what_stands_on_the_ground_is_laid_by_the_ground_that_was_carved() -> void:
	# (small mountains and the ocean have shelves too near each other to slope between)
	for asked: Array in [["mountains", 340], ["ocean", 240], ["underground", 224]]:
		for seed_value in range(1, 5):
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var built := WorldBuilder.make(rng, asked[0], asked[0] == "underground",
				Vector2i(asked[1], MatchState.HEIGHT))
			var carved: Dictionary = built["profiles"][0]
			var line: PackedInt32Array = built["graph"].surface["floor"]
			var off := []
			for i in carved["floor"].size():
				if line[carved["xl"] + i] != carved["floor"][i]:
					off.append(carved["xl"] + i)
			assert_eq(off, [], "%s, seed %d: columns off the ground" % [asked[0], seed_value])
