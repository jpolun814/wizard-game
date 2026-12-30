extends Node

## The network game, available everywhere as Net. The authoritative dedicated server hosts each
## match over ENet (with `server_relay = false`); clients connect to it, predict their own wizard
## from `InputRecord`, and interpolate other visible wizards from atomic 20 Hz `NetSnapshot`
## packets (`NetInterp`). With nobody connected, the tree keeps Godot's OfflineMultiplayerPeer:
## this machine is peer 1 and the authority over every node, so the game plays alone exactly as it
## always has.
##
## How a game is shared (see arena.gd and wizard.gd for the rest):
## - The dedicated server simulates every wizard (humans from their `InputRecord` queue, brains
##   from AI) and sends each client its own state plus visible `Seat<k>` bodies inside its
##   `Interest` window.
## - A world is built from its seed on every machine; only the seed, seats, and events are sent.
## - Each machine reports which scene it is in (`_said_scene`), and nothing about a scene is sent
##   to a machine that is not in it yet.

signal roster_changed
signal scenes_changed
signal styles_changed  # a person's chosen wizard arrived: a likeness already standing may need it
signal disconnected(reason: String)  # the game we joined is gone, or could not be reached

const PORT := 24565
const MENU := "res://scenes/menu.tscn"
const GIVE_UP_MS := 8000  # a host that has not answered a joining game for this long is not there
# a cold-started local loopback --netserver can take several seconds to boot and load Lab
const LOCAL_GIVE_UP_MS := 25000
# once connected, how long the other machine may be silent. Building a world stops a machine
# answering for several seconds, longer on a slow one; 30 s is ENet's own longest, and in line with
# other games. A game that is quit says so at once: this is only for one that vanishes.
const SILENT_MS := 30000
# what a person is told when they could not get in
const NOT_JOINED := "Check the address and try again."
const TOO_SLOW := "You took too long to join."
const ROCK_REACH := 1500.0  # px: the boulders a person is told of are the ones this near them
const SEATS := WorldGraph.PLAYERS  # wizards in a match; the seats nobody takes are played by brains

## Where the machine that keeps the game stores the logs sent to it. It is not the folder a person's
## own recording is made in (user://play_logs), so a
## machine that hosts and plays at once never deletes what it keeps.
const LOG_DIR := "user://received_logs"
const LOG_MAX_BYTES := 6 * 1024 * 1024
const LOG_MAX_FILES := 3000

## The people in the game, by peer id, in the order they came. On the server only: peer 1 (the
## server itself) never occupies a seat, so all SEATS (8) are available to humans. A person who
## leaves during a match leaves a 0 in their seat, so nobody else's seat changes; the waiting room
## closes the gaps. Clients never receive other humans' peer IDs — only their own seat and which
## seats are occupied (`seat_states`).
var roster: Array[int] = []
## For every seat in order: 1 if occupied, 0 if empty/departed. Sent to clients without peer IDs.
var seat_states: Array[int] = []
## On a client: this player's own seat index (0..SEATS-1), or -1 if not yet assigned.
var my_seat := -1

## The scene this machine is in now ("" while none is shared): the waiting room, the cut-scene or a
## world of the match.
var scene := ""
var farewell := ""  # why the last game ended, for the first screen to say

## True on a dedicated server (started with `--netserver` or exported with `dedicated_server`):
## it keeps the waiting room, begins each match when the people who have joined are in, holds no
## seat of its own (all 8 seats are open to humans, empty seats played by brains), drives every
## person's wizard, and keeps nothing in the Library.
var dedicated := false
## True on a local loopback `--netserver` child process (`--local`), which accepts local-only pause
## and shutdown RPCs from its single loopback client.
var local_server := false
## True on a client connected to its own spawned loopback `--netserver` child process (offline
## fallback with AI).
var offline_fallback := false
## Address last joined by this client (empty when using the local loopback server).
var last_address := ""
# peer id -> {"uuid", "address"}: the hidden id and address the server keeps for each connection it
# let in (a Steam login can later be attached to the uuid). Only the server fills it.
var connections := {}
# peer id -> that person's records waiting to be run (NetInput.Queue); only the server fills it.
# _gates counts each person's packets for the rate limit.
var queues := {}
# the record count of this person's own wizard. It belongs to the person, not to the wizard: the
# wizard changes when the match begins (the waiting room's wizard is left behind), and the server
# keeps one order of records per person, so a count that restarted would be ignored as old.
var input_ticks := 0
# the last of this person's records the server has applied, as the newest snapshot says (the ack)
var acked := 0
## What the dedicated server tells each person of the wizards and spells around them (see Interest).
var interest := Interest.new()
var looks := NetLooks.new(self)  # how each seat looks: a person's look, or one made for the seat
## On a person's machine, once their own wizard has fallen: [the name of the wizard the server gives
## them the view of, where it is] (empty while they live).
var watching: Array = []
var _fall_told: Wizard  # this person's wizard, once its fall has been shown here
var _local_child := LocalServer.new()
var _refusal := ""  # why the host turned away or dropped this machine; outlives the drop
var _open := true  # whether the host still lets new joiners in (false once a match has started)
var _scenes := {}  # peer id -> the scene that peer last said it is in
var _later := {}  # peer id -> true: it came into this machine's scene after this machine had
# who is in the game has changed, and it is yet to be told (see _tell_later), the roster too
var _telling := false
var _roster_news := false
var _upnp: UPNP
var _upnp_thread: Thread
# the name a log was sent under -> where it lies on this machine, until the one that keeps it says
# it has it
var _logs_sent := {}
var _gates := NetInput.Gates.new()
var _ticks := 0
var _lines := {}  # on the server: peer -> NetSnapshot.Line, what that person has been sent
var _held := NetSnapshot.Held.new()  # on a person's machine: the snapshots to take deltas from
var _latest_snap_tick := 0  # newest snapshot server tick received on this client
var _interp_tick := 0.0  # client render clock in server ticks (trails by DELAY_TICKS)
var _sent_bytes := 0
var _sent_count := 0
# the newest record of this person's that has been sent on the reliable line (see NetInput.due)
var _sure_tick := 0


