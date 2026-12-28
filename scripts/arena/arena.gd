class_name Arena
extends Node2D


## Arena: the map, the player,
## fast spells, rituals and the spellbook.

# a wizard has read something new (the names rise beside them)
signal page_taken(reader: Wizard, names: Array)

const MOB_SCENE := preload("res://scenes/mob.tscn")
const WIZARD_SCENE := ArenaSpawns.WIZARD_SCENE
const TILE := ArenaGen.TILE

var host: MatchHost  # what shows the scene, and carries a match from scene to scene (see MatchHost)
var gen := ArenaGen.new()  # the shape of this scene's ground (see ArenaGen)
var nav: WorldNav  # the ways about this scene on foot, where it has them
var recorder: MatchRecorder  # the match log of this world, while one is written (see MatchRecorder)
var perf: PerfRecorder  # and the performance log beside it
# what the match carries from world to world (the host's; a scene run alone has one of its own)
var state: MatchState

var caster: Caster
var ritual: RitualInput
var spellbook: Spellbook
var hud: Hud
# the cast of color the world is seen through (see Grade), the same for anything that shows a second
# view of it
var grade_biome := ""
# the world is seen without color (the graveyard), and so is anything that shows a second view of it
var grayed := false
var insight := InsightTip.new(self)  # the hover tooltip Insight shows over an enemy
## The minimap is hidden until its chant brings it into view. Health and stamina are always shown.
var revealed := {"minimap": false, "insight": false, "scrying_eye": false}
var reveal := RevealNet.new()  # what the server tells a person of rivals (see RevealNet)
var things := ThingNet.new()  # keeps what spells leave standing the same on every machine
var debug_panel: DebugPanel  # F1 opens it: buttons that summon enemies for testing
var spawner := SpellSpawner.new(self)  # what each spell makes
var casts := CastSpawn.new(self)  # how a cast reaches the machines the dedicated server plays for
var standing := StandingCasts.new(self)  # and how one who comes in late is shown them
var rituals := Rituals.new(self)  # the chants

var casting := Casting.new(self)  # what happens when a stroke has been read
# true when the ground is tiles all the way, as in a generated world; set by _build_map
var tiled_ground := false
# the part of the world a screen may show: the camera's limits (see Interest)
var view_limits := Rect2()

var _lights: Array = []  # (see lights_now)
var _lights_frame := -1000
var _hidden_by_user := {}  # modules the player manually clicked to hide
var _minimap: Minimap
var _eye: ScryingEye  # the window of the Chant of the Scrying Eye, bottom right
var _rng := RandomNumberGenerator.new()
var _cells: Variant = {}  # the generated arena's tiles: a Dictionary (see ArenaGen) or a TileGrid
var _ground: Terrain


# familiar bonds made in this room (the host's list, sent to a machine that comes in late), and the
# bells already bonded on this machine (a bond is applied once)
var _bonds_done: Array = []
var _applied_bonds := {}
# the host's count of bonds, so each bond has an id of its own (an endless bell is bonded again)
var _bond_serial := 0
# the pickup names already read here: a read is counted once on each machine, however many messages
# carry it
var _applied_reads := {}
var _told_peers: Array[int] = []      # the machines already told of the bonds
@onready var player: Wizard = $Player


## The scene a node stands in, found by going up from it: nothing when it stands in none.
static func of(node: Node) -> Arena:
	var up := node
	while up != null:
		if up is Arena:
			return up as Arena
		up = up.get_parent()
	return null


## Every point light in this scene, looked for again every `every` physics frames (the search walks
## the whole scene, and every wizard's eyes ask).
func lights_now(every: int) -> Array:
	var frame := Engine.get_physics_frames()
	if frame - _lights_frame >= every or frame < _lights_frame:
		_lights_frame = frame
		_lights = find_children("*", "PointLight2D", true, false)
	return _lights


func _ready() -> void:
	for step: Callable in _build_steps():
		step.call()
	if Net.online():
		await _join_network()


## What makes the scene, in order. An arena runs them all at once; a world under the loading screen
## runs one a frame (see World).
func _build_steps() -> Array[Callable]:
	var steps: Array[Callable] = [_enter]
	steps.append_array(_map_steps())
	steps.append(_raise_scenery)
	steps.append_array(_ground_steps())
	steps.append_array([_frame_view, _add_hud, _add_hands, _add_records, _add_books])
	steps.append_array(_encounter_steps())
	return steps


