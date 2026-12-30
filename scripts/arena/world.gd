class_name World
extends Arena

## A generated world: built from a seed (see SurfaceGen, WorldGraph and WorldBuilder), with pages,
## creatures and scenery. The player starts in the start area and can walk to every other one. The
## seed is shown on screen as its incantation.

const WIZARDS := WorldGraph.PLAYERS  # the wizards in a world: the player and the rest
const PortalCollapse := preload("res://scripts/arena/portal_collapse.gd")

# seconds after a pit is dug before the wizards' map of the ways is made again
const NAV_DELAY := 0.4
const DEEP := Color(0.3, 0.27, 0.42)  # the color of everything unlit, just under the ground
const BLACK := Color(0.015, 0.015, 0.03)  # and far down: nothing shows without a light
const DARKEN_ROWS := 16.0  # how far under the surface it takes for the light of the day to fade
const BLACKEN_ROWS := 110.0  # and for the dark to become total
# where the view rests in the ocean, against the feet (elsewhere it is 150 px over them): far enough
# down to see the floor
const SEA_VIEW := 30.0
const DROP_HEIGHT := 200.0  # how far over the ground a wizard comes out of the portal at most

var seed_value := 0
var ledgers: Array[Ledger] = []  # the pages each wizard holds, the player's first
var graph: WorldGraph
var markers := {}
var castle_x := -1  # the first column of the first castle on the surface, or -1 when there is none
var start_tile := Vector2i.ZERO
# the starting places, far apart; the player takes one and a wizard each of the others
var spawn_tiles: Array[Vector2i] = []
# the match goes on from a world that collapsed: its ledgers and wizards come with it
var carried := false
# the copies of spells this world laid, and the ones its allotment made (Pages._lay_copies); both
# are written to the match record
var copies_laid := 0
var copies_made := 0
# set once the pages are laid: a match recorder that starts later writes their copies
var pages_laid := false
var stage_time := 0.0     # seconds in this world
## Physics ticks this world has run: the clock of what moves in it by a tick (the wind, the swinging
## stairs, the snow). A person's machine takes it from the server's word of their body and counts
## it on with each tick it plays over, so what moves is where the server has it for every tick.
var ticks := 0


var leaving := false      # the portal has given way
var building := WorldBuild.new(self)
var seat_work := WorldSeats.new(self)
# every wizard of the match by seat (see my_seat), the player's own among them; null where one was
# beaten in an earlier world
var seats: Array[Wizard] = []
var rivals: Array[Wizard] = []  # the same, without the player's own
var creatures := WorldCreatures.new(self)
var scenery := WorldScenery.new(self)
var pages := WorldPages.new(self)
var match_end := MatchEnd.new(self)
var stages := WorldStages.new(self)
var safe_spot := Vector2.ZERO  # the last place the wizard stood on firm ground
var cauldron: Cauldron
var _ponds := []
var _nav_waiting := false
# the tiles of the ground that pits have taken away, so the map of the ways can be made again
# without them
var _dug_tiles := {}
# what the generator made, kept to build the ways again when the ground is dug
var _built: Dictionary
var _planks := []  # the castle's swinging stairs: [{"hinge", "ends", "ways"}]
var _weather: Array[Weather] = []
var _gen: WorldGen  # the tiles and ways, while they are being made
var _rock := {}  # the outlines of rock and stone, traced with them
var _leap_task := -1
var _dark: CanvasModulate
var _backdrops := {}  # place -> Backdrop
var _buried := 0.0              # how long the wizard has been inside rock


## The stats screen is the screen's too: a stroke drawn on it is no cast in the world behind it.
func _visible_hud_rects() -> Array[Rect2]:
	var rects := super()
	if is_instance_valid(match_end.stats) and match_end.stats.visible:
		rects.append(match_end.stats.get_global_rect())
	return rects


## A world's music is its biome's.
func _music_place() -> String:
	return String(state.plan()["biome"])


func _seed_of_place() -> int:
	seed_value = state.next_seed if state.next_seed >= 0 else Dice.fresh() % Incantation.seed_count()
	state.next_seed = -1
	return seed_value


func _ready() -> void:
	cauldron = Cauldron.new(self)
	cauldron.name = "Cauldron"
	cauldron.visible = false
	add_child(cauldron)
	if not await building.run(_build_steps()):
		return
	if Net.online():
		await _join_network()
	building.finish()


