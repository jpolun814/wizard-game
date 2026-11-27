class_name Lab
extends Arena

## The waiting room: the place before a run, where every spell can be tried. It is one long map with something to
## try each spell on: dummies that never fall, a turret that shoots, a pond, a pit of lava and a gap. You
## never run out of stamina or health, and the spellbook on its stand at the far right starts a real run when it is touched.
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
const HEAL_AFTER := 4.0  # seconds without a hit before health starts coming back, so damage can be seen

## The room on its own (not a network game) has two more places (owner, 2026-11-15). On the left, where the person starts, is a sparring court: a stone floor
## between a stone post and a tall wall with the nine crystals that set the level of the AI wizards (LevelWall), where a partner fights whoever stands on it. The
## rest of the room is moved right to make room for it. The book is at the far right end as ever.
const SHIFT := 18          # how far right the rest of the room moves (three chunks wider, for the court)
const EXTRA_CHUNKS := 4    # three for the court, and one more at the right end, for the stairs the book stands on
const COURT := Vector2i(-36, -12)   # the raised stone floor, with its slopes
const COURT_ROWS := 1.0           # how high the floor is raised
const COURT_GATE := -14            # the stone post at the way out of the court
const GATE_ROWS := 5
const TOWER := Vector2i(-36, -34)   # the wall the crystals are set in
const TOWER_ROWS := 12
const SECTION := Vector2i(-34, -16)   # first and last column of the court (the right one is a little inside the post): the partner fights back only once the player is well in it
const SPAR_COL := -24   # where the sparring partner stands
const SOLO_START_COL := -10   # where a person on their own starts: just outside the court

const SPAR_RESPAWN := 2.5
const WAKE_AFTER := 1.0   # seconds the player is in the court before the partner takes notice

var _lectern: Lectern
var _levels: LevelWall
var _partner: Wizard
var _partner_wait := 0.0
var _in_court := 0.0   # seconds the player has been in the court
var _ratings := {}  # on the host, in a network game: peer -> the rating of the person who has touched the book (the match's level comes from them)
var _making: LikenessPanel  # the wizard maker, while it is open
var _mark: LikenessMark  # its circle, in the waiting room only
var _chant_guide: LikenessGuide  # the page with its words, while the player stands on the circle
var _leaving := false
var _touched := {}  # on the host, in a network game: the people who have touched the book
var _heal := 0.0
var _since_hurt := HEAL_AFTER
var _night: CanvasModulate
var _player_light: PointLight2D

## What the brains of this room are told about it, as a world tells them (see RoomScan): the map of the ways, and the gates and crossings in it. Kept up to date:
## when something that bars the way has gone, the map is made again.
var nav := WorldNav.new()
var _scan: RoomScan
var _scan_wait := 0.0
var _scan_start := Vector2i.ZERO

## Whether lost maximum stamina grows back by itself. The tutorial turns this off, so a Necromancy spell's cost is seen and kept.
var heals_wounds := true


## The ground: flat, with a pit for lava, a gap and a pond's bed, each with gentle sides so it can be walked out of.
func _build_map() -> Variant:
	var heights := PackedFloat32Array()
	heights.resize(ArenaGen.right_wall - ArenaGen.FIRST_COL)
	_dig(heights, _at(LAVA), PIT_ROWS)
	_dig(heights, _at(GAP), GAP_ROWS)
	_dig(heights, _at(POND), PIT_ROWS)
	for col in range(_podium_col() - 5, _podium_col() + 6):
		heights[col - ArenaGen.FIRST_COL] = 0.0  # level ground for the stairs the pedestal stands on
	if _on_its_own():
		_dig(heights, COURT, -COURT_ROWS)
	var cells := ArenaGen.build(_rng, heights)
	if _on_its_own():
		_build_court(cells, heights)
	for col in range(_at(CEILING).x, _at(CEILING).y + 1):
		for row in [-3, -2]:
			cells[Vector2i(col, row)] = ArenaGen.STONE  # a slab overhead, for icicles to hang from
	return cells