func _enter() -> void:
	add_child(casts)
	add_child(standing)
	add_child(reveal)
	add_child(things)
	MatchHost.hold_state(self)
	if Net.online():
		# In a network game each wizard is named after the machine that drives it, so it is at the same
		# path on every machine.
		player.name = WizardNet.name_for(Net.my_id())
		if Net.server_drives and not Net.is_host():
			# under --netserver this machine's person is named by its peer id, and the server drives it
			# (see WizardPredict); the server's own arena has no person of its own to set
			player.peer = Net.my_id()
			player.set_multiplayer_authority(1)
	player.look = Net.looks.look_of(Net.my_id())
	# A new random arena each run, in the level's land. Build it before anything that reads the
	# terrain.
	state.dice.begin(_seed_of_place())
	_rng = state.dice.of(["arena"])


func _map_steps() -> Array[Callable]:
	return [_lay_map]


func _lay_map() -> void:
	_cells = _build_map()
	Music.play_for(_music_place())


func _ground_steps() -> Array[Callable]:
	return [_raise_ground]


func _raise_scenery() -> void:
	var biome := _biome()
	var backdrop := Backdrop.new()
	add_child(backdrop)
	move_child(backdrop, 0)
	backdrop.build(ArenaGen.BIOMES[biome]["backdrop"], _backdrop_ground_y())


func _outlines() -> Dictionary:
	return {}


func _raise_ground() -> void:
	var biome := _biome()
	_ground = Terrain.new()
	_ground.name = &"Ground"  # (the same on every machine: see Terrain.dug)
	_ground.gen = gen
	_ground.tiled = tiled_ground
	add_child(_ground)
	move_child(_ground, 1)
	_ground.outlines = _outlines()
	_ground.build(_cells, biome)


func _camera() -> Camera2D:
	return player.get_node("Camera2D")


func _frame_view() -> void:
	# The camera follows the player but never shows past the walls at either end of the map.
	var camera := _camera()
	if gen.world_size.x > 0:
		camera.limit_left = 0
		camera.limit_top = 0
		camera.limit_right = gen.world_size.x * TILE
		camera.limit_bottom = gen.world_size.y * TILE
	else:
		camera.limit_left = ArenaGen.LEFT_WALL * TILE + TILE / 2
		camera.limit_right = (gen.right_wall + 1) * TILE - TILE / 2
		# the ground ends here; never look below it
		camera.limit_bottom = (ArenaGen.GROUND_ROW + ArenaGen.DEPTH) * TILE
	# what a screen here may show, kept for the server's own sums (it has no camera: see Interest)
	view_limits = Rect2(Vector2(camera.limit_left, camera.limit_top),
		Vector2(camera.limit_right - camera.limit_left, camera.limit_bottom - camera.limit_top))


func _add_hud() -> void:
	add_child(Elements.new())  # the laws of fire and water (see Elements)
	hud = preload("res://scenes/hud.tscn").instantiate()
	hud.player = player
	hud.host = host
	add_child(hud)
	_build_overlays()


func _add_hands() -> void:
	caster = Caster.new()
	# under --netserver the server casts this machine's person's strokes; here they are only drawn
	caster.casts = SpellTargets.decides()
	caster.predicts = not caster.casts
	add_child(caster)
	add_child(Minds.new())  # the brains think before anything moves (see Minds)
	caster.cast_resolved.connect(casting.by_person)
	player.cast_broken.connect(casting.broken)
	caster.misfired.connect(casting.misfire)
	caster.ground_check = _is_ground_at

	ritual = RitualInput.new()
	add_child(ritual)
	player.damaged.connect(_on_player_damaged)


func _add_records() -> void:
	# every wizard and everything in the world, and the person's hands, for reading a match afterwards
	# (see MatchRecorder)
	MatchRecorder.attach(self)
	# how the game ran, frame by frame, beside that match log (see PerfRecorder)
	PerfRecorder.attach(self)
	player.died.connect(_on_player_died)


func _add_books() -> void:
	spellbook = Spellbook.new()
	add_child(spellbook)
	debug_panel = DebugPanel.new()
	debug_panel.arena = self
	add_child(debug_panel)


