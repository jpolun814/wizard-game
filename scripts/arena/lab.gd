class_name Lab
extends Arena

## The waiting room: the place before a run, where every spell can be tried. It is one long map with
## something to
## try each spell on: dummies that never fall, a turret that shoots, a pond, a pit of lava and a
## gap. You
## never run out of stamina or health, and the spellbook on its stand at the far right starts a real
## run when it is touched.
## N turns night on and off (for flares and eclipses), and R puts the room back as it was.

const START_COL := -31
const LAVA := Vector2i(-24, -16)   # first and last column of the lava pit
const GAP := Vector2i(-11, -2)     # a dry pit to cross
const POND := Vector2i(3, 13)      # the pond
const CEILING := Vector2i(14, 20)   # an overhang for icicles
const PIT_ROWS := 3.0
const GAP_ROWS := 4.0
const NIGHT := Color(0.22, 0.2, 0.34)

## The room on its own (not a network game) has a place for setting the level of the sparring room,
## on the left: the room is moved right to make room for it.
# how far right the rest of the room moves (three chunks wider, for the court)
const SHIFT := 18
# three for the court, and one more at the right end, where the book stands
const EXTRA_CHUNKS := 4
## The waiting room's seed is one number on every machine: a cast's luck is made from it, so the
## person's machine and the server must agree (issue #5). Not drawn from Dice.fresh(): each process
## draws on its own.
const ROOM_SEED := 1
const SOLO_START_COL := -10   # where a person on their own starts
const LECTERN_REACH := 160.0  # server-side tolerance for a lagging client touching the book
## The chant that sets the level of the sparring room: the portal to it stands at LEVEL_COL, and the
## words are listened for across LEVEL_COLS.
const PORTAL_HEIGHT := 40.0  # how high above the floor a portal stands, set in a wall
# which of the portal world's hues the level portal takes (PortalField.tint_of)
const LEVEL_TINT := 2
const LEVEL_COL := -37   # the left stone wall (the portal is set in it)
# the chant's page comes up here, beside the wall (the level can be said anywhere in the room)
const LEVEL_COLS := Vector2i(-35, -28)
## The waiting room and the spell lab have all seven familiars' bells in a row, to try. They are
## endless: bonding uses none up (33_familiars.md).
## The bells stand on a stone shelf at the height of the magic mirror's slab (owner, 2026-12-14:
## rule 10 is changed for these two rooms only). The slab is extended left to hold all seven, two
## columns apart. A wizard gets up to them by casting, so their height is not measured by jumps.
const SHELF_ROW := -3  # the top row of the slab, the same rows as the mirror's slab
const SHELF := Vector2i(20, 34)  # the first and last column of the slab's extension
const BELL_COLS := [21, 23, 25, 27, 29, 31, 33]

## Whether lost maximum stamina grows back by itself. The tutorial turns this off, so a Necromancy
## spell's cost is seen and kept.
var heals_wounds := true


var _lectern: Lectern
var _level_portal: FieldPortal  # the portal to the sparring room, once a level has been said
# the page with the level words, while the player stands in the stretch that listens for them
var _level_guide: LikenessGuide
# on the host, in a network game: peer -> the rating of the person who has touched the book (the
# match's level comes from them)
var _ratings := {}
var _making: LikenessPanel  # the wizard maker, while it is open
var _mark: LikenessMark  # its circle, in the waiting room only
var _chant_guide: LikenessGuide  # the page with its words, while the player stands on the circle
var _leaving := false
# on a joiner's machine: what it has to tell the host, held until the host is in this room too
var _for_host: Array[Array] = []
var _touched := {}  # on the host, in a network game: the people who have touched the book
var _night: CanvasModulate
var _player_light: PointLight2D

## The ground: flat, with a pit for lava, a gap and a pond's bed, each with gentle sides so it can
## be walked out of.
func _init() -> void:
	nav = WorldNav.new()