func _exit_tree() -> void:
	if cauldron != null:
		cauldron.clear()
	if _gen != null:
		_gen.wait()
	_finish_leaps()
	super()


func _outlines() -> Dictionary:
	return _rock


func _ground_steps() -> Array[Callable]:
	return building.ground_steps(_raise_ground, func() -> Node: return _ground)


func _map_steps() -> Array[Callable]:
	return [_start_map, building.read_art, _take_map]


## The match's part of a new world, and the making of its tiles and ways: on a thread under the
## loading screen, unless the opening already had them made.
func _start_map() -> void:
	# a world the last one collapsed into: the match goes on, rather than begins
	carried = state.pending
	state.pending = false
	if not carried:
		state.begin(seed_value)
		Library.record_match_begun()
	var stage := state.plan()
	Library.record_world_entered(stage["biome"])
	var made: WorldGen = host.take_gen(seed_value, stage) if host != null else null
	if made == null:
		made = WorldGen.new(seed_value, stage)
		if building.sliced:
			made.start()
		else:
			made.run()
	_gen = made
	building.wait_for(_gen.done)


## The world's tiles, built from the seed, taken into the scene.
func _take_map() -> void:
	_gen.wait()
	building.hold_art()
	var built := _gen.built
	nav = _gen.nav
	_rock = _gen.outlines
	_gen = null
	graph = built["graph"]
	markers = built["markers"]
	_ponds = built["ponds"]
	_built = built
	# known with the map: what reads it as the world is built (the logs' first lines) does not wait
	grade_biome = SurfaceGen.biome_at(graph.surface, graph.surface["start"])
	add_to_group(&"world")
	process_physics_priority = -2  # (its clock goes on before anything that moves by it)
	castle_x = built["castle"]
	gen.world_size = built["size"]
	scenery.sea_plan = built["surface"]["sea"]
	var air: Dictionary = built["surface"]["air"]
	gen.air_rows = Vector2i(air["top"], air["bottom"]) if not air.is_empty() else Vector2i.ZERO
	gen.sky_xl = built["sky"]["xl"]
	# over the great cavern lies the sky, past its roof
	gen.sky_floor = built["sky"]["roof_top"] if built["roofed"] else built["sky"]["floor"]
	gen.biome_spans = []
	for biome in graph.surface["biomes"]:
		var span := {"a": biome["a"], "b": biome["b"], "name": biome["name"],
			"tiles": SurfaceGen.LOOKS[biome["name"]]["tiles"]}
		if SurfaceGen.LOOKS[biome["name"]].has("snow"):
			# above this many rows over the plains, the ground is snow
			span["snow"] = SurfaceGen.LOOKS[biome["name"]]["snow"]
		gen.biome_spans.append(span)
	gen.castle_hall = built["hall"]
	_planks = built["planks"]
	tiled_ground = true
	start_tile = built["start"]
	spawn_tiles = built["spawns"]
	# (among great trees the player's place is one of the wizards' places, on a branch or not)
	if graph.surface.has("wizard_spots") or (state.random_start and not Net.online()):
		start_tile = spawn_tiles[state.dice.of(["start"]).randi() % spawn_tiles.size()]
	_cells = built["cells"]
	if not building.sliced:
		Music.play_for(_music_place())


## Each biome has a backdrop of its own, all of them in place at once and one shown at a time:
## walking from one biome to the next
## fades the sky and scenery of the one into the other, as Terraria does. One step a backdrop.
func _backdrop_steps() -> Array[Callable]:
	var steps: Array[Callable] = [func() -> void:
		for child in get_children():
			if child is Backdrop:
				child.queue_free()]  # the one the arena made, which has no ground to stand on
	var ground_y := float(SurfaceGen.BASE_ROW * TILE)
	for place: String in [
		"cemetery", "graveyard", "jungle", "mountains", "ashlands", "castle", "portals", "sky",
		"ocean"
	]:
		steps.append(_add_backdrop.bind(place, ground_y))
	steps.append(_show_backdrop_and_weather)
	return steps


func _add_backdrop(place: String, ground_y: float) -> void:
	var backdrop := Backdrop.new()
	add_child(backdrop)
	move_child(backdrop, 0)
	backdrop.build(place, ground_y)
	backdrop.set_opacity(0.0)
	_backdrops[place] = backdrop