func _encounter_steps() -> Array[Callable]:
	return [func() -> void: _begin_encounter(_camera())]


func _join_network() -> void:
	WizardNet.share(player)
	# (before the others hear we are here: the host's word to begin finds it)
	await _hold_start()
	Net.enter_scene(_scene_name())  # only now is anything about this scene sent here
	Net.scenes_changed.connect(_peers_changed)
	_peers_changed()


func _exit_tree() -> void:
	Library.flush()
	MatchHost.leave_network_scene()


## In a network game, a world waits for everyone (see StartHold). The waiting room does not.
func _hold_start() -> void:
	pass


## What this scene is called in a network game: each machine says which one it is in (see
## Net.enter_scene).
func _scene_name() -> String:
	return "arena"


## A page has been found: the book takes it in.
func _on_page_found(_page: String) -> void:
	spellbook.refresh()  # (the names rise beside the wizard as each page arrives: see PageFlight)


## A wizard reads the page it stands under. In a network game the host says who gets each page, so
## two never read the same one: a
## person on another machine asks it, and the page is read on every machine once it answers.
func read_page(pickup: PagePickup, wizard: Wizard) -> void:
	# a familiar's bell is bonded, not read: the same Tab, and the same host decides (see _bond)
	if pickup is FamiliarBell:
		_bond(pickup as FamiliarBell, wizard)
		return
	if Net.online() and not Net.is_host():
		_ask_to_read.rpc_id(1, String(pickup.name))
		return
	# a pickup is read once: a second ask for it, before the first read has freed it, draws nothing
	if _applied_reads.has(String(pickup.name)):
		return
	# the pages travel with the read, one name per copy: a sealed pickup has no pages of its own,
	# so the host draws them now, leaning to the reader's familiar (see WorldPages.draw)
	var carried: Array = pickup.pages_here()
	if pickup.drawn_on_read():
		carried = (self as World).pages.draw(pickup, wizard.ledger)
	_page_read(String(pickup.name), String(wizard.name), carried)
	Net.send(self, &"_page_read", [String(pickup.name), String(wizard.name), carried])


## On the host: a person on another machine asks to read a page. Someone else may have read it
## first. The dedicated server is asked nothing: it reads their Tab in the record of the tick (see
## WizardHand.read_underfoot), and what a client says of itself decides nothing there.
@rpc("any_peer", "call_remote", "reliable")
func _ask_to_read(pickup_name: String) -> void:
	if Net.server_drives:
		return
	var asker := get_node_or_null(WizardNet.name_for(multiplayer.get_remote_sender_id())) as Wizard
	var pickup := get_node_or_null(NodePath(pickup_name)) as PagePickup
	if (asker == null or asker.dead or pickup == null or pickup.is_queued_for_deletion()
			or not pickup.gives(asker.ledger)):
		return
	read_page(pickup, asker)


## A wizard sacrifices a spell or chant from its book (and all of its copies) into the void for a
## flat +10 max stamina heal. In a network game, the host validates and broadcasts it.
func sacrifice_page(wizard: Wizard, page: String) -> void:
	if wizard == null or wizard.dead or wizard.ledger.everything or not wizard.ledger.knows(page):
		return
	if Net.online() and not Net.is_host():
		_ask_to_sacrifice.rpc_id(1, page)
		return
	_page_sacrificed(String(wizard.name), page)
	Net.send(self, &"_page_sacrificed", [String(wizard.name), page])


@rpc("any_peer", "call_remote", "reliable")
func _ask_to_sacrifice(page: String) -> void:
	var asker := get_node_or_null(WizardNet.name_for(multiplayer.get_remote_sender_id())) as Wizard
	if asker == null or asker.dead or asker.ledger.everything or not asker.ledger.knows(page):
		return
	sacrifice_page(asker, page)


@rpc("authority", "call_remote", "reliable")
func _page_sacrificed(wizard_name: String, page: String) -> void:
	var wizard := get_node_or_null(NodePath(wizard_name)) as Wizard
	if wizard == null or wizard.dead:
		return
	var removed := wizard.ledger.sacrifice(page)
	if removed <= 0:
		return
	wizard.mending.give_at_once(Ledger.SACRIFICE_HEAL)
	Sfx.cue("spellbook", "book_close", wizard.center(), -4.0)
	if self is World and (self as World).void_portal != null:
		(self as World).void_portal.add_to_void(page, removed)
	MatchRecorder.event(self, "sacrifice",
		{"id": wizard.get_instance_id(), "page": page, "copies": removed})
	if wizard == player and spellbook != null:
		spellbook.refresh()