func _build_map() -> Variant:
	var heights := PackedFloat32Array()
	heights.resize(gen.right_wall - ArenaGen.FIRST_COL)
	_dig(heights, _at(LAVA), PIT_ROWS)
	_dig(heights, _at(GAP), GAP_ROWS)
	_dig(heights, _at(POND), PIT_ROWS)
	for col in range(_book_col() - 5, _book_col() + 6):
		heights[col - ArenaGen.FIRST_COL] = 0.0  # level ground around the book's stand
	var cells := gen.build(_rng, heights)
	for col in range(_at(CEILING).x, _at(CEILING).y + 1):
		for row in [-3, -2]:
			cells[Vector2i(col, row)] = ArenaGen.STONE  # a slab overhead, for icicles to hang from
	for col in range(SHELF.x, SHELF.y + 1):
		for row in [SHELF_ROW, SHELF_ROW + 1]:
			cells[Vector2i(col, row)] = ArenaGen.STONE  # the mirror's slab, extended left
	return cells


## A stretch of the old room, moved to where it is in this one.
func _at(span: Vector2i) -> Vector2i:
	return span + Vector2i(SHIFT, SHIFT) if _wide_room() else span


## The waiting room is wider than the others (its own ground is the only one that is wider: see
## `gen`). A network game has the same room as one person does, so the same places and the same walk
## to them (the platform, the book and the overhang in `_build_map`).
func _widen() -> void:
	if _wide_room():
		gen.chunk_count = ArenaGen.CHUNK_COUNT + EXTRA_CHUNKS
		gen.right_wall = ArenaGen.FIRST_COL + ArenaGen.CHUNK_WIDTH * gen.chunk_count


## Every waiting room has the wide layout, on its own or in a network game (issue #57: the bonding
## check could not reach the mirror's platform in the narrow one).
func _wide_room() -> bool:
	return _scene_name() == "lab" and not state.plain_room


## Whether this waiting room displays the door to the local personal sparring room (#358).
func _has_sparring_door() -> bool:
	return _scene_name() == "lab" and not state.plain_room and not Net.dedicated


## The waiting room of one person, outside a network game.
func _on_its_own() -> bool:
	return _scene_name() == "lab" and not Net.online() and not state.plain_room


func _enter_tree() -> void:
	MatchHost.hold_state(self)
	_widen()


## The map of the ways an AI wizard finds its way about a room by, made from the ground the first
## time it is asked for. Only the flat rooms with an AI in them (sparring, duel) ask: nothing in
## them bars a way.
func map_room(start: Vector2i) -> void:
	if nav.size() > 0:
		return
	var low := Vector2i(1 << 30, 1 << 30)
	var high := Vector2i(-(1 << 30), -(1 << 30))
	for cell: Vector2i in _cells:
		low = Vector2i(mini(low.x, cell.x), mini(low.y, cell.y))
		high = Vector2i(maxi(high.x, cell.x), maxi(high.y, cell.y))
	var grid := TileGrid.new(high - low + Vector2i(1, 1))
	for cell: Vector2i in _cells:
		grid.put(cell - low, _cells[cell])
	nav.origin = low
	nav.build(grid, grid.size.y, {}, start - low)


## Pushes the ground down (or up, if rows is negative) between two columns, with a smooth slope into
## it at each end.
func _dig(heights: PackedFloat32Array, span: Vector2i, rows: float) -> void:
	for col in range(span.x, span.y + 1):
		var edge := mini(col - span.x, span.y - col)
		var t := clampf((edge + 0.5) / 3.0, 0.0, 1.0)
		heights[col - ArenaGen.FIRST_COL] = rows * t * t * (3.0 - 2.0 * t)


func _begin_encounter(camera: Camera2D) -> void:
	player.position = _start_for(Net.my_id())
	# a familiar bonded in the other room comes too (the room is a new scene, so its ledger is new);
	# set_familiar, not a plain assignment, so the AI's caches hear of it
	if state.room_familiar != "":
		player.ledger.set_familiar(state.room_familiar)
		state.room_familiar = ""
	(camera as GameCamera).snap()
	RoomCare.give(self, player)
	ritual.seed_spoken.connect(_on_seed_spoken)
	ritual.level_spoken.connect(_on_level_spoken)
	if _scene_name() == "lab":
		_add_likeness_mark()
	_add_ponds()
	if _has_sparring_door():
		# The portal to the local personal sparring room is always open: at the level said last,
		# or level 1 before any is said. Difficulty crystals set only the sparring partner (#358).
		_open_level_portal(maxi(int(GameSettings.get_value("wall_level")), 1))
	if not _on_its_own():
		_add_targets()
	_night = CanvasModulate.new()
	_night.color = NIGHT
	_night.visible = false
	_night.add_to_group("darkness")
	add_child(_night)
	add_child(Grade.new())  # the same color grade as every world
	_player_light = PointLight2D.new()
	Fx.lamp(_player_light)
	_player_light.texture_scale = 2.4
	_player_light.energy = 0.7
	_player_light.enabled = false
	player.add_child(_player_light)
	hud.set_title(_title())
	_place_lectern()
	_place_bells()
	if Net.dedicated:
		# the server holds no seat and has nobody to touch the book
		player.gone = true
		player.visible = false
		player.remove_from_group(&"wizards")
	if Net.online():
		Net.set_open(true)  # friends may join while the host is in the waiting room
		Net.roster_changed.connect(_meet_people)
		Net.styles_changed.connect(_wear_looks)
		Net.scenes_changed.connect(_tell_host_now)
		_meet_people()