func _show_backdrop_and_weather() -> void:
	var here := _backdrop_here()
	_backdrops[here].set_opacity(1.0)
	for i in 2:  # up to two kinds of weather at once: ash and the embers over it
		var weather := Weather.new()
		player.get_node("Camera2D").add_child(weather)
		_weather.append(weather)


## The weather of the biome the wizard stands in, thinning out as they go under the ground.
func _update_weather(under: float) -> void:
	var column := floori(player.global_position.x / TILE)
	var kinds: Array = SurfaceGen.LOOKS[SurfaceGen.biome_at(graph.surface, column)].get("weather", [])
	var strength := clampf(1.0 - (under + 2.0 * TILE) / (6.0 * TILE), 0.0, 1.0)
	if SurfaceGen.biome_at(graph.surface, column) == "sky":
		strength = 1.0  # (there is no ground to be under)
	if SurfaceGen.biome_at(graph.surface,
		column) == "mountains" and MountainGale.altitude(player.global_position.y) > 0.45:
		kinds = ["blizzard"]  # up near the summits the snow is a blizzard
	if scenery.squall != null:
		scenery.squall.seconds = stage_time
		if scenery.squall.level() > 0.05 and not kinds.is_empty():
			kinds = kinds.duplicate()
			# the storm is what falls, in place of the usual
			kinds[0] = "downpour" if SurfaceGen.biome_at(graph.surface, column) == "jungle" else "ash_storm"
			strength = maxf(strength, 0.0) * scenery.squall.level()
	for node in scenery.timed:
		if is_instance_valid(node):
			node.seconds = stage_time
	if scenery.gale != null and SurfaceGen.biome_at(graph.surface, column) == "mountains":
		var push := MountainGale.push_at(player.global_position.y, scenery.gale.seconds)
		if absf(push) > 12.0:  # and the wind is seen: streaks of snow blown along, the way it blows
			kinds = [kinds[0] if not kinds.is_empty() else "snow",
				"gale_east" if push > 0.0 else "gale_west"]
			strength = minf(strength, 1.0)
	for i in _weather.size():
		_weather[i].want_kind = kinds[i] if i < kinds.size() else ""
		_weather[i].want_strength = strength


func _backdrop_here() -> String:
	var column := floori(player.global_position.x / TILE)
	return SurfaceGen.LOOKS[SurfaceGen.biome_at(graph.surface, column)]["backdrop"]


## Fades the backdrop of the biome the wizard stands in up, and the others down.
func _fade_backdrops(delta: float) -> void:
	var here := _backdrop_here()
	for place: String in _backdrops:
		var backdrop: Backdrop = _backdrops[place]
		var amount: float = backdrop.modulate.a if backdrop.visible else 0.0
		backdrop.set_opacity(move_toward(amount, 1.0 if place == here else 0.0, delta * 0.7))


func _encounter_steps() -> Array[Callable]:
	var steps: Array[Callable] = [_lay_pages, _place_player]
	for seat in WIZARDS:
		steps.append(seat_work.spawn_seat.bind(seat))  # a wizard a step
	steps.append_array([_settle_wizards, _look_at_start])
	steps.append_array(_backdrop_steps())
	steps.append_array([_fill_waters, _map_leaps, _keep_leaps, _raise_life, _finish_encounter])
	return steps


func _lay_pages() -> void:
	var camera := _camera()
	# the ocean: the view rests lower, so that the sea floor and the wrecks on it are on screen from
	# mid-water (it does not move from place to place)
	if not scenery.sea_plan.is_empty():
		(camera as GameCamera).set_rest_offset(Vector2(0.0, SEA_VIEW))
	pages.lay()


func _place_player() -> void:
	if Net.dedicated:
		seat_work.hide_server_anchor()
		player.position = places()[0]
		safe_spot = player.position
		return
	_restore_player()
	player.flying = flies()
	player.fly_box = fly_box()
	player.position = places()[my_seat()]
	safe_spot = player.position


func _settle_wizards() -> void:
	seat_work.watch_roster()
	if not carried and state.arrive_by_portal and not flies():
		for wizard in seats:
			if wizard != null:
				_drop_from_portal(wizard)
	_stay_out()
	# snails that were crawling after someone arrive in the middle of this world
	InvincibleSnail.arrive(self)


func _look_at_start() -> void:
	building.drop_art()
	var camera := _camera()
	_ground.watch([player.position], true)  # the rock round the start is drawn before the first frame
	(camera as GameCamera).snap()


