class_name Gauntlet
extends Tutorial

## A hard course to the book at the far end, for a person and for an AI wizard to run and be set side by side. Every page lies at the start and none at the
## obstacles, so what answers each place, and in what order, is for the runner to work out. Whoever falls is on their feet at the start of that place, whole;
## wounds otherwise stay. It is built from the tutorial's parts, which the AI reads with RoomScan as it reads any room: nothing in the brain knows this one.
## Every run, a person's or an AI's, is written down by MatchRecorder in LOGS, with "gauntlet" records of its own (tools/gauntlet_report.py reads them).

signal finished(seconds: float, backs: int)

const LOGS := "user://gauntlet_logs"
const LOOK_AT_THE_TIME := 5.0   # seconds the time stands on screen before the first screen comes back

## A course is data: another one is another of these. Columns are the room's; the book stands near the far end. Ground stands no higher than -4 rows
## (ArenaGen.surface_row looks no higher) and no lower than 7 (a pit under it must still have a floor). Places are meant to have more than one answer, and some
## answers on the page to be bad ones: it is the choosing that is looked at.
const COURSE := {
	"name": "first",
	"chunks": 124,
	"low": 7.0,                                      # the room begins this many rows below the flat line
	"climbs": [[180, 1.0], [580, -4.0]],             # from this column the ground stands this high (rows below the flat line): faces no jump climbs
	"pages": [
		[-24, ["Ignite", "Fire Breath", "Spark", "Barrier", "Stone Wall", "Smoke Screen", "Flare", "Glowcap"]],
		[-18, ["Gust", "Faint", "Frost Bridge", "Lily Pads", "Liana", "Blizzard", "Mudslide", "Decoy"]],
		[-12, ["Rocket Jump", "Featherfall", "Push", "Earthquake", "Stonefall", "Mud Mask", "Sneak", "chant:double_jump"]],
	],
	"starts": [-31, 0, 56, 104, 162, 222, 306, 372, 432, 470, 524, 564],   # where each place begins
	"places": ["pages", "crossfire pit", "gas and brick", "warden and pit", "cliff under an eye", "black water", "long watch", "hunter in the thorns",
		"open camp", "lava under an eye", "the other wizard", "last climb"],
	"pits": [[12, 25, 4.0], [122, 147, 4.0], [608, 633, 4.0]],   # first and last column, rows deep; spikes at the bottom
	"ponds": [[262, 280]],                           # full of piranhas
	"lava": [[486, 501, 4.0]],
	"thickets": [[183, 199], [286, 293], [322, 352], [404, 416], [636, 649]],
	"gas": [[64, 79], [586, 601]],
	"walls": [82],
	"dark": [[228, 298]],
	"spikes": [236, 248],
	"sentinels": [207, 340, 509],
	"turrets": [30, 40, 360],
	"giants": [116],
	"runners": [398, 456],
	"skeletons": [408, 412, 448, 452],
	"rival": {"col": 550, "level": 7, "wakes": 15, "pages": ["Ignite", "Frostbolt", "Stonefall", "Barrier", "Push", "Mud Mask"]},
}

## Set before the room is made: an AI wizard of this level runs it, not the person.
static var ai_level := 0

var seconds := 0.0
var backs := 0
var station := 0
var done := false
var rival: Wizard
var _writing := false
var _since_done := 0.0


func _init() -> void:
	super()
	_set_width()


func _enter_tree() -> void:
	super()
	_set_width()


func _set_width() -> void:
	ArenaGen.chunk_count = COURSE["chunks"]
	ArenaGen.right_wall = ArenaGen.FIRST_COL + ArenaGen.CHUNK_WIDTH * ArenaGen.chunk_count


func _exit_tree() -> void:
	if _writing:
		if not done:
			MatchRecorder.event("gauntlet", {"event": "left", "seconds": snappedf(seconds, 0.1), "station": station})
		MatchRecorder.finish(get_tree())
		MatchRecorder.force = false
		MatchRecorder.folder = "user://match_logs"
		MatchRecorder.tag = ""
	super()


## The ground's height in a column, in rows below the flat line, before any pit or pond is dug into it.
func _level_at(col: int) -> float:
	var level: float = COURSE["low"]
	for climb: Array in COURSE["climbs"]:
		if col >= int(climb[0]):
			level = climb[1]
	return level