static func _port() -> int:
	return LocalServer.port_from_args(PORT)


static func server_seed() -> int:
	return LocalServer.seed_from_args()



func _ready() -> void:
	# the menu pauses nothing in a shared game, but a lone game's pause must not drop the line
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)
	# every connection says its protocol first; the server checks it before a peer is let in
	(multiplayer as SceneMultiplayer).peer_authenticating.connect(_on_peer_authenticating)
	if (OS.get_cmdline_user_args().has("--netserver")
			or OS.has_feature("dedicated_server")):
		# the authoritative server: it drives every person's wizard from the records they send
		interest.active = true
		dedicated = true
		local_server = OS.get_cmdline_user_args().has("--local")
		Library.dedicated = true
		_start_dedicated.call_deferred()


## Opens the game for others and goes to the waiting room, with nobody at the machine. Quits at once
## if the port is taken.
func _start_dedicated() -> void:
	Engine.max_fps = 60  # (a window-less game would otherwise run flat out)
	var error := host()
	if error != OK:
		print("server: could not open port %d (error %d)" % [_port(), error])
		get_tree().quit(1)
		return
	print("server: waiting for wizards on port %d" % _port())
	for address: String in NetAddresses.local():
		# (typed in the Join box; the port is the default one unless WIZARD_PORT says otherwise)
		print("server: friends on this network join at %s" % address)
	print("server: on this computer, join at 127.0.0.1")
	if local_server:
		get_tree().create_timer(30.0, true).timeout.connect(func() -> void:
			if local_server and connections.is_empty():
				get_tree().quit(0))
	if OS.get_cmdline_user_args().has("--upnp"):
		_upnp_thread = Thread.new()
		_upnp_thread.start(_open_the_router)
	roster_changed.connect(func() -> void: print("server: %d in the room" % roster.filter(
		func(peer: int) -> bool: return peer > 0).size()))
	_the_host().go("res://scenes/lab.tscn")


## Asks the home router to send the game port to this machine (UPnP), so friends outside the house
## can join without any setting changed
## on the router, and prints the address to give them. Not every router allows it, and a line that
## shares one address between many
## houses (carrier-grade NAT) cannot be reached this way: the lines it prints say which. Runs on a
## thread: finding a router takes seconds.
func _open_the_router() -> void:
	var upnp := UPNP.new()
	var found := upnp.discover()
	if (found != UPNP.UPNP_RESULT_SUCCESS or upnp.get_gateway() == null
			or not upnp.get_gateway().is_valid_gateway()):
		print(
			("server: no router answered the UPnP call (error %d): "
			+ "the router may have it switched off") % found
		)
		return
	var mapped := upnp.add_port_mapping(_port(), _port(), "Wizard game", "UDP")
	if mapped != UPNP.UPNP_RESULT_SUCCESS:
		print("server: the router refused to open port %d (error %d)" % [_port(), mapped])
		return
	_upnp = upnp
	var address := upnp.query_external_address()
	print("server: port %d is open on the router. Join at %s:%d" % [_port(), address, _port()])
	print(
		"server: (if that address starts with 10., 100.64 to 100.127, 172.16 to 172.31 or 192.168., "
		+ "the line is shared and it will not work from outside)"
	)


func _exit_tree() -> void:
	_local_child.stop()
	# The logs' thread must be waited for before the game ends: the recorders' logs are packed on it
	# when a world is left (on the pool, a task not waited for at shutdown made the window hang when
	# it was closed, 2026-12-11; a headless run does not show it). This autoload leaves the tree
	# after the worlds, so every log is closed by now.
	JsonLog.wait()
	if _upnp_thread != null:
		_upnp_thread.wait_to_finish()
	if _upnp != null:
		_upnp.delete_port_mapping(_port(), "UDP")  # the router forgets it