## The pond and the pit of lava, each filling the hollow dug for it.
func _add_ponds() -> void:
	for entry in [[_at(POND), false], [_at(LAVA), true]]:
		var span: Vector2i = entry[0]
		var pond := Pond.new()
		pond.lava = entry[1]
		pond.width = (span.y - span.x + 1) * float(ArenaGen.TILE)
		pond.depth = PIT_ROWS * ArenaGen.TILE + 16.0
		pond.position = Vector2(span.x * float(ArenaGen.TILE), ArenaGen.GROUND_Y)
		pond.ground = _ground
		add_child(pond)


## Dummies to hit, and a turret to shoot at you.
func _add_targets() -> void:
	for entry in [["dummy", 16], ["dummy", 18], ["turret", 20], ["dummy", 25], ["dummy", 31],
		["dummy", 33]]:
		var col: int = entry[1]
		var mob := ArenaSpawns.add_mob(self, entry[0],
			Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(_cells, col)))
		mob.facing = -1.0
		if Net.online():
			_share_target(mob, col)


## Under the dedicated server all dummies and turrets are server-authoritative: clients show
## puppets that receive health, position, and turret shots from the server (#475 Phase C).
func _share_target(mob: Mob, col: int) -> void:
	mob.name = "Target%d" % col
	mob.puppet = not Net.is_host()
	mob.net_position = mob.global_position  # (they stand where they are put)
	var shown := MultiplayerSynchronizer.new()
	shown.name = &"Shown"
	var config := SceneReplicationConfig.new()
	config.add_property(NodePath(":hp"))
	config.property_set_replication_mode(NodePath(":hp"),
		SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	shown.replication_config = config
	# (told only to machines that are in this room: the server comes here first)
	shown.add_visibility_filter(func(peer: int) -> bool: return Net.is_here(peer))
	Net.scenes_changed.connect(shown.update_visibility)
	mob.add_child(shown)


## Opens the portal to the sparring room at the level said. A new level replaces the old portal.
func _open_level_portal(level: int) -> void:
	if _level_portal != null and is_instance_valid(_level_portal):
		_level_portal.queue_free()
	_level_portal = FieldPortal.new()
	_level_portal.lifetime = INF
	# Set into the wall: centered on its inner face, and drawn in front of the stone (a portal draws
	# behind the ground by default).
	_level_portal.position = Vector2(ArenaGen.column_x(LEVEL_COL) + ArenaGen.TILE * 0.5,
		ArenaGen.surface_y(_cells, LEVEL_COL + 1) - PORTAL_HEIGHT)
	_level_portal.z_index = 2
	# the portal world's own colors, one hue to a portal
	_level_portal.tint = PortalField.tint_of(LEVEL_TINT)
	# (it takes no one standing where the level is said, until they have stepped out of that zone)
	_level_portal.monitoring = not _in_level_zone()
	add_child(_level_portal)
	_level_portal.collision_mask = 4  # the person only, and not the foes
	_level_portal.entered.connect(_on_level_portal_entered.bind(level))
	_level_portal.open()
	# the arrow at the edge of the screen says what it is
	hud.point_to_level(_level_portal, _level_portal.tint)


## The person said a level: it is kept, and the portal to the sparring room opens at it.
func _on_level_spoken(level: int) -> void:
	GameSettings.set_value("wall_level", level)
	# the chime the crystals made
	Sfx.cue("level_wall", "chant",
		Vector2(ArenaGen.column_x(LEVEL_COL), ArenaGen.surface_y(_cells, LEVEL_COL + 1)), -8.0)
	_open_level_portal(level)


## Walking into the portal goes to the local personal sparring room, at the level it was opened
## at, cleanly leaving any lobby server slot until the player exits back (#358).
func _on_level_portal_entered(_portal: FieldPortal, body: Node2D, level: int) -> void:
	if body != player or _leaving:
		return
	_leaving = true
	state.sparring_level = level
	state.room_familiar = player.ledger.familiar
	if Net.online():
		state.rejoin_address = Net.last_address
		state.return_to_lobby = true
		Net.leave()
	else:
		state.rejoin_address = ""
		state.return_to_lobby = false
	host.go(Sparring.SCENE)


## The words are listened for, and the page with them shown, only while the player stands in the
## stretch that is the level's.
func _watch_the_level_zone() -> void:
	var here := _in_level_zone()
	# The portal takes no one standing where the level was said, until they have stepped out of that
	# zone.
	if (_level_portal != null and is_instance_valid(_level_portal) and not _level_portal.monitoring
			and not here):
		_level_portal.monitoring = true
	ritual.level_listens = _has_sparring_door()  # a level can be said anywhere in this room
	if here and _level_guide == null:
		_level_guide = LikenessGuide.new()
		_level_guide.heading = "Chant of the Levels"
		_level_guide.chant = " ".join(RitualInput.LEVEL_WORDS)
		_level_guide.lead = "Say one of these words to set the level:"
		add_child(_level_guide)
	elif not here and _level_guide != null:
		_level_guide.queue_free()
		_level_guide = null


func _in_level_zone() -> bool:
	var x := player.global_position.x
	return (x >= ArenaGen.column_x(LEVEL_COLS.x) - ArenaGen.TILE * 0.5
			and x <= ArenaGen.column_x(LEVEL_COLS.y) + ArenaGen.TILE * 0.5)


func _process(delta: float) -> void:
	super(delta)
	if _has_sparring_door():
		_watch_the_level_zone()
	if _mark != null and _making == null:
		_show_guide(_mark.is_near(player.center()))


## Nothing here can end the visit: whoever falls is on their feet again at once.
func _on_player_died() -> void:
	player.revive.call_deferred()


func _input(event: InputEvent) -> void:
	if not ritual.visible:
		if event.is_action_pressed("night_toggle"):
			_night.visible = not _night.visible
			_player_light.enabled = _night.visible
		# the room is shared in a network game
		elif event.is_action_pressed("restart") and not hud.is_game_over() and not Net.online():
			host.reload()
	super(event)


## A glowing circle on top of the floating slab stands for the wizard maker: on it, the page with
## the words comes up.
func _add_likeness_mark() -> void:
	_mark = LikenessMark.new()
	var col := (_at(CEILING).x + _at(CEILING).y) / 2
	_mark.position = Vector2(ArenaGen.column_x(col), -3.0 * ArenaGen.TILE)  # the top of the slab
	add_child(_mark)
	ritual.likeness_listens = true
	ritual.likeness_spoken.connect(_open_likeness)


## The wizard maker is open beside the player, who walks and casts as they like: a stroke that
## starts on its plate is not a spell.
func _visible_hud_rects() -> Array[Rect2]:
	var rects := super()
	if _making != null:
		rects.append(_making.plate_rect())
	return rects


## The page with the words comes up while the player is on the circle, and goes when they leave it.
func _show_guide(wanted: bool) -> void:
	if wanted and _chant_guide == null:
		_chant_guide = LikenessGuide.new()
		add_child(_chant_guide)
	elif not wanted and _chant_guide != null:
		_chant_guide.queue_free()
		_chant_guide = null


## The wizard maker opens beside the person, who goes on walking and casting while it is open.
func _open_likeness() -> void:
	if _making != null:
		return
	Sfx.cue("lab", "chant", player.center(), -6.0)
	_making = LikenessPanel.new()
	_making.wizard = player
	_show_guide(false)
	_making.closed.connect(func() -> void: _making = null)
	add_child(_making)


## The column the book stands in, in from the wall at the far end of the room.
func _book_col() -> int:
	return gen.right_wall - 7


func _place_bells() -> void:
	for k in Pages.SCHOOLS.size():
		var col: int = BELL_COLS[k]
		var bell := FamiliarBell.new()
		bell.school = Pages.SCHOOLS[k]
		bell.endless = true
		bell.name = "Bell%d" % k  # the same on every machine
		# (on the slab: its top edge is SHELF_ROW's, so the bell stands on it)
		bell.home = Vector2(ArenaGen.column_x(col), SHELF_ROW * float(ArenaGen.TILE))
		bell.rate = 0.0
		bell.position = bell.home
		add_child(bell)


## The book stands on its stand at the far end of the room.
func _place_lectern() -> void:
	_lectern = Lectern.new()
	var far_right: bool = player.global_position.x < 0.0
	var col := _book_col() if far_right else ArenaGen.LEFT_WALL + 3
	var floor_y := ArenaGen.surface_y(_cells, col)
	_lectern.position = Vector2(ArenaGen.column_x(col), floor_y)
	_lectern.add_to_group(&"exit_points")  # where a brain goes when there is nothing left to take
	_lectern.body_entered.connect(_on_book_touched)
	add_child(_lectern)
	hud.point_to_portal(_lectern)  # the arrow at the edge of the screen points at it


## Touching the book starts the cut-scene and the run: of a random world, or the one named by four
## words spoken earlier (Enter opens the box). In a
## network game the wizard waits at the book, and the cut-scene opens for everyone once every person
## has touched it.
func _on_book_touched(body: Node2D) -> void:
	if body != player or _leaving or ritual.visible:
		return
	Sfx.cue("lab", "book_open", _lectern.global_position)
	if not Net.online():
		_leaving = true
		_go(state.next_seed)
		return
	if Net.is_host():
		_leaving = true
		player.movement_enabled = false
		_stepped_in(Library.rating())
		if _waiting_for().size() > 0:
			hud.set_title("Waiting room\nWait for the others to touch the book")
	else:
		# Wait for the server's confirmation before freezing movement so 1-RTT lag past
		# LECTERN_REACH cannot soft-lock the player (#475).
		_tell_host(&"_stepped_in", [0.0])


## Server confirmation that this client's lectern touch was accepted (or rejected).
@rpc("authority", "call_remote", "reliable")
func _ready_ack(accepted: bool, waiting_count: int) -> void:
	if not accepted:
		return
	_leaving = true
	player.movement_enabled = false
	if waiting_count > 0:
		hud.set_title("Waiting room\nWait for the others to touch the book")


## Tells the host what this person did in the room. After a match the host may be the last one back,
## and a room it has not loaded yet hears nothing, so what is said is kept until it is in.
func _tell_host(method: StringName, args: Array) -> void:
	_for_host.append([method] + args)
	_tell_host_now()


func _tell_host_now() -> void:
	if Net.is_here(1):
		for told: Array in _for_host:
			callv(&"rpc_id", [1] + told)
		_for_host.clear()


## The waiting room takes the fixed seed, so every machine in a network game has the same luck
## (see ROOM_SEED). The sparring room (a lab too) keeps a fresh seed, as before: its rival must not
## repeat one fixed luck.
func _seed_of_place() -> int:
	if _scene_name() == "lab":
		return ROOM_SEED
	return Dice.fresh()


## Into the world, everyone at once. The world takes a few seconds to build, and the window cannot
## draw while it does: it goes dark first,
## so it reads as a wait and not a hang.
@rpc("authority", "call_remote", "reliable")
func _go(seed_value: int) -> void:
	state.next_seed = seed_value
	_leaving = true
	MatchHost.leave_network_scene()
	var cover := CanvasLayer.new()
	cover.layer = 100
	var black := ColorRect.new()
	black.color = Color(0, 0, 0, 0)
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.add_child(black)
	add_child(cover)
	var fade := create_tween()
	fade.tween_interval(0.25)
	fade.tween_property(black, "color:a", 1.0, 0.4)
	fade.tween_interval(0.15)
	fade.tween_callback(host.go.bind(Intro.LOADING if (GameSettings.skip_opening()
		and not Net.online()) or Net.dedicated else "res://scenes/intro.tscn"))


## On the host: a person has touched the book. When the last one has, the match begins for everyone,
## in one world, from one seed.
@rpc("any_peer", "call_remote", "reliable")
func _stepped_in(rating: float) -> void:
	if not Net.is_host():
		return
	var who := multiplayer.get_remote_sender_id()
	if Net.dedicated and who > 0 and not Net.abuse.allow_rpc(
		who, "stepped_in", Time.get_ticks_msec(), 8, 2000
	):
		var uid := String(Net.connections[who]["uuid"]) if Net.connections.has(who) else str(who)
		Net.event_log.record("rate_limited", {"uuid": uid, "rpc": "stepped_in"})
		return
	if Net.dedicated and who != 0:
		var wname := WizardNet.name_for(who)
		var wizard := get_node_or_null(wname) as Wizard if wname != "" else null
		if (wizard == null or wizard.dead or _lectern == null
				or wizard.global_position.distance_to(_lectern.global_position) > LECTERN_REACH):
			_ready_ack.rpc_id(who, false, -1)
			return
	_touched[who if who != 0 else Net.my_id()] = true
	if who != 0:
		_ready_ack.rpc_id(who, true, _waiting_for().size())
	if Net.dedicated:
		# the dedicated server never trusts a client-reported rating (#352)
		_start_if_all_in()
		return
	if is_finite(rating):  # (clampf lets NAN through, and it would spoil the level of the match)
		_ratings[who if who != 0 else Net.my_id()] = clampf(rating, 1.0, float(BrainLevel.LEVELS))
	_start_if_all_in()


## On the host: once every person has touched the book, the match begins.
func _start_if_all_in() -> void:
	if _leaving or _touched.is_empty() or not _waiting_for().is_empty():
		return
	if (Net.dedicated and Net.roster.filter(func(peer: int) -> bool:
			return peer > 0).is_empty()):
		return  # a server with nobody in the room does not begin a match
	Net.set_open(false)  # nobody joins a match under way
	# on the dedicated server, the match AI level comes from the average server-side rating of
	# everyone in the room (#358); among friends, from the reported ratings (#352)
	if Net.dedicated:
		state.level = NetRatings.match_ai_level(Net.connections, Net.roster)
	elif not _ratings.is_empty():
		var total := 0.0
		for peer in _ratings:
			total += float(_ratings[peer])
		state.level = clampi(roundi(total / _ratings.size()), 1, BrainLevel.LEVELS)
	var fixed_seed := Net.server_seed() if Net.dedicated else -1
	var seed_value := (fixed_seed if fixed_seed >= 0
		else (state.next_seed if state.next_seed >= 0
		else Dice.fresh() % Incantation.seed_count()))
	for peer in Net.peers_here():
		_go.rpc_id(peer, seed_value)
	_go(seed_value)


## The people who have not touched the book yet.
func _waiting_for() -> Array[int]:
	var out: Array[int] = []
	for peer in Net.roster:
		if peer != 0 and not _touched.has(peer):
			out.append(peer)
	return out


## Four words of a world's name, typed into the ritual box, tune the book to that world. In a
## network game the host's book is the
## one that counts, so it is tuned there.
func _on_seed_spoken(text: String) -> void:
	if Net.online():
		# the dedicated server picks the world (#352)
		hud.show_message("The server picks the next world.", Color("#c8a8ff"))
		return
	_tune(Incantation.seed_of(text))
	hud.show_message("Touch the book to enter that world.", Color("#c8a8ff"))
	Sfx.cue("lab", "chant", player.center(), -6.0)


@rpc("any_peer", "call_remote", "reliable")
func _tune(seed_value: int) -> void:
	if Net.dedicated and multiplayer.get_remote_sender_id() != 0:
		return  # the dedicated server decides which world is picked (#352)
	state.next_seed = seed_value


func _scene_name() -> String:
	return "lab"


## Where a person starts in the room: side by side, by seat.
func _start_for(peer_id: int) -> Vector2:
	var col := (SOLO_START_COL if _on_its_own() else START_COL) + 2 * maxi(Net.seat_of(peer_id), 0)
	return Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(_cells, col))