func _build_map() -> Variant:
	var heights := PackedFloat32Array()
	heights.resize(ArenaGen.right_wall - ArenaGen.FIRST_COL)
	for col in range(ArenaGen.FIRST_COL, ArenaGen.right_wall):
		heights[col - ArenaGen.FIRST_COL] = _level_at(col)
	for pit: Array in COURSE["pits"]:
		_dig_into(heights, Vector2i(pit[0], pit[1]), _level_at(pit[0]), pit[2])
	for pond: Array in COURSE["ponds"]:
		_dig_into(heights, Vector2i(pond[0], pond[1]), _level_at(pond[0]), POND_ROWS)
	for pool: Array in COURSE["lava"]:
		_dig_into(heights, Vector2i(pool[0], pool[1]), _level_at(pool[0]), pool[2])
	var cells: Dictionary = ArenaGen.build(_rng, heights)
	for span: Array in COURSE["dark"]:  # under a roof of rock
		for col in range(span[0], span[1] + 1):
			for row in range(ArenaGen.WALL_TOP, int(_level_at(col)) - 1):
				cells[Vector2i(col, row)] = ArenaGen.STONE
	return cells


func _page_spots() -> Array:
	return COURSE["pages"]


func _starts() -> Array:
	return COURSE["starts"]


func _dark_spans() -> Array:
	return COURSE["dark"].map(func(span: Array) -> Vector2i: return Vector2i(span[0], span[1]))


func _low_rows() -> float:
	return COURSE["low"]


func _spiked_pits() -> Array:
	return COURSE["pits"].map(func(pit: Array) -> Array: return [Vector2i(pit[0], pit[1]), 0.0])


func _add_ponds() -> void:
	for pond: Array in COURSE["ponds"]:
		_add_pond(Vector2i(pond[0], pond[1]), _level_at(pond[0]))
	for entry: Array in COURSE["lava"]:
		var pool := Pond.new()
		pool.lava = true
		pool.width = (entry[1] - entry[0] + 1) * float(ArenaGen.TILE)
		pool.depth = entry[2] * ArenaGen.TILE + 16.0
		pool.position = Vector2(entry[0] * float(ArenaGen.TILE), ArenaGen.GROUND_Y + _level_at(entry[0]) * ArenaGen.TILE)
		pool.ground = _ground
		add_child(pool)


func _feet(col: int) -> Vector2:
	return Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(_cells, col))


func _add_targets() -> void:
	for span: Array in COURSE["thickets"]:
		_plant_thicket(Vector2i(span[0], span[1]), _thickets)
	for span: Array in COURSE["gas"]:
		_spread_gas(Vector2i(span[0], span[1]), _gas)
	for col: int in COURSE["walls"]:
		_raise_wall(col)
	var strips := []
	for col: int in COURSE["spikes"]:
		var floors := PackedInt32Array()
		for k in 3:
			floors.append(roundi(ArenaGen.surface_y(_cells, col + k) / float(ArenaGen.TILE)))
		strips.append({"x": col, "width": 3, "floors": floors})
	_spikes = SpikeBed.new()
	_spikes.rock = earth_texture()
	_spikes.strips = strips
	add_child(_spikes)
	_lay_pit_spikes()
	for col: int in COURSE["sentinels"]:
		var watcher := Sentinel.new()
		watcher.position = _feet(col)
		watcher.reach = SENTINEL_REACH
		watcher.first_shot = 1.2
		watcher.interval = 1.6
		add_child(watcher)
	for col: int in COURSE["turrets"]:
		add_mob("turret", _feet(col)).facing = -1.0
	for col: int in COURSE["giants"]:
		var giant := add_mob("giant", _feet(col)) as Mob
		giant.facing = -1.0
		giant.faint_stays = true
		giant.max_hp = GIANT_HP
		giant.hp = GIANT_HP
		giant.guards = true
		giant.post_x = giant.global_position.x
	for kind: Array in [["runner", COURSE["runners"]], ["earth_melee", COURSE["skeletons"]]]:
		for col: int in kind[1]:
			var guard := add_mob(kind[0], _feet(col)) as Mob
			guard.guards = true
			guard.post_x = guard.global_position.x


func _title() -> String:
	return "Gauntlet"


func _scene_name() -> String:
	return "gauntlet"


func _begin_encounter(camera: Camera2D) -> void:
	super(camera)
	if _hint != null:
		_hint.queue_free()
		_hint = null
	_start.call_deferred()