## True while this machine hosts a game or is in one.
func online() -> bool:
	return not multiplayer.multiplayer_peer is OfflineMultiplayerPeer


## True on the machine that hosts (and when playing alone): it plays the brains and keeps the match.
func is_host() -> bool:
	return multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id()


## Opens a game for others to join. OK, or the error when the port is taken.
func host() -> Error:
	var peer: MultiplayerPeer
	connections = {}
	queues = {}
	_gates = NetInput.Gates.new()
	_ticks = 0
	NetLeaving.drop_all(self)  # (the last game's line may still hold the port)
	var enet := ENetMultiplayerPeer.new()
	var bind_ip := LocalServer.bind_ip_from_args()
	if bind_ip != "":
		enet.set_bind_ip(bind_ip)
	var error := enet.create_server(_port(), SEATS)
	if error != OK:
		return error
	peer = enet
	multiplayer.multiplayer_peer = peer
	multiplayer.refuse_new_connections = false
	_open = true
	(multiplayer as SceneMultiplayer).auth_callback = _on_hello
	(multiplayer as SceneMultiplayer).server_relay = false
	roster = []
	seat_states = []
	my_seat = -1
	_scenes = {}
	_later = {}
	roster_changed.emit()
	return OK


## Starts a headless loopback `--netserver` child process and connects this client to it (#475
## Phase D). Used when no remote server is configured or reachable so solo play runs the exact
## same server/client pipeline.
func start_local_server() -> Error:
	leave()
	var err := _local_child.start()
	if err != OK:
		return err
	offline_fallback = true
	last_address = ""
	var join_err := join("127.0.0.1:%d" % _local_child.port)
	if join_err != OK:
		_local_child.stop()
		offline_fallback = false
	return join_err


## Requests pause/unpause on the local loopback child server only (ignored by remote servers).
func set_local_pause(paused: bool) -> void:
	if offline_fallback and online() and not is_host():
		_set_local_pause.rpc_id(1, paused)


@rpc("any_peer", "call_remote", "reliable")
func _set_local_pause(paused: bool) -> void:
	if not local_server or not is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if connections.has(sender):
		get_tree().paused = paused


@rpc("any_peer", "call_remote", "reliable")
func _shutdown_local() -> void:
	if not local_server or not is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if connections.has(sender):
		get_tree().quit(0)


## Starts joining the game at an address ("192.168.1.20", or with its port: "203.0.113.5:24565").
## The answer comes later, as
## connected_to_server on the MultiplayerAPI or as disconnected here.
func join(address: String) -> Error:
	var host_name := address.strip_edges()
	var use_port := _port()
	# an address with a port; an IPv6 address has more than one colon and no port here
	if host_name.count(":") == 1:
		use_port = host_name.get_slice(":", 1).to_int()
		host_name = host_name.get_slice(":", 0)
	if host_name == "":
		return ERR_INVALID_PARAMETER
	if not offline_fallback:
		last_address = address.strip_edges()
	var peer: MultiplayerPeer
	(multiplayer as SceneMultiplayer).auth_callback = _on_host_auth  # the host's refusal, if any
	var enet := ENetMultiplayerPeer.new()
	var error := enet.create_client(host_name, use_port)
	if error != OK:
		return error
	# a cold-started local child server gets a wider connect timeout than a remote host
	var limit_ms := LOCAL_GIVE_UP_MS if offline_fallback else GIVE_UP_MS
	enet.get_peer(1).set_timeout(0, limit_ms / 2, limit_ms)
	peer = enet
	multiplayer.multiplayer_peer = peer
	roster = []
	seat_states = []
	my_seat = -1
	_scenes = {}
	_later = {}
	return OK


## Leaves the game, or closes it for everyone when this machine hosts it. Back to playing alone at
## once; what was said before this still reaches the others (see NetLeaving).
func leave() -> void:
	var graceful_local := false
	if online() and offline_fallback and not is_host():
		if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			_shutdown_local.rpc_id(1)
			graceful_local = true
	if online():
		NetLeaving.let_go(self, multiplayer.multiplayer_peer)
	if graceful_local:
		_local_child.release()
	else:
		_local_child.stop()
	offline_fallback = false
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	roster = []
	seat_states = []
	my_seat = -1
	_scenes = {}
	_later = {}
	connections = {}
	queues = {}
	_gates = NetInput.Gates.new()
	# what the last game's server told this machine, or what this machine told its people: a tick or
	# a peer number (the host is always 1) says something else in the next game
	_held = NetSnapshot.Held.new()
	_latest_snap_tick = 0
	_interp_tick = 0.0
	NetSend.clear()
	_lines = {}
	watching = []
	_fall_told = null
	looks = NetLooks.new(self)
	_sent_bytes = 0
	_sent_count = 0
	scene = ""
	input_ticks = 0
	_sure_tick = 0
	acked = 0