func _fill_waters() -> void:
	hud.set_title("")
	hud.set_pause_note("World: " + Incantation.words_for(state.seed_base))
	_ground.changed.connect(_on_ground_dug)
	_fill_ponds()


## (Deferred as a method of the world's own: a world left first is simply never asked.)
func _map_leaps_next() -> void:
	Hound.map_of(self)


## The map a Bloodhound runs is made as the world is, so no cast waits for it.
func _map_leaps() -> void:
	if not building.sliced:
		_map_leaps_next.call_deferred()
		return
	if not nav.has_ground():
		return
	var ways := nav
	var floors := Hound.water_tiles(get_tree())
	_leap_task = WorkerThreadPool.add_task(func() -> void: ways.keep_leaps(Hound.LEAP, floors),
		true, "bloodhound map")  # (waited for: high)
	building.wait_for(func() -> bool: return WorkerThreadPool.is_task_completed(_leap_task))


func _keep_leaps() -> void:
	_finish_leaps()


func _finish_leaps() -> void:
	if _leap_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_leap_task)
		_leap_task = -1


func _raise_life() -> void:
	scenery.lay_landmarks()
	creatures.raise()
	scenery.plant_graves()
	scenery.grow_trees()
	scenery.raise_the_gale()
	scenery.raise_biome_life()


func _finish_encounter() -> void:
	if state.stage == MatchState.STAGES.size() - 1:
		var walls := ClosingWalls.new()
		walls.state = state
		add_child(walls)  # the last world closes in (see ClosingWalls)
		for node in scenery.timed:
			if node is PortalField:
				node.walls = walls
	scenery.wash_out_the_color()
	add_child(Grade.for_biome(grade_biome))
	if state.stage == 0:
		state.stats.begin(player, state)  # a new match: the story of it starts here
	else:
		state.stats.carry_on(player, state)
	_hang_swing_stairs()
	if cauldron != null and (not Net.online() or Net.is_host()):
		var spot := cauldron.pick_spot()
		cauldron.place_at(spot)
		Net.send(self, &"_cauldron_place", [spot])
	_dark = CanvasModulate.new()  # under the ground it is dark; only fire and the flare light the way
	_dark.add_to_group("darkness")
	add_child(_dark)
	get_tree().node_added.connect(_on_node_added)


## The pools of the world, water and lava, each with its shoal where the jungle's water has one.
func _fill_ponds() -> void:
	for entry in _ponds:
		var pond := Pond.new()
		pond.lava = entry["lava"]
		pond.width = (entry["b"] - entry["a"] + 1) * float(TILE)
		pond.depth = entry["depth"] * float(TILE) + 16.0
		pond.position = Vector2(entry["a"] * float(TILE), entry["surface"] * float(TILE))
		pond.clip = _ground.air_loops
		pond.ground = _ground
		add_child(pond)
		# the jungle's water is full of piranhas
		if not entry["lava"] and SurfaceGen.biome_at(graph.surface, graph.surface["start"]) == "jungle":
			var shoal := Piranhas.new()
			shoal.water = Rect2(pond.position, Vector2(pond.width, pond.depth))
			shoal.pond = pond
			shoal.count = maxi(2, int(pond.width / (TILE * 4.0)))
			shoal.bed = graph.surface["floor"].slice(entry["a"], entry["b"] + 1)
			shoal.bed_x = entry["a"] * float(TILE)
			shoal.name = "Shoal%d" % entry["a"]
			add_child(shoal)


## The stairs of the castle that swing, one for each hinge the builder left.
func _hang_swing_stairs() -> void:
	for index in _planks.size():
		var swing := SwingStair.new()
		swing.hinge = _planks[index]["hinge"]
		swing.ends.assign(_planks[index]["ends"])
		swing.ways = _planks[index]["ways"]
		swing.seed_value = seed_value + 71 + index
		swing.stone = earth_texture()  # the stairs are of the same stone as the castle
		add_child(swing)


@rpc("authority", "call_remote", "unreliable")
func _dead_at(places: PackedVector2Array, faces: PackedFloat32Array,
	swings: PackedByteArray) -> void:
	creatures.receive(places, faces, swings)


func _hold_start() -> void:
	var hold := StartHold.new()
	hold.name = "StartHold"  # the same path on every machine, for its one message
	add_child(hold)
	# a world's first frame can take seconds to draw; this machine is not "in" until it is past, as
	# the loading screen lets itself be drawn before the world blocks it
	await get_tree().process_frame
	await get_tree().process_frame