## Stone for the court's floor, a post at the way out, and the tall wall of the crystals.
func _build_court(cells: Dictionary, heights: PackedFloat32Array) -> void:
	for col in range(COURT.x, COURT.y + 1):
		cells[Vector2i(col, _top_row(heights, col))] = ArenaGen.STONE
	for row in GATE_ROWS:
		cells[Vector2i(COURT_GATE, _top_row(heights, COURT_GATE) - 1 - row)] = ArenaGen.STONE
	for col in range(TOWER.x, TOWER.y + 1):
		for row in TOWER_ROWS:
			cells[Vector2i(col, _top_row(heights, col) - 1 - row)] = ArenaGen.STONE


## A stretch of the old room, moved to where it is in this one.
func _at(span: Vector2i) -> Vector2i:
	return span + Vector2i(SHIFT, SHIFT) if _on_its_own() else span


## The height of the floor you stand on in a column of the court (its top may be stone laid over the ground).
func _floor_y(col: int) -> float:
	for row in range(ArenaGen.GROUND_ROW - 8, ArenaGen.GROUND_ROW + ArenaGen.DEPTH):
		if _cells.has(Vector2i(col, row)):
			return float(row * ArenaGen.TILE)
	return float(ArenaGen.GROUND_ROW * ArenaGen.TILE)


## The row of the ground's top cell in a column, as ArenaGen will lay it.
func _top_row(heights: PackedFloat32Array, col: int) -> int:
	return roundi(ArenaGen.GROUND_ROW + heights[col - ArenaGen.FIRST_COL])


func _init() -> void:
	_widen()


## The room is wider than the others when it holds the court. A restart makes the new room before the old one leaves the tree (and puts the width
## back), so this is done again on entering the tree, or the pond comes out short and the stairs too near it.
func _widen() -> void:
	if _on_its_own():
		ArenaGen.chunk_count = ArenaGen.CHUNK_COUNT + EXTRA_CHUNKS
		ArenaGen.right_wall = ArenaGen.FIRST_COL + ArenaGen.CHUNK_WIDTH * ArenaGen.chunk_count


## The old room, with the dummies and without the court (the showcase scenarios try spells on the dummies at fixed places).
var hold_partner := false  # the checks of the AI put the partner where a drill needs it, and the room leaves it there
static var plain_room := false


## The waiting room of one person: the sparring court is there (a network game has the old room, and the match's level comes from the ratings).
func _on_its_own() -> bool:
	return _scene_name() == "lab" and not Net.online() and not plain_room


func _exit_tree() -> void:
	ArenaGen.chunk_count = ArenaGen.CHUNK_COUNT  # the other rooms are their usual width
	ArenaGen.right_wall = ArenaGen.FIRST_COL + ArenaGen.CHUNK_WIDTH * ArenaGen.CHUNK_COUNT


func _enter_tree() -> void:
	_widen()
	add_to_group(&"gate_source")


## The partner finds its way about the room as a wizard does in a world: the room reads itself once it is all there.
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
		out.append({"kind": gate["kind"], "outside": gate["outside"], "target": gate_target(gate), "entry": gate})
	return out


## The point of a gate to strike: the middle of the piece of it nearest the way in.
func gate_target(entry: Dictionary) -> Vector2:
	var best: Vector2 = Vector2(entry["outside"] * ArenaGen.TILE)
	var near := INF
	for node in entry.get("nodes", []):
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			var point: Vector2 = node.global_position
			if node is RockWall:
				point = Vector2((float(entry["first"]) + 0.5) * ArenaGen.TILE, maxf((float(node.columns[0]["top"]) + float(node.columns[0]["bottom"])) * 0.5, float(node.columns[0]["bottom"]) - 5.0) * ArenaGen.TILE)  # (a tall wall is struck at its foot, within reach)
			elif node is Bramble:
				point = node.planted_ground[node.planted_ground.size() / 2] + Vector2(0.0, -17.0)
				var cols: PackedVector2Array = node.planted_ground
				var wanted: float = float(entry["outside"].x) * ArenaGen.TILE
				for ground in cols:
					if absf(ground.x - wanted) < absf(point.x - wanted):
						point = ground + Vector2(0.0, -17.0)
			elif node is GasBank:
				point = node.box.get_center()
			elif node is Mob:
				point = node.center()
			var apart: float = absf(point.x - float(entry["outside"].x) * ArenaGen.TILE)
			if apart < near:
				near = apart
				best = point
	return best