## Once the room stands: the mind that runs it, if it is an AI's run, and then the record (which must see from its first line who is running).
func _start() -> void:
	for k in 3:
		await get_tree().physics_frame
	var feet := player.global_position
	read_room(Vector2i(floori(feet.x / ArenaGen.TILE), floori((feet.y - 1.0) / ArenaGen.TILE)))
	_place_rival()
	if ai_level > 0:
		player.human = false
		player.ensure_caster()
		player.nav = nav
		player.brain = WizardBrain.new(player)
		player.brain.set_level(ai_level)
	if OS.get_environment("WIZARD_CHECK") != "":
		_writing = true  # (a check's runs are timed but never written beside the person's)
		return
	MatchRecorder.force = true
	MatchRecorder.folder = LOGS
	MatchRecorder.tag = "_%d" % OS.get_process_id()
	MatchRecorder.attach(self)
	for k in 3:
		await get_tree().process_frame
	_writing = true
	MatchRecorder.event("gauntlet", {"event": "start", "course": COURSE["name"], "who": "ai" if ai_level > 0 else "person", "level": ai_level})
	for k in COURSE["starts"].size():
		MatchRecorder.event("gauntlet", {"event": "place", "index": k, "column": int(COURSE["starts"][k]), "name": COURSE["places"][k]})


## The book stands on the open ground, not on stairs: the stairs are not ground, and an AI's map would not have them.
func _place_lectern() -> void:
	_lectern = Lectern.new()
	_lectern.position = _feet(_podium_col())
	_lectern.add_to_group(&"exit_points")
	_lectern.body_entered.connect(_on_book_touched)
	add_child(_lectern)
	hud.point_to_portal(_lectern)


## Another wizard stands in the way, the same for every run: it takes no notice until the runner comes near, and then it is a wizard like any other.
func _place_rival() -> void:
	if is_instance_valid(rival):
		rival.queue_free()
	var told: Dictionary = COURSE["rival"]
	rival = add_wizard(PartsLook.seeded_look(7), _feet(told["col"]))
	rival.ledger = Ledger.of(told["pages"])
	rival.nav = nav
	rival.facing = -1.0
	rival.brain.set_level(told["level"])
	rival.brain.dormant = true


func _watch_the_rival(column: float) -> void:
	if not is_instance_valid(rival) or rival.dead or not rival.brain.dormant or player.dead:
		return
	if absf(column - rival.global_position.x / float(ArenaGen.TILE)) <= float(COURSE["rival"]["wakes"]):
		rival.brain.dormant = false
		MatchRecorder.event("gauntlet", {"event": "rival_wakes", "seconds": snappedf(seconds, 0.1)})


## The pits are death here, as their spikes say.
func _rescue_from_pits(column: float) -> void:
	for pit: Array in COURSE["pits"]:
		var edge: int = int(pit[0]) - 3
		if not player.dead and column >= pit[0] and column <= pit[1] and player.global_position.y > ArenaGen.surface_y(_cells, edge) + (float(pit[2]) - 1.0) * ArenaGen.TILE:
			player.take_damage(1000, false)


## Nothing here kills for where a wizard stands: only what strikes them does, and the stamina they have left.
func _on_player_hurt(_amount: int) -> void:
	pass


func _hold_the_giant() -> void:
	pass  # (it has a post of its own)


func _on_player_died() -> void:
	backs += 1
	MatchRecorder.event("gauntlet", {"event": "back", "backs": backs, "station": station, "column": int(player.global_position.x / ArenaGen.TILE), "seconds": snappedf(seconds, 0.1)})
	super()
	if is_instance_valid(rival) and not rival.dead:  # (one that was beaten stays beaten, as a broken wall stays broken)
		_place_rival.call_deferred()


func _process(delta: float) -> void:
	super(delta)
	if done:
		_since_done += delta
		if _since_done >= LOOK_AT_THE_TIME and ai_level == 0 and not _leaving:
			_leaving = true
			get_tree().change_scene_to_file(MENU)
		return
	if not _writing:
		return
	seconds += delta
	var column := player.global_position.x / float(ArenaGen.TILE)
	_watch_the_rival(column)
	var starts: Array = COURSE["starts"]
	while station + 1 < starts.size() and column >= float(starts[station + 1]) and not player.dead:
		station += 1
		MatchRecorder.event("gauntlet", {"event": "station", "station": station, "seconds": snappedf(seconds, 0.1)})


## The book at the end: the run is over, and its time is told.
func _on_portal_entered(body: Node2D) -> void:
	if body != player or done:
		return
	done = true
	MatchRecorder.event("gauntlet", {"event": "done", "seconds": snappedf(seconds, 0.1), "backs": backs})
	Sfx.cue("tutorial", "portal_enter")
	hud.set_title("Done in %d:%02d" % [int(seconds) / 60, int(seconds) % 60])
	player.movement_enabled = false
	finished.emit(seconds, backs)
