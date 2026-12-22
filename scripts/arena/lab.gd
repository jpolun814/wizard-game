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
const HEAL_PER_SECOND := 40.0
# seconds without a hit before health starts coming back, so damage can be seen
const HEAL_AFTER := 4.0

## The room on its own (not a network game) has a place for setting the level of the sparring room,
## on the left: the room is moved right to make room for it.
# how far right the rest of the room moves (three chunks wider, for the court)
const SHIFT := 18
# three for the court, and one more at the right end, for the stairs the book stands on
const EXTRA_CHUNKS := 4
## The waiting room's seed is one number on every machine: a cast's luck is made from it, so the
## person's machine and the server must agree (issue #5). Not drawn from Dice.fresh(): each process
## draws on its own.
const ROOM_SEED := 1
const SOLO_START_COL := -10   # where a person on their own starts
## The chant that sets the level of the sparring room: the portal to it stands at LEVEL_COL, and the
## words are listened for across LEVEL_COLS.
const PORTAL_HEIGHT := 40.0  # how high above the floor a portal stands, set in a wall
# which of the portal world's hues the level portal takes (PortalField.tint_of)
const LEVEL_TINT := 2
const LEVEL_COL := -37   # the left stone wall (the portal is set in it)
# the chant's page comes up here, beside the wall (the level can be said anywhere in the room)
const LEVEL_COLS := Vector2i(-35, -28)
## The waiting room and the spell lab have all seven familiars' bottles in a row, to try. They are
## endless: bonding uses none up (33_familiars.md).
## The bottles stand on a stone shelf at the height of the magic mirror's slab (owner, 2026-12-14:
## rule 10 is changed for these two rooms only). The slab is extended left to hold all seven, two
## columns apart. A wizard gets up to them by casting, so their height is not measured by jumps.
const SHELF_ROW := -3  # the top row of the slab, the same rows as the mirror's slab
const SHELF := Vector2i(20, 34)  # the first and last column of the slab's extension
const BOTTLE_COLS := [21, 23, 25, 27, 29, 31, 33]

## What the brains of this room are told about it, as a world tells them (see RoomScan): the map of
## the ways, and the gates and crossings in it. Kept up to date:
## when something that bars the way has gone, the map is made again.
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
var _touched := {}  # on the host, in a network game: the people who have touched the book
var _heal := 0.0
var _since_hurt := HEAL_AFTER
var _night: CanvasModulate
var _player_light: PointLight2D

var _scan: RoomScan
var _scan_wait := 0.0
var _scan_start := Vector2i.ZERO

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
	for col in range(_podium_col() - 5, _podium_col() + 6):
		heights[col - ArenaGen.FIRST_COL] = 0.0  # level ground for the stairs the pedestal stands on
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


## The waiting room of one person: the sparring court is there (a network game has the old room, and
## the match's level comes from the ratings).
## Every waiting room has the wide layout, on its own or in a network game (issue #57: the bonding
## check could not reach the mirror's platform in the narrow one).
func _wide_room() -> bool:
	return _scene_name() == "lab" and not state.plain_room



func _on_its_own() -> bool:
	return _scene_name() == "lab" and not Net.online() and not state.plain_room


func _enter_tree() -> void:
	MatchHost.hold_state(self)
	_widen()
	add_to_group(&"gate_source")


## The partner finds its way about the room as a wizard does in a world: the room reads itself once
## it is all there.
func _map_the_court(start: Vector2i) -> void:
	if _scan == null:
		read_room(start)


func read_room(start: Vector2i) -> void:
	_scan_start = start
	_scan = RoomScan.read(get_tree(), _cells, start)
	_scan.build_nav(nav, start)


func _watch_the_room(delta: float) -> void:
	if _scan == null:
		return
	_scan_wait -= delta
	if _scan_wait > 0.0:
		return
	_scan_wait = 0.5
	var again := RoomScan.read(get_tree(), _cells, _scan_start)
	if again.signature != _scan.signature:
		_scan = again
		_scan.build_nav(nav, _scan_start)


func crossings() -> Array[Dictionary]:
	return _scan.crossings if _scan != null else ([] as Array[Dictionary])


func closed_gates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if _scan == null:
		return out
	for gate in _scan.gates:
		if WorldGates.is_cleared(gate):
			continue
		out.append({"kind": gate["kind"], "outside": gate["outside"], "target": gate_target(gate),
			"entry": gate})
	return out