## Pushes the ground down (or up, if rows is negative) between two columns, with a smooth slope into it at each end.
func _dig(heights: PackedFloat32Array, span: Vector2i, rows: float) -> void:
	for col in range(span.x, span.y + 1):
		var edge := mini(col - span.x, span.y - col)
		var t := clampf((edge + 0.5) / 3.0, 0.0, 1.0)
		heights[col - ArenaGen.FIRST_COL] = rows * t * t * (3.0 - 2.0 * t)


func _begin_encounter(camera: Camera2D) -> void:
	player.position = _start_for(Net.my_id())
	camera.reset_smoothing()
	player.grant_unlimited(1.0e9)  # nothing here costs stamina
	player.damaged.connect(func(_amount: int) -> void: _since_hurt = 0.0)
	ritual.seed_spoken.connect(_on_seed_spoken)
	if _scene_name() == "lab":
		_add_likeness_mark()
	_add_ponds()
	if _on_its_own():
		_add_sparring_section()  # (it takes the place of the dummies: a person on their own sets the level of the wizards of the match here)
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
	if Net.dedicated:
		_touched[Net.my_id()] = true  # the server has nobody to touch the book: the match begins when the people who joined have
		player.hide()
	if Net.online():
		Net.set_open(true)  # friends may join while the host is in the waiting room
		Net.roster_changed.connect(_meet_people)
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
	for entry in [["dummy", 16], ["dummy", 18], ["turret", 20], ["dummy", 25], ["dummy", 31], ["dummy", 33]]:
		var col: int = entry[1]
		var mob := add_mob(entry[0], Vector2(ArenaGen.column_x(col), ArenaGen.surface_y(_cells, col)))
		mob.facing = -1.0


## The wall of nine crystals, and a sparring partner at the level the wall shows.
func _add_sparring_section() -> void:
	_levels = LevelWall.new()
	add_child(_levels)
	var remembered := int(GameSettings.get_value("wall_level"))
	var start := clampi(remembered if remembered > 0 else roundi(Library.rating()), 1, BrainLevel.LEVELS)
	var face_x := float((TOWER.y + 1) * ArenaGen.TILE)  # the face of the tall wall that looks onto the court
	_levels.build(face_x, _floor_y(TOWER.y + 3), start, 1.0)
	BrainLevel.match_level = start
	_levels.chosen.connect(_on_level_chosen)
	_spawn_partner()


func _in_section() -> bool:
	return player.global_position.x >= ArenaGen.column_x(SECTION.x) and player.global_position.x <= ArenaGen.column_x(SECTION.y)


## Sets the sparring court right: the partner is whole and back at its place, whatever was cast in the court is gone, and the player has all their stamina.
func _reset_court() -> void:
	var left := ArenaGen.column_x(SECTION.x)
	var right := ArenaGen.column_x(SECTION.y)
	for group in ["lasting", "fires", "mobs", "shots", "rocks"]:
		for node: Node in get_tree().get_nodes_in_group(group):
			if node is Node2D and node != _partner and not (node is Wizard) and node.global_position.x >= left and node.global_position.x <= right:
				node.queue_free()
	_partner_wait = 0.0
	_spawn_partner()
	player.max_stamina = Wizard.MAX_STAMINA
	player.stamina = Wizard.MAX_STAMINA
	for status in [&"slow", &"wet", &"burning", &"oiled", &"root", &"daze"]:
		player._status.set_left(status, 0.0)
	hud.show_message("Court reset", Color(0.9, 0.9, 1.0))