## A machine that has come into this scene is told what stands in it (see StandingCasts) and, by the
## host, the bonds made in it. No page is read, and nothing is left by the fallen, before a machine
## comes: a match's world is held until everyone on the roster is in it (see StartHold), nobody is
## let in once a match has begun (Net.set_open), and the waiting room, which people do come late
## to, has no pages.
func _peers_changed() -> void:
	standing.peers_changed()  # (every machine tells of the casts it speaks for)
	if not Net.online() or not Net.is_host():
		return
	var here := Net.peers_here()
	for peer in here:
		if not _told_peers.has(peer):
			_told_peers.append(peer)
			if not _bonds_done.is_empty():
				_bonds_gone.rpc_id(peer, _bonds_done)
	for peer in _told_peers.duplicate():
		if not here.has(peer):
			_told_peers.erase(peer)


## A wizard reads the bell it stands under: it bonds with that familiar (33_familiars.md). As for
## a
## page, the host decides: a person on another machine asks it, and the bond is made on every
## machine.
func _bond(bell: FamiliarBell, wizard: Wizard) -> void:
	if Net.online() and not Net.is_host():
		_ask_to_bond.rpc_id(1, String(bell.name))
		return
	_bond_serial += 1
	var id := "bond%d" % _bond_serial
	_bonded(id, String(bell.name), String(wizard.name), bell.school, bell.global_position)
	Net.send(self, &"_bonded", [id, String(bell.name), String(wizard.name), bell.school,
		bell.global_position])


## On the host: a person on another machine asks to bond with a bell. Someone else may have had it
## first. The dedicated server is asked nothing, as for a page. Where the asker stands is their own
## machine's to say, as for a page too: they may be on the move there, and their likeness here lags.
@rpc("any_peer", "call_remote", "reliable")
func _ask_to_bond(bell_name: String) -> void:
	if Net.server_drives:
		return
	var asker := get_node_or_null(WizardNet.name_for(multiplayer.get_remote_sender_id())) as Wizard
	var bell := get_node_or_null(NodePath(bell_name)) as FamiliarBell
	if (asker == null or asker.dead or bell == null or bell.is_queued_for_deletion()
			or not bell.gives(asker.ledger)):
		return
	_bond(bell, asker)


## On every machine: a wizard is bonded with the familiar of a bell. The bell goes; the familiar
## the
## wizard had before (if any) has its bell put down on the same spot, for anyone to take.
@rpc("authority", "call_remote", "reliable")
func _bonded(id: String, bell_name: String, wizard_name: String, school: String,
		at: Vector2) -> void:
	var wizard := get_node_or_null(NodePath(wizard_name)) as Wizard
	var old := wizard.ledger.familiar if wizard != null else ""
	if not _learn_bond(id, bell_name, wizard_name, school, at):
		return
	MatchRecorder.event(self, "familiar", {"id": wizard.get_instance_id(), "school": school,
		"from": old,
		"x": int(at.x), "y": int(at.y)})
	# the bonding sound, chosen by the owner (data/sounds.json, familiar_bell; the file is cute_01)
	Sfx.cue("familiar_bell", "bond", at, -6.0)


## What a bond changes, in the book and among the bells, once. True when it was made now.
func _learn_bond(id: String, bell_name: String, wizard_name: String, school: String,
		at: Vector2) -> bool:
	if _applied_bonds.has(id):
		return false
	_applied_bonds[id] = true
	var wizard := get_node_or_null(NodePath(wizard_name)) as Wizard
	var bell := get_node_or_null(NodePath(bell_name)) as FamiliarBell
	if wizard == null:
		return false
	_bonds_done.append({"id": id, "bell": bell_name, "wizard": wizard_name, "school": school,
		"at": at})
	var old: String = wizard.ledger.familiar
	wizard.ledger.set_familiar(school)
	wizard.pose.play_once("beckon")
	if bell != null and not bell.endless:
		bell.queue_free()
	# the familiar put aside leaves its bell on the spot, but never in the waiting room or the lab,
	# where the bells are endless and none is used up
	if old != "" and not (bell != null and bell.endless):
		var left := FamiliarBell.new()
		left.school = old
		left.name = bell_name + "_old"  # the same name on every machine
		left.home = at  # it stays where the bond was made (no drift, even in the sky)
		left.rate = 0.0
		left.position = at
		add_child(left)
	if wizard == player:
		spellbook.refresh()
	return true