## A person's seat: on the server their place in the roster, on a client their own seat only (other
## humans' peer IDs are never sent to clients), or -1 if not seated.
func seat_of(peer: int) -> int:
	if is_host():
		return roster.find(peer)
	return my_seat if peer == my_id() else -1


## This person has chosen a wizard (or this machine has just joined): tell the server, which
## relays each seat's look to the other clients (since server_relay is disabled).
func say_style() -> void:
	if online():
		if is_host():
			_relay_seat_styles()
		else:
			_said_style.rpc_id(1, looks.look_of(my_id()))


@rpc("any_peer", "call_remote", "reliable")
func _said_style(look: String) -> void:
	if not WizardLook.is_look(look):
		return
	var sender := multiplayer.get_remote_sender_id()
	looks.chose(sender, look)
	if is_host():
		var seat := seat_of(sender)
		if seat >= 0:
			for peer: int in peers_here():
				if peer != sender:
					_said_seat_style.rpc_id(peer, seat, look)
	# (a likeness made before this arrived wore a random look: see Lab._wear_looks)
	styles_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _said_seat_style(seat: int, look: String) -> void:
	if seat >= 0 and WizardLook.is_look(look):
		looks.chose_seat(seat, look)
		styles_changed.emit()


func _relay_seat_styles(only_peer := -1) -> void:
	for seat in roster.size():
		var p: int = roster[seat]
		if p <= 0:
			continue
		var look := looks.look_of(p)
		if only_peer > 0:
			if only_peer != p:
				_said_seat_style.rpc_id(only_peer, seat, look)
		else:
			for other: int in peers_here():
				if other != p:
					_said_seat_style.rpc_id(other, seat, look)


## The host keeps new people out once a match has begun, and lets them in again in the waiting room,
## where the seats of any who left
## are given up. Keeping out takes two steps: the engine's refusal turns away those who have not
## connected yet, and those who have but are still being checked (SceneMultiplayer's
## authentication) are dropped, so that nobody is let in behind a shut door.
func set_open(open: bool) -> void:
	if not (online() and is_host()):
		return
	_open = open
	# (ENet keeps accepting handshakes so late joiners reach _on_hello and learn why they are
	# turned away)
	if not open:
		for peer: int in (multiplayer as SceneMultiplayer).get_authenticating_peers():
			kick(peer, "not in yet when the match began")
	elif roster.has(0):
		roster = roster.filter(func(peer: int) -> bool: return peer != 0)
		_send_seat_states()
		roster_changed.emit()


# --- Which scene each machine is in
# -----------------------------------------------------------------------------------


## This machine is now in a scene: everyone else is told, and only now are things about that scene
## sent here.
func enter_scene(name: String) -> void:
	scene = name
	_later.clear()  # (whose word came before this was here before)
	# (nothing is said down a line that has closed: a scene that is freed as the game ends)
	if (online()
		and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED):
		_said_scene.rpc(name, true)
		say_style()
	scenes_changed.emit()


## Whether a machine came into this scene after this one had: what it has of the world as spells
## have left it, it got from those who were here. A machine says whether it is just coming in, or
## telling where it already is to one who has connected, and its words arrive in the order it sent
## them.
func came_later(peer: int) -> bool:
	return _later.has(peer)


## The other machines in the same scene as this one.
func peers_here() -> Array[int]:
	var out: Array[int] = []
	for peer: int in _scenes:
		if _scenes[peer] == scene and scene != "" and peer != my_id():
			out.append(peer)
	return out


## True when a peer is in the same scene as this machine. The wizards' synchronizers use it as their
## visibility filter (wizard_net.gd): nothing is sent to a machine that has not got this scene yet.
func is_here(peer: int) -> bool:
	return scene != "" and _scenes.get(peer, "") == scene


## Calls a method of a node on every other machine in this scene. The node must be at the same path
## on each of them, as every node of a shared scene is.
func send(node: Node, method: StringName, args: Array = []) -> void:
	if not online():
		return
	for peer in peers_here():
		# (a machine the server tells nothing of a wizard cannot be called on it: the engine refuses)
		if node is Wizard and not interest.tells(peer, node):
			continue
		node.callv(&"rpc_id", [peer, method] + args)


# --- Play logs (see MatchRecorder and JsonLog)
# -------------------------------------------------------------------------------------


## Sends a finished play log (already packed) to the machine that keeps the game, and deletes the
## local file once that machine says it has it.
func send_play_log(name: String, packed: PackedByteArray, local_path: String) -> void:
	if not online():
		return
	if is_host():  # this machine keeps the game: it keeps its own log too, in the folder for kept logs
		if _keep_play_log(name, packed, my_id()):
			DirAccess.remove_absolute(local_path)
		return
	_logs_sent[name] = local_path
	_receive_play_log.rpc_id(1, name, packed)