func _on_level_chosen(level: int) -> void:
	BrainLevel.match_level = level
	GameSettings.set_value("wall_level", level)
	if _partner != null and is_instance_valid(_partner):
		_partner.brain.set_level(level)


var _told_reset := false  # the prompt for the court's reset key is shown once


func _spawn_partner() -> void:
	if _partner != null and is_instance_valid(_partner):
		_partner.queue_free()  # (never two)
	var feet := Vector2(ArenaGen.column_x(SPAR_COL), _floor_y(SPAR_COL))
	_partner = add_wizard(PartsLook.seeded_look(2024), feet)  # (its own look: not the player's)
	_partner.ledger = Ledger.new()
	_partner.ledger.learn_all()  # (the book is at the far end of the room, so nothing it casts can carry the player into it)
	_partner.nav = nav
	_partner.facing = 1.0
	_partner.brain.set_level(_levels.level)
	_partner.brain.dormant = true
	_map_the_court.call_deferred(Vector2i(floori(feet.x / ArenaGen.TILE), floori(feet.y / ArenaGen.TILE) - 1))


## The partner fights back only while the player is in its section; when the player leaves, it goes back to its place, whole again.
func _watch_the_partner(delta: float) -> void:
	if _levels == null or hold_partner:
		return
	if _partner == null or not is_instance_valid(_partner) or _partner.dead:
		_partner_wait += delta
		if _partner_wait >= SPAR_RESPAWN:
			_partner_wait = 0.0
			_spawn_partner()
		return
	var here := player.global_position.x >= ArenaGen.column_x(SECTION.x) and player.global_position.x <= ArenaGen.column_x(SECTION.y)
	if here and _in_court <= 0.0 and not _told_reset:
		_told_reset = true
		hud.show_message("Press R to reset the court", Color(0.9, 0.9, 1.0))
	_in_court = _in_court + delta if here else 0.0
	if _in_court >= WAKE_AFTER and _partner.brain.dormant:
		_partner.brain.dormant = false
	elif not here and not _partner.brain.dormant:
		_partner.brain.dormant = true
		_partner.wolf.end()  # (a wolf turns back only when it is struck: it must not wait for a blow nobody will give)
		_partner.golem.end()
		_partner.global_position = Vector2(ArenaGen.column_x(SPAR_COL), _floor_y(SPAR_COL))
		_partner.velocity = Vector2.ZERO
		_partner.max_stamina = Wizard.MAX_STAMINA
		_partner.stamina = Wizard.MAX_STAMINA


func _process(delta: float) -> void:
	super(delta)
	_watch_the_partner(delta)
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
		elif event.is_action_pressed("restart") and _levels != null and _in_section() and not hud.is_game_over():
			_reset_court()  # in the sparring court the restart key sets the court right again and does not leave the room
		elif event.is_action_pressed("restart") and not hud.is_game_over() and not Net.online():  # the room is shared in a network game
			get_tree().reload_current_scene()
	super(event)


## A glowing circle on top of the floating slab stands for the wizard maker: on it, the page with the words comes up.
func _add_likeness_mark() -> void:
	_mark = LikenessMark.new()
	var col := (_at(CEILING).x + _at(CEILING).y) / 2
	_mark.position = Vector2(ArenaGen.column_x(col), -3.0 * ArenaGen.TILE)  # the top of the slab
	add_child(_mark)
	ritual.likeness_listens = true
	ritual.likeness_spoken.connect(_open_likeness)


## The wizard maker is open beside the player, who walks and casts as they like: a stroke that starts on its plate is not a spell.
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
	return ArenaGen.right_wall - 7