## Each world of a match is a scene of its own in a network game, so nothing about one is sent to a
## machine still in the last.
func _scene_name() -> String:
	return "world%d" % state.stage


## The player's seat in the match (see WorldSeats.my_seat).
func my_seat() -> int:
	return seat_work.my_seat()


## Where each seat starts (see WorldSeats.places).
func places() -> Array[Vector2]:
	return seat_work.places()


## True in the sky world, where no one stands: every wizard flies.
func flies() -> bool:
	return graph != null and not graph.surface["air"].is_empty()


## The room a wizard of the sky may fly in, in pixels.
func fly_box() -> Rect2:
	if not flies():
		return Rect2()
	var air: Dictionary = graph.surface["air"]
	return Rect2(air["first"] * float(TILE), air["top"] * float(TILE),
		(air["last"] - air["first"] + 1) * float(TILE), (air["bottom"] - air["top"]) * float(TILE))


func new_brain(body: Wizard) -> WizardBrain:
	var brain: WizardBrain = SkyBrain.new(body, state.dice,
		state.plan_budget) if flies() else WizardBrain.new(body, state.dice, state.plan_budget)
	brain.set_level(state.current_level())
	return brain


## A fallen wizard's book lies where it fell.
@rpc("authority", "call_remote", "reliable")
func _lay_spoils(pickup_name: String, held: Array, spot: Vector2) -> void:
	pages.lay_spoils(pickup_name, held, spot)


## A fallen wizard's familiar's bell lies apart from the book (WorldPages.drop); the wizard
## keeps no familiar on any machine after this.
@rpc("authority", "call_remote", "reliable")
func _lay_bell(bell_name: String, school: String, spot: Vector2, wizard_name: String) -> void:
	pages.lay_bell(bell_name, school, spot, wizard_name)


@rpc("authority", "call_remote", "reliable")
func _cauldron_place(spot: Vector2) -> void:
	if cauldron != null:
		cauldron.place_at(spot)


@rpc("authority", "call_remote", "reliable")
func _cauldron_feed(wizard_name: String, wizard_id: int, page: String, copies: int,
		from: Vector2) -> void:
	if cauldron != null:
		cauldron.launch_sacrifice(wizard_name, wizard_id, page, copies, from)


@rpc("authority", "call_remote", "reliable")
func _cauldron_arrive(page: String, copies: int) -> void:
	if cauldron != null:
		cauldron.on_page_arrived(page, copies)


@rpc("authority", "call_remote", "reliable")
func _cauldron_intercept(wizard_name: String, page: String, copies: int, at: Vector2) -> void:
	if cauldron != null:
		var catcher := get_node_or_null(NodePath(wizard_name)) as Wizard
		cauldron.on_page_intercepted(catcher, page, copies, at)


@rpc("authority", "call_remote", "reliable")
func _cauldron_release(pickup_name: String, page: String, copies: int) -> void:
	if cauldron != null:
		cauldron.release_page(pickup_name, page, copies)


@rpc("authority", "call_remote", "reliable")
func _cauldron_sink() -> void:
	if cauldron != null:
		cauldron.sink_active()


@rpc("authority", "call_remote", "reliable")
func _cauldron_taken(wizard_id: int) -> void:
	if cauldron != null:
		cauldron.mark_taken(wizard_id)


## The first world is entered by falling out of a portal that opens in the air over where the wizard
## stands, as high as there is clear air for.
func _drop_from_portal(wizard: Node2D) -> void:
	var feet := wizard.global_position
	var height := 0.0
	# (and under the next branch up, or the wizard would land on that one instead)
	var wood := JungleTree.wood(graph.surface.get("trees", []), graph.surface["floor"])
	while height < DROP_HEIGHT and not in_rock(feet + Vector2(0.0,
		-height - 16.0 - TILE)) and not in_rock(feet + Vector2(0.0,
		-height - 16.0 - TILE) + Vector2(-20.0,
		0.0)) and not in_rock(feet + Vector2(0.0, -height - 16.0 - TILE) + Vector2(20.0, 0.0)) \
		and not wood.has(Vector2i(((feet + Vector2(0.0, -height - 17.0)) / TILE).floor())):
		height += 16.0
	if height < 48.0:
		return  # no room to fall in: the wizard simply stands there
	wizard.global_position = feet + Vector2(0.0, -height)
	wizard.velocity = Vector2.ZERO
	var arrival := ArrivalPortal.new()
	arrival.position = feet + Vector2(0.0, -height - 30.0)
	add_child(arrival)