## On a machine that came into the scene late: the bonds made in it, so its books and bells agree.
@rpc("authority", "call_remote", "reliable")
func _bonds_gone(bonds: Array) -> void:
	for bond_made: Dictionary in bonds:
		_learn_bond(String(bond_made["id"]), String(bond_made["bell"]), String(bond_made["wizard"]),
			String(bond_made["school"]), bond_made["at"])


## A page is read into a wizard's book and taken off the ground. The person whose wizard it is sees
## it go into their book. `pages` is every copy the pickup holds, so every machine's book counts
## the same.
@rpc("authority", "call_remote", "reliable")
func _page_read(pickup_name: String, wizard_name: String, pages: Array = []) -> void:
	if _applied_reads.has(pickup_name):
		return
	var pickup := get_node_or_null(NodePath(pickup_name)) as PagePickup
	var wizard := get_node_or_null(NodePath(wizard_name)) as Wizard
	# (a mirage has no name the machines share, so the one read may not be found here: it gives
	# nothing, and each machine's own fades as anyone comes near)
	if wizard == null or pickup == null:
		return
	_applied_reads[pickup_name] = true
	# the pages read: the ones the host sent (a sealed pickup holds none of its own), else its own
	var read_names: Array = pages if not pages.is_empty() else pickup.pages_here()
	var coming: Array[String] = pickup.new_pages(wizard.ledger)
	if pickup.drawn_on_read():
		coming = []
		for each: String in read_names:
			if not wizard.ledger.knows(each) and not coming.has(each):
				coming.append(each)
	var from := pickup.global_position + Vector2(0.0, -PagePickup.FLOAT)
	var page := pickup.take(wizard.ledger, read_names)
	wizard.pose.play_once("pickup")
	# only a page the book did not have yet flies in and is named: a copy of a known spell shows its
	# new level as a line over the reader instead (`PagePickup.take`)
	if not coming.is_empty():
		page_taken.emit(wizard, coming)
		if wizard == player:
			# each page flies to the person's wizard, one at a time, and its name and drawing rise beside
			# them (a rival's read shows nothing)
			PageFlight.send(self, from, wizard, coming)
	if wizard == player and not coming.is_empty():
		# takes the page into the book (it does not open: the names rising beside the wizard are what to
		# read)
		_on_page_found(page)


## A point lifted out of any rock it is in. The waiting room has no rock to be in; a world overrides
## this.
func lifted_out_of_rock(point: Vector2) -> Vector2:
	return point


## Where something placed at a point stands: the ground under it, or a ridge's top where it is over
## one.
func landing(point: Vector2) -> Vector2:
	return MountainRidges.on_ridge(get_tree(), point, _surface_under(point))


## The ground or bough a point sits over. A world with rock a physics query cannot see inside
## overrides this.
func _surface_under(point: Vector2) -> Vector2:
	return SpellTargets.drawn_ground(get_world_2d(), point)


func _biome() -> String:
	return ArenaGen.WAITING_ROOM_BIOME


func _backdrop_ground_y() -> float:
	return -1.0


## Where the player is, for the music (see Music.TRACKS). Asked once the map is built, so a world
## knows its biome.
func _music_place() -> String:
	return "waiting_room"


## The map's tiles. The waiting room builds its own.
func _build_map() -> Variant:
	return gen.build(_rng)


## Puts the player on the map. The waiting room and the world each do this in their own way.
func _begin_encounter(_camera: Camera2D) -> void:
	pass


## The seed everything left to chance here is thrown from (see Dice). A room has a new one each
## time; a world has its own.
func _seed_of_place() -> int:
	return Dice.fresh()


## The brain that plays a wizard here: the one that walks. A world with no ground has a brain of its
## own (World.new_brain).
func new_brain(body: Wizard) -> WizardBrain:
	return WizardBrain.new(body, state.dice, state.plan_budget)


## True in a world with no ground, where every wizard flies (World).
func flies() -> bool:
	return false