## The point of a gate to strike: the middle of the piece of it nearest the way in.
func gate_target(entry: Dictionary) -> Vector2:
	var best: Vector2 = Vector2(entry["outside"] * ArenaGen.TILE)
	var near := INF
	for node in entry.get("nodes", []):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			var point: Vector2 = node.global_position
			if node is RockWall:
				# (a tall wall is struck at its foot, within reach)
				point = Vector2((float(entry["first"]) + 0.5) * ArenaGen.TILE,
					maxf((float(node.columns[0]["top"]) + float(node.columns[0]["bottom"])) * 0.5,
					float(node.columns[0]["bottom"]) - 5.0) * ArenaGen.TILE)
			elif node is Bramble:
				point = node.planted_ground[node.planted_ground.size() / 2] + Vector2(0.0, -17.0)
				var cols: PackedVector2Array = node.planted_ground
				var wanted: float = float(entry["outside"].x) * ArenaGen.TILE
				for ground in cols:
					if absf(ground.x - wanted) < absf(point.x - wanted):
						point = ground + Vector2(0.0, -17.0)
			elif node is GasBank:
				point = node.box.get_center()
			var apart: float = absf(point.x - float(entry["outside"].x) * ArenaGen.TILE)
			if apart < near:
				near = apart
				best = point
	return best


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
	camera.reset_smoothing()
	WizardStatus.grant_unlimited(player, 1.0e9)  # nothing here costs stamina
	player.damaged.connect(func(_amount: int) -> void: _since_hurt = 0.0)
	ritual.seed_spoken.connect(_on_seed_spoken)
	ritual.level_spoken.connect(_on_level_spoken)
	if _scene_name() == "lab":
		_add_likeness_mark()
	_add_ponds()
	if _on_its_own():
		# The portal to the sparring room is always open: at the level said last, or level 1 before any is
		# said.
		_open_level_portal(maxi(int(GameSettings.get_value("wall_level")), 1))
	else:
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
	_place_bottles()
	if Net.dedicated:
		# the server has nobody to touch the book: the match begins when the people who joined have
		_touched[Net.my_id()] = true
		player.hide()
	if Net.online():
		Net.set_open(true)  # friends may join while the host is in the waiting room
		Net.roster_changed.connect(_meet_people)
		Net.styles_changed.connect(_wear_looks)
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
		if Net.server_drives:
			_share_target(mob, col)


## Under the dedicated server the server's dummies are the real ones: a person's machine shows them,
## with the health the server says (a person-hosted game keeps its own copies). The turret is a
## dummy too, but it shoots, so each machine keeps its own turret to show its shots (they harm no
## one there); only its health follows the server's, or it would take no harm on a screen that
## hits it.
func _share_target(mob: Mob, col: int) -> void:
	mob.name = "Target%d" % col
	if mob.kind != "turret":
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


## Walking into the portal goes to the sparring room, at the level it was opened at.
func _on_level_portal_entered(_portal: FieldPortal, body: Node2D, level: int) -> void:
	print("DBG entered by ", body.name, " monitoring ", _portal.monitoring, " x ",
		body.global_position.x, " portal ", _portal.global_position.x, " leaving ", _leaving)
	if body != player or _leaving:
		return
	_leaving = true
	state.sparring_level = level
	state.room_familiar = player.ledger.familiar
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
	ritual.level_listens = _on_its_own()  # a level can be said anywhere in this room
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
	if _on_its_own():
		_watch_the_level_zone()
	_watch_the_room(delta)
	if _mark != null and _making == null:
		_show_guide(_mark.is_near(player.center()))
	# Health comes back by itself a few seconds after a hit, so nothing here can end the visit.
	_since_hurt += delta
	if not heals_wounds or _since_hurt < HEAL_AFTER:
		return
	_heal += HEAL_PER_SECOND * delta
	if _heal >= 1.0 and not player.dead:
		player.heal(int(_heal))
		_heal -= int(_heal)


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


## The middle column of the stairs, in from the wall at the far end of the room.
func _podium_col() -> int:
	return gen.right_wall - 7


func _place_bottles() -> void:
	for k in Pages.SCHOOLS.size():
		var col: int = BOTTLE_COLS[k]
		var bottle := FamiliarBottle.new()
		bottle.school = Pages.SCHOOLS[k]
		bottle.endless = true
		bottle.name = "Bottle%d" % k  # the same on every machine
		# (on the slab: its top edge is SHELF_ROW's, so the bottle stands on it)
		bottle.home = Vector2(ArenaGen.column_x(col), SHELF_ROW * float(ArenaGen.TILE))
		bottle.rate = 0.0
		bottle.position = bottle.home
		add_child(bottle)