## The world position of the floor of a tile, at its middle.
func stand_at(tile: Vector2i) -> Vector2:
	if flies():  # no ground: a wizard starts in the air, at a height of its place's own
		var air: Dictionary = graph.surface["air"]
		var along := 0.3 + 0.4 * fposmod(float(tile.x) * 0.37, 1.0)
		return Vector2((tile.x + 0.5) * TILE, lerpf(air["top"], air["bottom"], along) * TILE)
	# the ocean: a wizard starts on the driftwood floating over its place (see WorldScenery.lay_sea),
	# not on the sea floor; or on the island, if it is one
	if not scenery.sea_plan.is_empty():
		return Vector2((tile.x + 0.5) * TILE, minf(float(scenery.sea_plan["row"]), tile.y + 1.0) * TILE)
	return Vector2((tile.x + 0.5) * TILE, (tile.y + 1) * TILE)


## True when a point is inside rock or outside the world. The outlines that make the rock solid have
## no inside, so a body that
## gets in cannot be found by a physics query: the tiles are asked instead.
func in_rock(point: Vector2) -> bool:
	var size := gen.world_size
	var cell := Vector2i(floori(point.x / TILE), floori(point.y / TILE))
	if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.y:
		return true
	var material: int = _cells.material(cell)
	if material != ArenaGen.GROUND and material != ArenaGen.STONE:
		return false
	# the tiles do not know about a pit that was dug
	return not _ground.is_dug(point) or _ground.solid_at(point)


## A point inside the rock is lifted out of it first, so a spell drawn into a hill lands on top of
## it.
func _surface_under(point: Vector2) -> Vector2:
	if not in_rock(point):
		return super._surface_under(point)
	return SpellTargets.solid_below(get_world_2d(), lifted_out_of_rock(point) + Vector2(0.0, -8.0))


## A point inside rock moved straight up until it is in the open.
func lifted_out_of_rock(point: Vector2) -> Vector2:
	var clear := point
	for step in 400:
		if not in_rock(clear):
			break
		clear.y -= 8.0
	return clear


func _body_in_rock(at: Vector2) -> bool:
	# not lower: on a slope the tiles stand a little above the smooth ground
	for lift in [-24.0, -48.0]:
		if in_rock(at + Vector2(0.0, lift)):
			return true
	return false


## The world's ticks, in seconds, for what moves by them (zero when there is no world).
static func seconds_of(tree: SceneTree) -> float:
	var world := tree.get_first_node_in_group(&"world") as World
	return float(world.ticks) * WizardPredict.DELTA if world != null else 0.0


## The world's ticks, for the server to tell a person's machine.
static func ticks_of(tree: SceneTree) -> int:
	var world := tree.get_first_node_in_group(&"world") as World
	return world.ticks if world != null else 0


## Sets the world's ticks: a person's machine takes the server's.
static func set_ticks(tree: SceneTree, told: int) -> void:
	var world := tree.get_first_node_in_group(&"world") as World
	if world != null and told > 0:
		world.ticks = told


## Counts a tick on, as a replay of a person's records does for each one it plays.
static func count_tick(tree: SceneTree) -> void:
	var world := tree.get_first_node_in_group(&"world") as World
	if world != null:
		world.ticks += 1


func _physics_process(_delta: float) -> void:
	ticks += 1


