class_name Sparring
extends Lab

## The sparring room: a small flat room about a screen wide, reached by the portal of the chosen
## level in the waiting room. A sparring partner
## fights the person at that level and nothing else is in the room. The portal back to the waiting
## room stays open, and whoever falls comes
## back on their feet beside it. There are no rounds: a fall is not the end of anything.

const CHUNKS := 6               # the room: a screen and a bit wide
const EXIT_COL := -37           # the left stone wall: the portal back is set in it
const ARRIVE_COL := -35         # where the person steps out of the portal, a few steps in
const SPAR_COL := -12           # where the partner stands, away from the portal
const WAKE_AFTER := 2.0         # seconds before the partner takes notice of the person
const RESPAWN := 2.5            # seconds before a fallen partner is back in its place
const WAITING_ROOM := "res://scenes/lab.tscn"
const SCENE := "res://scenes/sparring.tscn"


# the AI tools put the partner where a drill needs it, and the room leaves it there
var hold_partner := false
var _partner: Wizard
var _partner_wait := 0.0
var _wake_in := WAKE_AFTER
var _exit: FieldPortal
var _trying_rejoin := false


func _init() -> void:
	super()
	_set_width()


func _enter_tree() -> void:
	super()
	_set_width()


func _set_width() -> void:
	gen.chunk_count = CHUNKS
	gen.right_wall = ArenaGen.FIRST_COL + ArenaGen.CHUNK_WIDTH * CHUNKS


## Level ground from wall to wall, with nothing in it but the ground.
func _build_map() -> Variant:
	var heights := PackedFloat32Array()
	heights.resize(gen.right_wall - ArenaGen.FIRST_COL)
	return gen.build(_rng, heights)


func _scene_name() -> String:
	return "sparring"


## The person arrives beside the portal back.
func _start_for(_peer_id: int) -> Vector2:
	return Vector2(ArenaGen.column_x(ARRIVE_COL), ArenaGen.surface_y(_cells, ARRIVE_COL))


## Nothing in the room but the partner and the portal back: no targets, ponds, book or chant mirror.
func _add_targets() -> void:
	pass


func _add_ponds() -> void:
	pass


func _place_lectern() -> void:
	pass


func _place_bells() -> void:
	pass


func _begin_encounter(camera: Camera2D) -> void:
	super(camera)
	hud.set_title("Sparring")
	_add_exit()
	_spawn_partner()


## The level the partner plays at: the one the waiting room set, else the lowest.
func set_level(new_level: int) -> void:
	state.sparring_level = clampi(new_level, 1, BrainLevel.LEVELS)
	state.level = state.sparring_level
	if _partner != null and is_instance_valid(_partner):
		_partner.brain.set_level(state.sparring_level)


func _spawn_partner() -> void:
	if _partner != null and is_instance_valid(_partner):
		_partner.queue_free()  # (never two)
	var feet := Vector2(ArenaGen.column_x(SPAR_COL), ArenaGen.surface_y(_cells, SPAR_COL))
	# (its own look: not the player's)
	_partner = ArenaSpawns.add_wizard(self, PartsLook.seeded_look(2024), feet)
	_partner.ledger = Ledger.new()
	_partner.ledger.learn_all()
	_partner.nav = nav
	_partner.facing = -1.0
	_partner.brain.set_level(state.sparring_level if state.sparring_level > 0 else 1)
	_partner.brain.dormant = true
	_wake_in = WAKE_AFTER
	map_room.call_deferred(Vector2i(floori(feet.x / ArenaGen.TILE),
		floori(feet.y / ArenaGen.TILE) - 1))


func _process(delta: float) -> void:
	super(delta)
	_watch_the_partner(delta)


## The partner fights as soon as the person has been in the room a moment, and comes back to its
## place whenever it has fallen.
func _watch_the_partner(delta: float) -> void:
	if hold_partner:
		return
	if _partner == null or not is_instance_valid(_partner) or _partner.dead:
		_partner_wait += delta
		if _partner_wait >= RESPAWN:
			_partner_wait = 0.0
			_spawn_partner()
		return
	if _wake_in > 0.0:
		_wake_in -= delta
		return
	_partner.brain.dormant = false


## A fall here is not the end: the person is back on their feet beside the portal, whole.
func _on_player_died() -> void:
	_respawn_player.call_deferred()


func _respawn_player() -> void:
	player.global_position = _start_for(Net.my_id())
	player.velocity = Vector2.ZERO
	player.revive()
	player.max_stamina = Wizard.MAX_STAMINA
	player.stamina = Wizard.MAX_STAMINA


## The portal back to the waiting room: it stays open, and anyone who walks through it goes back.
func _add_exit() -> void:
	_exit = FieldPortal.new()
	_exit.lifetime = INF
	# Set into the wall, as the waiting room's is: centered on its inner face, and drawn in front of
	# the stone.
	_exit.position = Vector2(ArenaGen.column_x(EXIT_COL) + ArenaGen.TILE * 0.5,
		ArenaGen.surface_y(_cells, EXIT_COL + 1) - PORTAL_HEIGHT)
	_exit.z_index = 2
	_exit.tint = PortalField.tint_of(1)  # the portal world's own colors
	add_child(_exit)
	_exit.collision_mask = 4  # the person only, and not the foes
	_exit.entered.connect(_on_exit_entered)
	_exit.open()


func _exit_tree() -> void:
	_cleanup_rejoin_signals()


func _on_exit_entered(_portal: FieldPortal, body: Node2D) -> void:
	if body != player or _leaving:
		return
	_leaving = true
	player.movement_enabled = false
	player.velocity = Vector2.ZERO
	hold_partner = true
	if _partner != null and is_instance_valid(_partner):
		_partner.brain.dormant = true
		_partner.velocity = Vector2.ZERO
	state.room_familiar = player.ledger.familiar
	if not state.return_to_lobby:
		host.go(WAITING_ROOM)
		return
	var address := state.rejoin_address
	state.return_to_lobby = false
	state.rejoin_address = ""
	Net.roster_changed.connect(_on_rejoin_roster)
	Net.disconnected.connect(_on_rejoin_failed)
	if address != "":
		_trying_rejoin = true
		if Net.join(address) == OK:
			hud.set_title("Rejoining lobby...")
			return
		_trying_rejoin = false
	if Net.start_local_server() != OK:
		_cleanup_rejoin_signals()
		host.go(WAITING_ROOM)
		return
	hud.set_title("Offline with AI")


func _on_rejoin_roster() -> void:
	if Net.online() and not Net.is_host() and Net.seat_of(Net.my_id()) >= 0:
		_cleanup_rejoin_signals()
		host.go(WAITING_ROOM)


func _on_rejoin_failed(reason: String) -> void:
	if _trying_rejoin:
		_trying_rejoin = false
		if reason == Net.NOT_JOINED and Net.start_local_server() == OK:
			hud.set_title("Server unreachable — offline with AI")
			return
		if reason != Net.NOT_JOINED:
			_cleanup_rejoin_signals()
			return
	_cleanup_rejoin_signals()
	host.go(WAITING_ROOM)


func _cleanup_rejoin_signals() -> void:
	if Net.roster_changed.is_connected(_on_rejoin_roster):
		Net.roster_changed.disconnect(_on_rejoin_roster)
	if Net.disconnected.is_connected(_on_rejoin_failed):
		Net.disconnected.disconnect(_on_rejoin_failed)