## The words at the top of the room. Shows a small offline notice when running on the local
## loopback fallback server (#358).
func _title() -> String:
	var lines := "Waiting room"
	if Net.offline_fallback:
		lines += "\nOffline with AI"
	elif Net.online() and Net.is_host():
		var addresses := NetAddresses.local()
		if not addresses.is_empty():
			lines += "\nGive your friends this address: " + ", ".join(addresses)
	return lines


## Every other person's wizard, and a dedicated server's own, wears the look chosen for it. One
## made before that choice arrived took a random look (see NetLooks.look_of), so it is dressed again
## here. (On the dedicated server too, where they are no likenesses: it drives them, and everyone is
## sent what it has them wear.)
func _wear_looks() -> void:
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if wizard == player:
			continue
		if Net.is_host():
			if wizard.peer > 0 and wizard.name == WizardNet.name_for(wizard.peer):
				wizard.look = Net.looks.look_of(wizard.peer)
		else:
			var wname := String(wizard.name)
			if wname.begins_with("Seat"):
				var seat_idx := wname.substr(4).to_int()
				wizard.look = Net.looks.look_of_seat(seat_idx)


## Everyone in the game stands in the room, and anyone who has left is gone from it.
func _meet_people() -> void:
	if Net.is_host():
		# Remove departed wizards immediately so their Seat<k> names are free before shifting.
		for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
			if (wizard.human and wizard != player and wizard.peer > 0
					and not Net.roster.has(wizard.peer)):
				var old_name := String(wizard.name)
				_bonds_done.erase(old_name)
				if wizard.get_parent() == self:
					remove_child(wizard)
				wizard.queue_free()
				_touched.erase(wizard.peer)
				_ratings.erase(wizard.peer)
		# Pass through temporary unique names so swapping or shifting Seat<k> never collides.
		var renamed: Array[Array] = []
		var old_bonds := {}
		for seat in Net.roster.size():
			var peer := Net.roster[seat]
			if peer <= 0:
				continue
			var seat_name := WizardNet.name_for_seat(seat)
			var existing := _find_by_peer(peer)
			if existing != null and existing.name != seat_name:
				var prev := String(existing.name)
				if _bonds_done.has(prev):
					old_bonds[seat_name] = _bonds_done[prev]
					_bonds_done.erase(prev)
				existing.name = "__seat_shift_%d" % peer
				renamed.append([existing, seat_name])
		for pair: Array in renamed:
			(pair[0] as Wizard).name = pair[1]
		for seat_name: String in old_bonds:
			var bond: Dictionary = old_bonds[seat_name]
			bond["wizard"] = seat_name
			_bonds_done[seat_name] = bond
		for seat in Net.roster.size():
			var peer := Net.roster[seat]
			if peer <= 0:
				continue
			if _find_by_peer(peer) == null:
				var person := ArenaSpawns.add_person(self, peer, _start_for(peer), seat)
				RoomCare.give(self, person)
				person.died.connect(person.revive, CONNECT_DEFERRED)
		_start_if_all_in()  # the last one who had not walked in may have left the game
		return
	# Client: spawn Seat<k> placeholders for other occupied seats (no peer IDs revealed).
	var my_seat := Net.my_seat
	# Remote placeholders are spawned with peer_id = 0 (human = false), so match them by Seat<k>.
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if wizard == player:
			continue
		var wname := String(wizard.name)
		if wname.begins_with("Seat"):
			var seat_idx := wname.substr(4).to_int()
			if (seat_idx == my_seat or seat_idx >= Net.seat_states.size()
					or Net.seat_states[seat_idx] == 0):
				if wizard.get_parent() == self:
					remove_child(wizard)
				wizard.queue_free()
	if my_seat >= 0:
		player.name = WizardNet.name_for_seat(my_seat)
	for seat in Net.seat_states.size():
		if seat == my_seat or Net.seat_states[seat] == 0:
			continue
		var seat_name := WizardNet.name_for_seat(seat)
		if get_node_or_null(NodePath(seat_name)) == null:
			var person := ArenaSpawns.add_person(self, 0, _start_for_seat(seat), seat)
			person.set_multiplayer_authority(1)


func _find_by_peer(peer: int) -> Wizard:
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if wizard.peer == peer:
			return wizard
	return null


func _start_for_seat(seat: int) -> Vector2:
	var col := (SOLO_START_COL if _on_its_own() else START_COL) + 2 * maxi(seat, 0)
	return Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(_cells, col))