@rpc("any_peer", "call_remote", "reliable")
func _receive_play_log(name: String, packed: PackedByteArray) -> void:
	if not is_host():
		return
	var sender := multiplayer.get_remote_sender_id()
	if _keep_play_log(name, packed, sender):
		_play_log_kept.rpc_id(sender, name)


@rpc("authority", "call_remote", "reliable")
func _play_log_kept(name: String) -> void:
	if _logs_sent.has(name):
		DirAccess.remove_absolute(_logs_sent[name])
		_logs_sent.erase(name)


## Writes a received log into LOG_DIR, as a file of the machine that sent it, and says whether the
## sender may let its copy go: not when the log could not be written. Too large a log, or too many,
## are thrown away (and the sender still lets them go).
func _keep_play_log(name: String, packed: PackedByteArray, sender: int) -> bool:
	if packed.size() > LOG_MAX_BYTES:
		return true
	DirAccess.make_dir_recursive_absolute(LOG_DIR)
	var dir := DirAccess.open(LOG_DIR)
	var error := DirAccess.get_open_error()
	if dir != null:
		if dir.get_files().size() >= LOG_MAX_FILES:
			return true
		error = SafeFile.write("%s/peer%d_%s" % [LOG_DIR, sender,
			name.get_file().validate_filename()], packed)
	if error != OK:
		push_warning("a play log could not be kept (%s): its sender keeps it" % error_string(error))
	return error == OK


@rpc("any_peer", "call_remote", "reliable")
func _said_scene(name: String, coming_in: bool) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if dedicated and sender != 1 and not _known_scene(name):
		return
	_scenes[sender] = name
	if coming_in and name == scene and scene != "":
		_later[sender] = true
	else:
		_later.erase(sender)
	scenes_changed.emit()


static func _known_scene(scene_name: String) -> bool:
	if scene_name == "" or scene_name == "lab":
		return true
	if scene_name.begins_with("world"):
		var rest := scene_name.substr(5)
		return rest.is_valid_int() and rest.to_int() >= 0 and rest.to_int() < MatchState.STAGES.size()
	return false


# --- Joining and leaving
# ----------------------------------------------------------------------------------------------


func _on_peer_connected(peer: int) -> void:
	if scene != "":
		_said_scene.rpc_id(peer, scene, false)  # the newcomer learns where this machine is
	if is_host():
		_relay_seat_styles(peer)
	else:
		_said_style.rpc_id(1, looks.look_of(my_id()))
	if is_host() or peer == 1:  # (each end of a line waits for the other)
		_be_patient_with(peer)
	if is_host() and not roster.has(peer):
		roster.append(peer)
		_roster_news = true
		_tell_later()


## A connection starts here, before anyone is told it has joined. The joining game (not the host)
## sends its hello and then completes its side; the host checks the hello in _on_hello.
func _on_peer_authenticating(peer: int) -> void:
	if is_host():
		return  # the host waits for the joiner's hello
	# only the hello goes now: the joiner completes its side when the host says "ok" (_on_host_auth)
	(multiplayer as SceneMultiplayer).send_auth(peer, NetJoin.hello())


## The host's word to a joiner. The only thing the host sends before letting a joiner in is a
## refusal, so the joiner shows why it was turned away.
func _on_host_auth(peer: int, data: PackedByteArray) -> void:
	var word := data.get_string_from_utf8()
	if word == NetJoin.OK_SERVER:
		(multiplayer as SceneMultiplayer).complete_auth(peer)  # now this side is done too
	elif word == NetJoin.REFUSED or word == NetJoin.STARTED:
		_refusal = word  # _drop keeps this reason for the first screen
		_drop.call_deferred(word)  # (not inside the poll that brought the word)


## The host's check of a joiner's hello. A game with another protocol is told to update and is not
## let in: it leaves on that word, and the engine drops one that stays (auth_timeout). It is not
## disconnected here, for that throws away what is still waiting to be sent. A game that passes
## gets a hidden id and is logged with its address.
func _on_hello(peer: int, data: PackedByteArray) -> void:
	var scene_mp := multiplayer as SceneMultiplayer
	if not NetJoin.accepts(data):
		print("server: refused a connection from %s (not this protocol)" % _address_of(peer))
		scene_mp.send_auth(peer, NetJoin.REFUSED.to_utf8_buffer())
		return
	if not _open:
		print("server: refused a connection from %s (match already started)" % _address_of(peer))
		scene_mp.send_auth(peer, NetJoin.STARTED.to_utf8_buffer())
		return
	connections[peer] = {"uuid": NetJoin.new_uuid(), "address": _address_of(peer)}
	print("server: connected %s from %s" % [connections[peer]["uuid"], connections[peer]["address"]])
	scene_mp.send_auth(peer, NetJoin.welcome().to_utf8_buffer())
	scene_mp.complete_auth(peer)
	_gates.of(peer)