## If the wizard ever ends up inside rock, they are put back on the last firm ground. (A fall out of
## the world is WizardRescue.fall_out's, in the wizard's own tick.)
func _process(delta: float) -> void:
	super(delta)
	var watched: Array[Vector2] = [player.global_position]  # the rock is drawn only round the wizard,
	for watcher: Node2D in get_tree().get_nodes_in_group("ground_watchers"):
		# and round a ball of fire that has rolled away, or the view of a Scrying Eye
		watched.append(watcher.global_position)
	_ground.watch(watched)
	_fade_backdrops(delta)
	var column := floori(player.global_position.x / TILE) - gen.sky_xl
	var ground := gen.sky_floor[clampi(column, 0,
		gen.sky_floor.size() - 1)] if not gen.sky_floor.is_empty() else WorldGraph.SURFACE_ROW
	var under := player.global_position.y - (ground + 2) * TILE  # how far below the ground overhead
	var depth := clampf(under / (DARKEN_ROWS * TILE), 0.0, 1.0)
	var far := clampf((under - DARKEN_ROWS * TILE) / ((BLACKEN_ROWS - DARKEN_ROWS) * TILE), 0.0, 1.0)
	var day: Color = SurfaceGen.LOOKS[SurfaceGen.biome_at(graph.surface, column + gen.sky_xl)]["tint"]
	_dark.color = day.lerp(DEEP, depth).lerp(BLACK, far)
	_update_weather(under)
	creatures.share(delta)
	match_end.count_wizards(delta)
	state.stats.tick(delta)
	if Net.is_host():
		seat_work.watch_falls()
	stages.watch(delta)
	if player.dead:
		match_end.follow_watched()
		return
	if stages.pulling:
		return  # drawn up into the portal: the ground has no say
	# (a person's wizard under the dedicated server is put back by the server's own rescue, which
	# every tick of theirs runs: this machine's, a few times a second, moved the body by itself)
	if not player.is_likeness() and _body_in_rock(player.global_position):
		_buried += delta
		if _buried > 0.2:
			player.global_position = safe_spot
			player.velocity = Vector2.ZERO
			player.reset_physics_interpolation()
			_buried = 0.0
	else:
		_buried = 0.0
		if player.is_on_floor():
			safe_spot = player.global_position


## How bright an unlit place is, 0 (black) to 1, as it would look on the screen of someone standing
## there: the same tint _process gives the
## person's screen for where they stand (dim just under the ground, black far down). A brain's eyes
## use it (see Eyes).
func light_level_at(point: Vector2) -> float:
	var column := floori(point.x / TILE) - gen.sky_xl
	var ground := gen.sky_floor[clampi(column, 0,
		gen.sky_floor.size() - 1)] if not gen.sky_floor.is_empty() else WorldGraph.SURFACE_ROW
	var under := point.y - (ground + 2) * TILE
	var depth := clampf(under / (DARKEN_ROWS * TILE), 0.0, 1.0)
	var far := clampf((under - DARKEN_ROWS * TILE) / ((BLACKEN_ROWS - DARKEN_ROWS) * TILE), 0.0, 1.0)
	var day: Color = SurfaceGen.LOOKS[SurfaceGen.biome_at(graph.surface, column + gen.sky_xl)]["tint"]
	return day.lerp(DEEP, depth).lerp(BLACK, far).get_luminance()


func _make_light(radius: float, color: Color, energy: float) -> PointLight2D:
	var light := PointLight2D.new()
	Fx.lamp(light)
	light.texture_scale = radius * 2.0 / Fx.TEX_SIZE
	light.color = color
	light.energy = energy
	light.shadow_enabled = false
	return light


## Every fire lights the dark round it while it lasts, and lava glows.
func _on_node_added(node: Node) -> void:
	if (node is Pond or node is Hazard or node is Projectile or node is Firewall or node is LavaBall
			or node is FlamingSphere):
		_light_when_ready.call_deferred(node)


## (Asked a moment after the node was added, by when it may be gone: a freed object does not pass as
## a `Node` argument, so it is not typed.)
func _light_when_ready(node: Variant) -> void:
	if not is_instance_valid(node) or not node.is_in_group("fires"):
		return
	if node is Pond:
		var pond: Pond = node
		var glow := _make_light(maxf(pond.width, 160.0), Color(1.0, 0.5, 0.2), 0.9)
		glow.position = Vector2(pond.width * 0.5, 0.0)
		node.add_child(glow)
	else:
		# a ball in flight is a small thing, and there are many in an eruption
		var radius := 120.0 if node is LavaBall else (180.0 if node is Hazard else 260.0)
		node.add_child(_make_light(radius, Color(1.0, 0.6, 0.25), 1.1))


## What the player has left of their stamina, from the world before.
func _restore_player() -> void:
	if not carried:
		return
	var vitals: Dictionary = state.vitals[my_seat()]
	player.max_stamina = vitals["max"]
	player.stamina = vitals["stamina"]
	ScreenFade.from_black(self, 1.2)


## A wizard beaten in an earlier world is still out in this one, and watches. The dedicated server's
## own has nobody to watch, and no fall to show: it is out from the start, unseen.
func _stay_out() -> void:
	if not carried:
		return
	if Net.dedicated:
		WizardBody.stay_fallen(player)
		return
	if state.vitals[my_seat()]["alive"]:
		return
	player.max_stamina = 1.0
	player.take_damage(1)