## The book stands on its stand at the far end of the room.
func _place_lectern() -> void:
	_lectern = Lectern.new()
	var far_right: bool = player.global_position.x < 0.0
	var col := _podium_col() if far_right else ArenaGen.LEFT_WALL + 3
	var floor_y := ArenaGen.surface_y(_cells, col)
	if far_right:
		add_child(Podium.new(ArenaGen.column_x(col), floor_y, true))  # the pedestal stands on stairs, as in the cut-scene that follows
		floor_y -= Podium.TOP_ROWS * float(Podium.TILE)
	_lectern.position = Vector2(ArenaGen.column_x(col), floor_y)
	_lectern.add_to_group(&"exit_points")  # where a brain goes when there is nothing left to take
	_lectern.body_entered.connect(_on_book_touched)
	add_child(_lectern)
	hud.point_to_portal(_lectern)  # the arrow at the edge of the screen points at it


## Touching the book starts the cut-scene and the run: of a random world, or the one named by four words spoken earlier (Enter opens the box). In a
## network game the wizard waits at the book, and the cut-scene opens for everyone once every person has touched it.
func _on_book_touched(body: Node2D) -> void:
	if body != player or _leaving or ritual.visible:
		return
	_leaving = true
	Sfx.cue("lab", "book_open", _lectern.global_position)
	if not Net.online():
		_go(World.next_seed)
		return
	player.movement_enabled = false
	if Net.is_host():
		_stepped_in(Library.rating())
	else:
		_stepped_in.rpc_id(1, Library.rating())
	if _waiting_for().size() > 0:
		hud.set_title("Waiting room
Wait for the others to touch the book")


## Into the world, everyone at once. The world takes a few seconds to build, and the window cannot draw while it does: it goes dark first,
## so it reads as a wait and not a hang.
@rpc("authority", "call_remote", "reliable")
func _go(seed_value: int) -> void:
	World.next_seed = seed_value
	_leaving = true
	leave_network_scene()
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
	fade.tween_callback(get_tree().change_scene_to_file.bind(Intro.LOADING if (GameSettings.skip_opening() and not Net.online()) or Net.dedicated else "res://scenes/intro.tscn"))


## On the host: a person has touched the book. When the last one has, the match begins for everyone, in one world, from one seed.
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
	if Net.dedicated and Net.roster.filter(func(peer: int) -> bool: return peer != 0 and peer != Net.my_id()).is_empty():
		return  # a server with nobody in the room does not begin a match
	Net.set_open(false)  # nobody joins a match under way
	if not _ratings.is_empty():  # the wizards of the match play at the level of the people in it (their ratings, as the Library keeps them)
		var total := 0.0
		for peer in _ratings:
			total += float(_ratings[peer])
		BrainLevel.match_level = clampi(roundi(total / _ratings.size()), 1, BrainLevel.LEVELS)
	var seed_value := World.next_seed if World.next_seed >= 0 else Dice.fresh() % Incantation.seed_count()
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


## Four words of a world's name, typed into the ritual box, tune the book to that world. In a network game the host's book is the
## one that counts, so it is tuned there.
func _on_seed_spoken(text: String) -> void:
	_tune(Incantation.seed_of(text))
	if Net.online() and not Net.is_host():
		_tune.rpc_id(1, Incantation.seed_of(text))
	feedback("Touch the book to enter that world.", Color("#c8a8ff"))
	Sfx.cue("lab", "chant", player.center(), -6.0)


@rpc("any_peer", "call_remote", "reliable")
func _tune(seed_value: int) -> void:
	World.next_seed = seed_value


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
		var addresses := Net.local_addresses()
		if not addresses.is_empty():
			lines += "
Give your friends this address: " + ", ".join(addresses)
	return lines


## Everyone in the game stands in the room, and anyone who has left is gone from it.
func _meet_people() -> void:
	for peer in Net.roster:
		if peer != 0 and peer != Net.my_id() and get_node_or_null(Wizard.name_for(peer)) == null:
			add_person(peer, _start_for(peer))
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if wizard.human and wizard.is_likeness() and not Net.roster.has(wizard.peer):
			wizard.queue_free()
			_touched.erase(wizard.peer)
	if Net.is_host():
		_start_if_all_in()  # the last one who had not walked in may have left the game