## Gives the machine at the other end of a line time to build a world (SILENT_MS).
func _be_patient_with(peer: int) -> void:
	var line := multiplayer.multiplayer_peer
	if line is ENetMultiplayerPeer:
		(line as ENetMultiplayerPeer).get_peer(peer).set_timeout(0, SILENT_MS, SILENT_MS)


## The address a connection came from, for the server log. Empty when the peer is not over ENet.
func _address_of(peer: int) -> String:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		return (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(peer).get_remote_address()
	return ""


## The server tick the client's entity interpolation buffer samples at (delayed by
## NetSnapshot.DELAY_TICKS = ~100 ms / 2 snapshot intervals).
func render_tick() -> float:
	return _interp_tick


## The server's clock: every SEND_EVERY ticks each person is sent the state of
## their own wizard and of all visible wizards, with the last input record it has applied for them
## (WizardPredict). Each snapshot is taken between two ticks, so all of it is of one moment.
func _physics_process(delta: float) -> void:
	if get_tree().paused:
		return
	if online() and not is_host():
		if _latest_snap_tick > 0:
			var target := maxf(float(_latest_snap_tick - NetSnapshot.DELAY_TICKS), 0.0)
			if absf(_interp_tick - target) > float(NetSnapshot.DELAY_TICKS * 2):
				_interp_tick = target
			else:
				_interp_tick += delta * float(NetSnapshot.SIM_TICKS_PER_SECOND)
				_interp_tick = lerpf(_interp_tick, target, 0.15)
		# a person's own machine: its records (kept by WizardPredict) go to the server every tick
		var own := _wizard_of(my_id())
		# (a line that has just closed still has this machine's wizard for a moment)
		var up := multiplayer.multiplayer_peer.get_connection_status()
		if own != null and up == MultiplayerPeer.CONNECTION_CONNECTED:
			_send_records(own.unacked)
		return
	if not is_host():
		return
	_gates.read(Time.get_ticks_msec())  # every host counts packets (_receive_records)
	if not dedicated:
		return
	_ticks += 1
	if _ticks % NetSnapshot.SEND_EVERY != 0:
		return
	var persons := {}
	for peer: int in connections:
		# (someone still in the last scene, reading their stats say, is not told of their wizard here)
		var person := _wizard_of(peer) if is_here(peer) else null
		if person != null:
			persons[peer] = person
	var arena := _the_host().current as Arena if _the_host() != null else null
	if arena == null:
		return
	for peer: int in persons:
		var asker: Wizard = persons[peer]
		var asked := interest.asked.bind(peer)
		if not asker.watch_asked.is_connected(asked):
			asker.watch_asked.connect(asked)
	interest.refresh(arena, persons)
	NetSend.flush_pending(arena, persons.keys())
	arena.reveal.tell(interest, persons)
	var all_shared := arena.get_tree().get_nodes_in_group("wizards").filter(Interest.shared)
	var snapshots := {}
	for body: Wizard in all_shared:
		WizardNet.tell_others(body)
		snapshots[String(body.name)] = WizardNet.body_snapshot(body)
	var fallen := Interest.fallen_in(arena)
	for peer: int in persons:
		var wizard: Wizard = persons[peer]
		var own_name := String(wizard.name)
		# every visible shared wizard (humans and AI), keyed by uniform Seat<k> name
		var bodies := {}
		for body: Wizard in all_shared:
			var bname := String(body.name)
			if bname != own_name and interest.tells(peer, body):
				bodies[bname] = snapshots[bname]
		var done := NetInput.queue_in(queues, peer).applied
		if not _lines.has(peer):
			_lines[peer] = NetSnapshot.Line.new()
		var own_state := WizardState.snapshot(wizard)
		own_state["casting"] = wizard.casting
		own_state["cast_color"] = wizard.cast_color
		var watch_hud := {}
		var watch_info: Array = interest.watch.get(peer, [])
		if not watch_info.is_empty():
			var watched := arena.get_node_or_null(NodePath(String(watch_info[0]))) as Wizard
			if watched != null:
				watch_hud = {
					"stamina": watched.stamina,
					"max_stamina": watched.max_stamina,
					"states": watched.shown_states,
				}
		var packet := (_lines[peer] as NetSnapshot.Line).pack(NetSnapshot.plain(_ticks, done,
			own_state, bodies,
			PackedStringArray((interest.seen.get(peer, {}) as Dictionary).keys()), fallen,
			watch_info,
			Boulder.states_near(arena.get_tree(), wizard.global_position, ROCK_REACH),
			wizard.bubbles.states(), watch_hud))
		_receive_snapshot.rpc_id(peer, packet)
		_sent_bytes += packet.size()
		_sent_count += 1
	# (what a snapshot costs: a line every 20 seconds in the server's log, for the bandwidth budget)
	if _ticks % 1200 == 0 and _sent_count > 0:
		print("server: %d snapshots in the last 20 seconds, %.0f bytes each, %.0f bytes a second a person"
			% [_sent_count, float(_sent_bytes) / _sent_count, float(_sent_bytes) / 20.0
			/ maxf(float(persons.size()), 1.0)])
		_sent_bytes = 0
		_sent_count = 0


## The person's wizard, by its peer id, in the match on show here (null when there is none yet).
func _wizard_of(peer: int) -> Wizard:
	var shown := _the_host()
	if shown == null or shown.current == null:
		return null
	var wname := WizardNet.name_for(peer)
	if wname == "":
		return null
	return shown.current.find_child(wname, true, false) as Wizard


## A client's side of the server's snapshot: who is shown and who has fallen, the rocks, and this
## machine's own wizard, corrected from it (WizardPredict.reconcile). Only the server may send one.
@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_snapshot(packet: PackedByteArray) -> void:
	var snap: Variant = NetSnapshot.decode(packet, _held.snaps)
	if snap == null:
		return
	var snap_tick: int = snap["tick"]
	if snap_tick > _latest_snap_tick:
		_latest_snap_tick = snap_tick
		if _interp_tick <= 0.0:
			_interp_tick = maxf(float(snap_tick - NetSnapshot.DELAY_TICKS), 0.0)
	_held.keep(snap)
	if not is_host():
		_receive_snapshot_ack.rpc_id(1, snap_tick)
	acked = snap["ack"]
	watching = snap["watch"]
	var shown := _the_host()
	if shown != null and shown.current is Arena:
		var arena := shown.current as Arena
		var bodies: Dictionary = snap["bodies"]
		for wname: String in bodies:
			var remote := arena.find_child(wname, true, false) as Wizard
			if remote != null and not WizardNet.is_mine(remote):
				if remote.interp == null:
					remote.interp = NetInterp.new()
				remote.interp.push(snap_tick, bodies[wname])
		Interest.apply(arena, snap["shown"], snap["fallen"])
		for rock_name: String in snap["rocks"]:
			var rock := arena.get_node_or_null(NodePath(rock_name)) as Boulder
			if rock != null:
				var told: Array = snap["rocks"][rock_name]
				rock.follow(told[0], told[1], told[2],
					WizardPredict.DELTA * maxf(float(input_ticks - int(snap["ack"])), 0.0))
	var mine := _wizard_of(my_id())
	if mine != null:
		var watch_hud: Dictionary = snap.get("watch_hud", {})
		if mine.dead and not watch_hud.is_empty():
			mine.stamina = float(watch_hud.get("stamina", mine.stamina))
			mine.max_stamina = float(watch_hud.get("max_stamina", mine.max_stamina))
			mine.told_states = watch_hud.get("states", {})
		else:
			mine.told_states = snap["states"]  # (what the bubbles show of this wizard: see StatusBubbles)
		if snap["own"].has("casting"):
			mine.net_casting = bool(snap["own"]["casting"])
		if snap["own"].has("cast_color"):
			mine.net_cast_color = snap["own"]["cast_color"]
	# (a fallen wizard has nothing left to predict: its screen follows the wizard it is given, and
	# snapping the body back to the corpse every snapshot would pull the camera with it)
	if mine != null and not mine.dead:
		# (kept for the next physics tick: a replay run here, between ticks, would move the body by the
		# length of the frame, not of a tick: see WizardPredict.step)
		mine.correction = {"own": snap["own"], "ack": snap["ack"]}
		_fall_told = null
	elif mine != null and _fall_told != mine:
		# the server's word that this person's wizard has fallen is all this machine has (the blow
		# was struck there): the fall happens here now, so the stats and the watching begin
		_fall_told = mine
		mine.died.emit()


## A person says which snapshot it holds, so the server can send what changed since it.
@rpc("any_peer", "call_remote", "unreliable")
func _receive_snapshot_ack(tick: int) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if is_host() and _lines.has(sender):
		(_lines[sender] as NetSnapshot.Line).ack(tick)


## A joined person's input records, sent in each packet. Only the server takes them: a machine that
## is not the host, or a sender it has not let in, is ignored. A malformed packet is dropped, and a
## person who sends faster than the limit is disconnected (NetInput).
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _receive_records(packet: PackedByteArray) -> void:
	_take_records(packet, false)


## The same records once more, on the reliable line, so that none is ever lost (NetInput).
@rpc("any_peer", "call_remote", "reliable", NetInput.SURE_CHANNEL)
func _receive_records_surely(packet: PackedByteArray) -> void:
	_take_records(packet, true)


func _take_records(packet: PackedByteArray, sure: bool) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not is_host() or not connections.has(sender):
		return
	var now := Time.get_ticks_msec()
	_gates.read(now)  # a stall that began after this tick's read
	if not _gates.of(sender).admit(now):
		kick(sender, "more than %d packets a second" % NetInput.MAX_PACKETS_PER_SECOND)
		return
	var records: Variant = NetInput.decode(packet)
	if records == null:
		print("server: ignored a malformed input packet from %s" % connections[sender]["uuid"])
		return
	var queue := NetInput.queue_in(queues, sender)
	if is_here(sender):  # (keys pressed in another scene do not move their wizard in this one)
		var missed := queue.add(records, sure)
		if missed > 0:
			print("server: %d ticks of input missing before tick %d from %s" % [missed,
				(records as Array)[-1].tick, connections[sender]["uuid"]])
	else:
		queue.away = true


## The joined person's side: sends its last few records to the server in one packet, and every
## few ticks a packet of those not yet sent surely.
func _send_records(recent: Array) -> void:
	_receive_records.rpc_id(1, NetInput.encode(recent.slice(-NetInput.RECORDS_PER_PACKET)))
	var due := NetInput.due(recent, _sure_tick)
	if not due.is_empty():
		_sure_tick = (due[-1] as InputRecord).tick
		_receive_records_surely.rpc_id(1, NetInput.encode(due))


## The host's one way of dropping a person, with the reason in its log. SceneMultiplayer says
## nothing of a peer it is told to drop, so the leaving is done here.
func kick(peer: int, why: String, shown := "") -> void:
	if connections.has(peer):
		print("server: disconnected %s: %s" % [connections[peer]["uuid"], why])
	if shown != "" and roster.has(peer):
		_kicked.rpc_id(peer, shown)
		var line := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if line != null and line.get_peer(peer) != null:
			line.get_peer(peer).peer_disconnect_later()
		else:
			(multiplayer as SceneMultiplayer).disconnect_peer(peer)
	else:
		(multiplayer as SceneMultiplayer).disconnect_peer(peer)
	_on_peer_disconnected(peer)


@rpc("authority", "call_remote", "reliable")
func _kicked(reason: String) -> void:
	_refusal = reason
	_drop.call_deferred(reason)


func _on_peer_disconnected(peer: int) -> void:
	_scenes.erase(peer)
	_later.erase(peer)
	looks.forget(peer)
	queues.erase(peer)
	_gates.forget(peer)
	_lines.erase(peer)
	interest.forget(peer)
	if connections.has(peer):
		print("server: disconnected %s" % connections[peer]["uuid"])
		connections.erase(peer)
	if local_server and is_host() and connections.is_empty():
		get_tree().quit(0)
		return
	if is_host() and roster.has(peer):
		if not _open:
			roster[roster.find(peer)] = 0  # a match is under way: the seat stays, empty
		else:
			roster.erase(peer)
		_roster_news = true
	_tell_later()


## Who is here has changed. It is noted at once and told once the engine has done with the word of
## it: two who go in the same moment are read together, and while the first is heard of the second
## still stands in the engine's list with its line gone, where anything sent to it is an error.
func _tell_later() -> void:
	if not _telling:
		_telling = true
		_tell_the_news.call_deferred()


func _tell_the_news() -> void:
	_telling = false
	var roster_too := _roster_news
	_roster_news = false
	if not online():
		return  # (this machine has left the game since)
	scenes_changed.emit()
	if roster_too:
		_send_seat_states()
		roster_changed.emit()


## Sends each connected peer only its own seat index and which seats are occupied (never other
## humans' peer IDs).
func _send_seat_states() -> void:
	seat_states.clear()
	for peer: int in roster:
		seat_states.append(1 if peer > 0 else 0)
	for i in roster.size():
		var peer := roster[i]
		if peer > 0 and peer != my_id():
			_set_seat_state.rpc_id(peer, i, seat_states)
	_relay_seat_styles()


@rpc("authority", "call_remote", "reliable")
func _set_seat_state(your_seat: int, states: Array) -> void:
	my_seat = your_seat
	seat_states.assign(states)
	looks.prune_seat_styles(seat_states)
	roster_changed.emit()


func _on_connected() -> void:
	pass  # the host sends the roster as soon as it sees us; the menu waits for that


func _on_failed() -> void:
	_drop(NOT_JOINED)


## A person is in the game once the host has sent them the roster, which it does only for those it
## has let in. A line that ends before that is a join that failed, though the engine counts it as
## connected: the host dropped them as the door shut, or refused them at a shut door without a word.
func _on_server_gone() -> void:
	_drop(NOT_JOINED if my_seat < 0 else "The host has left the game.")


## The host that is showing the game (this is an autoload, which no scene hands it to).
func _the_host() -> MatchHost:
	return get_tree().get_first_node_in_group(&"match_host") as MatchHost


## The game is gone: back to the first screen, which says why.
func _drop(reason: String) -> void:
	leave()
	var why := _refusal if _refusal != "" else reason
	farewell = why
	_refusal = ""
	disconnected.emit(why)  # (not `farewell`, which a listener clears while the rest still hear it)
	if online():
		return  # a listener (e.g. Sparring fallback) already started a new connection
	var shown := _the_host()
	if shown != null and (shown.current == null or shown.current.scene_file_path != MENU):
		get_tree().paused = false
		shown.go(MENU)