## Where a flying wizard's feet may go, in pixels: it stops at the edge of this (World). Empty where
## no one flies.
func fly_box() -> Rect2:
	return Rect2()


func _on_player_died() -> void:
	end_run()


func end_run() -> void:
	caster.set_casting_enabled(false)
	player.chant_box.cancel()
	Sfx.cue("arena", "game_over")
	hud.show_game_over()


func _input(event: InputEvent) -> void:
	if _took_room_input(event):
		return
	if event.is_action_pressed("pause") and not ritual.visible:
		hud.toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if ritual.visible or hud.is_paused() or player.dead:
		return
	if event.is_action_pressed("start_ritual"):
		rituals.start()


## What works the same in every room, a duel's too: the person's buttons and cursor, a double
## click on a flare or a stone wall, and F1. True when the event was F1's and there is nothing more
## to do with it.
func _took_room_input(event: InputEvent) -> bool:
	player.keys.heed(event)
	var click := event as InputEventMouseButton
	if (click != null and click.pressed and click.double_click and event.is_action("school_left")
			and not ritual.visible and not hud.is_paused() and not player.dead):
		# (it is on the record of the tick, like every key: see WizardHand.heed_clicks)
		player.keys.ask_to_undo_at(get_global_mouse_position())
	if event.is_action_pressed("debug_menu"):
		debug_panel.visible = not debug_panel.visible
		return true
	return false


func _process(_delta: float) -> void:
	# every wizard has the familiar its book says it has (a bond, a death or a new world changes it)
	Familiar.keep_all(self)
	# Casting and movement pause while the ritual box is open, so typing doesn't move or cast.
	# The spellbook doesn't pause anything, so it can stay open while you play.
	# In a network game the menu does not stop the world, so it stops the wizard instead.
	var busy: bool = ritual.visible or player.dead or player.fainted or hud.is_paused()
	ritual.show_for(player.chant_box)
	caster.set_casting_enabled(
		not busy and not player.is_frozen() and not player.silenced() and player.rage_time <= 0.0
	)
	player.movement_enabled = not busy
	caster.anchor = player.center()
	caster.blocked_rects = _visible_hud_rects()
	if Net.online():
		# the others see the stroke being drawn, as you see theirs
		player.shown_stroke = WizardNet.thinned(caster.stroke())
	for module: String in revealed:
		# a later world of the match keeps what was said in an earlier one (unless the player hid it)
		if not _hidden_by_user.get(module, false):
			revealed[module] = revealed[module] or player.ledger.is_settled(module)
	if player.ledger.is_settled("darkvision") and not player.dead and not rituals.has_sight(player):
		rituals.give_sight(player)  # the chant was said in an earlier world: it holds
	# (and for each AI wizard, and each person the server plays: their light is the server's to keep)
	for other: Wizard in get_tree().get_nodes_in_group("wizards"):
		if ((other.brain != null or casting.is_remote(other)) and other.ledger.is_settled("darkvision")
				and not other.dead and not rituals.has_sight(other)):
			rituals.give_sight(other)
	_minimap.visible = revealed["minimap"]
	_eye.visible = revealed["scrying_eye"]
	insight.update()


## The minimap and the Insight tooltip, which their chants reveal.
func _build_overlays() -> void:
	_minimap = Minimap.new()
	_minimap.arena = self
	_minimap.visible = false
	_minimap.gui_input.connect(_on_hud_clicked.bind("minimap"))
	hud.add_child(_minimap)
	_eye = ScryingEye.new()
	_eye.arena = self
	_eye.visible = false
	hud.add_child(_eye)
	insight.build(hud)


## The map as tile blocks. Cell (0, 0) is the top-left corner of the arena, and y grows downward.
func map_cells() -> Variant:
	return _cells


## Clicking a HUD module hides it again.
func _on_hud_clicked(event: InputEvent, module: String) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	revealed[module] = false
	_hidden_by_user[module] = true


## The visible HUD modules on screen. The caster ignores presses that start over them.
func _visible_hud_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	for control in [hud.stamina_bar, _minimap, _eye]:
		if control.visible:
			rects.append(control.get_global_rect())
	if debug_panel.visible:
		rects.append(debug_panel.panel.get_global_rect())
	if spellbook != null and spellbook.visible:
		rects.append(spellbook.book_rect())
	return rects