## The book stands on its stand at the far end of the room.
func _place_lectern() -> void:
	_lectern = Lectern.new()
	var far_right: bool = player.global_position.x < 0.0
	var col := _podium_col() if far_right else ArenaGen.LEFT_WALL + 3
	var floor_y := ArenaGen.surface_y(_cells, col)
	if far_right:
		# the pedestal stands on stairs, as in the cut-scene that follows
		add_child(Podium.new(ArenaGen.column_x(col), floor_y, true))
		floor_y -= Podium.TOP_ROWS * float(Podium.TILE)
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
	_leaving = true
	Sfx.cue("lab", "book_open", _lectern.global_position)
	if not Net.online():
		_go(state.next_seed)
		return
	player.movement_enabled = false
	if Net.is_host():
		_stepped_in(Library.rating())
	else:
		_stepped_in.rpc_id(1, Library.rating())
	if _waiting_for().size() > 0:
		hud.set_title("Waiting room\nWait for the others to touch the book")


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
	var who := multiplayer.get_remote_sender_id()
	_touched[who if who != 0 else Net.my_id()] = true
	_ratings[who if who != 0 else Net.my_id()] = clampf(rating, 1.0, float(BrainLevel.LEVELS))
	_start_if_all_in()


## On the host: once every person has touched the book, the match begins.
func _start_if_all_in() -> void:
	if _touched.is_empty() or not _waiting_for().is_empty():
		return
	if (Net.dedicated and Net.roster.filter(func(peer: int) -> bool:
			return peer != 0 and peer != Net.my_id()).is_empty()):
		return  # a server with nobody in the room does not begin a match
	Net.set_open(false)  # nobody joins a match under way
	# the wizards of the match play at the level of the people in it (their ratings, as the Library
	# keeps them)
	if not _ratings.is_empty():
		var total := 0.0
		for peer in _ratings:
			total += float(_ratings[peer])
		state.level = clampi(roundi(total / _ratings.size()), 1, BrainLevel.LEVELS)
	var seed_value := (state.next_seed if state.next_seed >= 0
		else Dice.fresh() % Incantation.seed_count())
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
	_tune(Incantation.seed_of(text))
	if Net.online() and not Net.is_host():
		_tune.rpc_id(1, Incantation.seed_of(text))
	hud.show_message("Touch the book to enter that world.", Color("#c8a8ff"))
	Sfx.cue("lab", "chant", player.center(), -6.0)


@rpc("any_peer", "call_remote", "reliable")
func _tune(seed_value: int) -> void:
	state.next_seed = seed_value


func _scene_name() -> String:
	return "lab"


## Where a person starts in the room: side by side, by seat.
func _start_for(peer_id: int) -> Vector2:
	var col := (SOLO_START_COL if _on_its_own() else START_COL) + 2 * maxi(Net.seat_of(peer_id), 0)
	return Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(_cells, col))


## The words at the top of the room. The host is told the address their friends type to join.
func _title() -> String:
	var lines := "Waiting room"
	if Net.online() and Net.is_host():
		var addresses := NetAddresses.local()
		if not addresses.is_empty():
			lines += "\nGive your friends this address: " + ", ".join(addresses)
	return lines


## Each person's likeness wears the wizard they chose. A likeness made before that choice arrived
## took a random look when it was made (see NetLooks.look_of), so it is dressed again here.
func _wear_looks() -> void:
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if wizard.human and wizard != player and wizard.is_likeness() and wizard.peer > 0:
			wizard.look = Net.looks.look_of(wizard.peer)
			wizard.palette = Net.looks.palette_of(wizard.peer)


## Everyone in the game stands in the room, and anyone who has left is gone from it.
func _meet_people() -> void:
	for peer in Net.roster:
		if peer != 0 and peer != Net.my_id() and get_node_or_null(WizardNet.name_for(peer)) == null:
			ArenaSpawns.add_person(self, peer, _start_for(peer))
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		# (under the dedicated server the server drives every person's wizard, so a person who has gone
		# leaves theirs here too: left standing it would go on being sent to those who stay)
		if (wizard.human and wizard != player and (wizard.is_likeness() or Net.netserver)
				and not Net.roster.has(wizard.peer)):
			wizard.queue_free()
			_touched.erase(wizard.peer)
	if Net.is_host():
		_start_if_all_in()  # the last one who had not walked in may have left the game