## Keeps drifting scenery and weather aligned to the host's world clock in a network game.
@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_stage_time(seconds: float) -> void:
	stage_time = seconds


## The warning: the portal is growing unstable, and gives way in a little while.
@rpc("authority", "call_remote", "reliable")
func _begin_collapse() -> void:
	stages.begin()


## The host's count is over: the portal gives way, and every machine goes on to the next world.
@rpc("authority", "call_remote", "reliable")
func _give_way() -> void:
	stages.collapse()


## The match was decided here, and this wizard won it ("" for nobody): the portal gives way to no
## other world.
@rpc("authority", "call_remote", "reliable")
func _stay_here(winner: String) -> void:
	stages.stay()
	match_end.told_decided(winner)


## The wizards' map of the ways, built again from the world as it is now, with the ground as it has
## been dug.
func build_nav() -> void:
	var shut := WorldBuilder.shut(_built)
	var cells: TileGrid = shut["cells"]
	for tile: Vector2i in _dug_tiles:
		cells.erase(tile)
	nav.build(cells, _built["size"].y, shut["barred"], spawn_tiles[0], shut["climbs"],
		spawn_tiles.slice(1))
	WorldGen.say_ground(nav, shut, _built["size"].y)


## The ground has been dug (a Sinkhole): the tiles it took away are open air to the wizards' map,
## which is made again.
func _on_ground_dug(area: Rect2) -> void:
	var tile_size := float(TILE)
	var cells: TileGrid = _built["cells"]
	var lost := false
	for ty in range(floori(area.position.y / tile_size), ceili(area.end.y / tile_size)):
		for tx in range(floori(area.position.x / tile_size), ceili(area.end.x / tile_size)):
			var tile := Vector2i(tx, ty)
			if _dug_tiles.has(tile) or not cells.has(tile):
				continue
			var corner := Vector2(tile) * tile_size
			var open := true
			for offset in [Vector2(2, 2), Vector2(tile_size - 2.0, 2), Vector2(2, tile_size - 2.0),
				Vector2(tile_size - 2.0, tile_size - 2.0), Vector2(tile_size * 0.5, tile_size * 0.5)]:
				open = open and not _ground.solid_at(corner + offset)
			if open:
				_dug_tiles[tile] = true
				lost = true
	# a moment later, and once for pits dug together: making the map takes a tenth of a second
	if lost and not _nav_waiting:
		_nav_waiting = true
		get_tree().create_timer(NAV_DELAY).timeout.connect(func() -> void:
			_nav_waiting = false
			build_nav())


## The wizards still in the match, other than the player.
func living() -> Array[Wizard]:
	var out: Array[Wizard] = []
	for rival in rivals:
		if is_instance_valid(rival) and not rival.dead:
			out.append(rival)
	return out


## Out of the match: while other wizards still live the match goes on, and the camera follows one of
## them (see MatchEnd.on_player_died).
func _on_player_died() -> void:
	match_end.on_player_died()


func _unhandled_input(event: InputEvent) -> void:
	match_end.input(event)


## The match is won: on the host and then on every other machine, the winner is shown putting the
## book back.
@rpc("authority", "call_remote", "reliable")
func _end_with_epilogue(look: String) -> void:
	match_end.epilogue_when_stats_are_away(look)


## The end of a network match: everyone is back in the waiting room, for the next one.
@rpc("authority", "call_remote", "reliable")
func _back_to_room() -> void:
	match_end.room_when_stats_are_away()


## A Rift sets the wizard down somewhere else, picked by chance (see RiftPlaces); INF when there is
## nowhere to go.
func rift_spot(from: Vector2, who: Wizard) -> Vector2:
	var spots := RiftPlaces.from(self, from)
	return spots[WizardNet.dice(who).randi() % spots.size()] if not spots.is_empty() else Vector2.INF


## The top of the floor under a point (out of the rock first when it is in it), asked of the tiles,
## which are there before the ground is built.
func floor_under(point: Vector2) -> Vector2:
	var x := point.x
	var row := floori((point.y - 1.0) / TILE)
	while row > 0 and in_rock(Vector2(x, (row + 0.5) * TILE)):
		row -= 1
	while row < gen.world_size.y - 1 and not in_rock(Vector2(x, (row + 1.5) * TILE)):
		row += 1
	return Vector2(x, (row + 1) * TILE)