## Another machine's cast arrives (see Casting).
@rpc("any_peer", "call_remote", "reliable")
func spawn_seen(spell: String, targeting: String, origin: Vector2, aim: float, info: Dictionary,
	wizard_name: String, luck: int) -> void:
	casting.seen(spell, targeting, origin, aim, info, wizard_name, luck)


## The server tells this machine's person that a cast came to nothing (see Casting.tell).
@rpc("authority", "call_remote", "reliable")
func told(kind: String, text: String, color: Color, sound: bool, size: float, tick: int,
	number: int) -> void:
	casting.told(kind, text, color, sound, size, tick, number)


## The ground the wizards stand on, for the spells that dig it or cut into it.
func terrain() -> Terrain:
	return _ground


## The biome's earth, which a stone wall is made of: the same texture the ground is cut from.
func earth_texture() -> Texture2D:
	return _ground.earth_texture


## Makes a spell take effect in the world. Every wizard's spells come through here, whoever plays
## them.
func spawn_spell(spell: String, targeting: String, origin: Vector2, aim: float, info: Dictionary,
	caster_node: Wizard) -> void:
	# water puts a fire spell out as it starts, as it does a fireball dropped in a pond
	if SpellLimits.fizzles(caster_node, spell, origin):
		var out := (caster_node.center() if Spell.DIRECTIONAL.has(targeting)
				or origin.distance_to(caster_node.center()) > 600.0 else origin)
		Fx.smoke(self, out, Color(0.9, 0.95, 1.0, 0.6), 6, 24.0, 50.0)
		Sfx.cue("arena", "ice", out, -6.0)
		return
	var before := get_child_count()
	spawner.spawn(spell, targeting, origin, aim, info, caster_node)
	for index in range(before, get_child_count()):
		# whatever the spell made belongs to its caster, for the count of what each wizard has done (see
		# MatchStats)
		get_child(index).set_meta("caster", caster_node)


## A little eye floats over a wizard while another watches them through the Chant of the Scrying
## Eye. Every machine shows it.
func eye_on(wizard: Wizard, on: bool) -> void:
	show_eye(String(wizard.name), on)
	if not Net.server_drives:  # (under the dedicated server it is the server that knows who watches)
		Net.send(self, &"show_eye", [String(wizard.name), on])


@rpc("any_peer", "call_remote", "reliable")
func show_eye(wizard_name: String, on: bool) -> void:
	if _is_hosts_to_say():
		rituals.show_eye(wizard_name, on)


## A chant takes hold: a ring of light under the speaker, seen and heard on every machine of a
## network game.
@rpc("any_peer", "call_remote", "reliable")
func show_chant(speaker_name: String) -> void:
	if _is_hosts_to_say():
		rituals.show_chant(speaker_name)


## False for a message from another client under the dedicated server, which alone says there what
## is seen. (A call made on this machine has no sender, and between friends each machine speaks for
## its own wizard.)
func _is_hosts_to_say() -> bool:
	return not Net.server_drives or multiplayer.get_remote_sender_id() in [0, 1]


## Where a Rift sets the wizard down: somewhere along the floor of this room. A world picks a place
## of its own (see World.rift_spot).
func rift_spot(from: Vector2, who: Wizard) -> Vector2:
	return Vector2(WizardNet.dice(who).randf_range(gen.left_edge() + 80.0, gen.right_edge() - 80.0),
		from.y)


func _on_player_damaged(_amount: int) -> void:
	player.chant_box.cancel()


## True when a point is on or just above solid ground, within one tile. Platforms count.
## True when a point is on something a stone wall can grow out of: the ground, a platform, or
## another stone wall.
func _is_ground_at(point: Vector2) -> bool:
	var col := floori(point.x / TILE)
	var row := floori(point.y / TILE)
	if _cells.has(Vector2i(col, row)):
		return true  # the stroke has to begin inside the ground itself, not above it
	var probe := CircleShape2D.new()
	probe.radius = 12.0
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.transform = Transform2D(0.0, point)
	query.collision_mask = 1
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 8):
		if hit["collider"].is_in_group("stone_walls"):
			return true
	return false



func ground_below(point: Vector2) -> Vector2:
	return MountainRidges.on_ridge(get_tree(), point, SpellTargets.ground_below(get_world_2d(), point))


