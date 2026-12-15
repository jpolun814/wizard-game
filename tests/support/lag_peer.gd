class_name LagPeer
extends MultiplayerPeerExtension

## A line that delays and drops packets, for a scripted check of the network game over real ENet
## (Stage 3, Slice 8 of docs/handoff/29_authoritative_server.md). It wraps the MultiplayerPeer the
## game made (ENet, in a check) and passes every call through, except that each packet waits DELAY
## polls before it is handed on, in both directions.
##
## Why this and not a built-in: Godot 4 has no network conditioner, and ENet only reports its own
## statistics. The standard third-party options are LaggyMultiplayerPeer (a GDExtension, a binary
## that needs an owner's go-ahead) and netfox's network simulator (an addon the owner set aside in
## docs/handoff/29b_server_design_note.md). This wrapper is small and ships with no game build.
##
## Time is counted in polls. SceneMultiplayer polls once a process frame, so at the game's 60
## frames a second a delay of 50 ms is three polls. Loss applies only to the unreliable transfer
## modes: ENet already resends reliable packets below this line, and dropping one above it would
## break the rpc contract. Loss draws come from a generator seeded by Dice.salt (the WIZARD_SEED of
## a run), so a run drops the same packets every time.

const POLL_MS := 1000.0 / 60.0  # one poll at 60 frames a second

var _inner: MultiplayerPeer
var _delay := 0  # polls each packet waits
var _loss := 0.0  # chance an unreliable packet is dropped, 0 to 1
var _rng := RandomNumberGenerator.new()
var _polls := 0
var _waiting_in: Array = []   # [due poll, from, channel, mode, bytes], as received
var _ready_in: Array = []     # [from, channel, mode, bytes], due and waiting to be read
var _leaving: Array = []      # peers the inner line has dropped, not yet said gone here
var _waiting_out: Array = []  # [due poll, to, channel, mode, bytes], as the game sent them
var _target := 0
var _channel := 0
var _mode := TRANSFER_MODE_RELIABLE


## The peer as it is, unless WIZARD_LAG_MS (milliseconds each way) or WIZARD_LOSS (0 to 1) is set in
## the environment: then the same peer, behind a LagPeer. Only a check sets these.
static func maybe_wrap(inner: MultiplayerPeer) -> MultiplayerPeer:
	var lag_ms := OS.get_environment("WIZARD_LAG_MS").to_int()
	var loss := OS.get_environment("WIZARD_LOSS").to_float()
	if lag_ms <= 0 and loss <= 0.0:
		return inner
	var wrapped := LagPeer.new()
	wrapped._inner = inner
	# SceneMultiplayer learns of a connection and of a leaving peer from these signals, which the inner
	# peer emits when it polls; this line lets the wrapper say them too, or no handshake is ever begun.
	inner.peer_connected.connect(func(id: int) -> void: wrapped.emit_signal("peer_connected", id))
	# a leaving peer is said gone only after the packets it sent before leaving have been handed on (see _said_gone)
	inner.peer_disconnected.connect(func(id: int) -> void: wrapped._leaving.append(id))
	wrapped._delay = roundi(lag_ms / POLL_MS)
	wrapped._loss = clampf(loss, 0.0, 1.0)
	wrapped._rng.seed = hash([Dice.salt, "lag"])
	return wrapped


## The line this one wraps, for what only that line can be asked (its timeouts).
func inner() -> MultiplayerPeer:
	return _inner


func _poll() -> void:
	if _inner == null:
		return
	_inner.poll()
	_polls += 1
	while _inner.get_available_packet_count() > 0:
		var from := _inner.get_packet_peer()
		var channel := _inner.get_packet_channel()
		var mode := _inner.get_packet_mode()
		var bytes := _inner.get_packet()
		if mode != TRANSFER_MODE_RELIABLE and _loss > 0.0 and _rng.randf() < _loss:
			continue  # dropped on the way in
		_waiting_in.append([_polls + _delay, from, channel, mode, bytes])
	for item: Array in _waiting_in.duplicate():
		if item[0] <= _polls:
			_ready_in.append(item.slice(1))
			_waiting_in.erase(item)
	_said_gone()
	for item: Array in _waiting_out.duplicate():
		if item[0] <= _polls:
			_send_now(item[1], item[2], item[3], item[4])
			_waiting_out.erase(item)


## Says a dropped peer gone once none of its packets are still held here. Early, SceneMultiplayer would
## drop the peer from its list and then refuse the packets that were already on their way (an engine error).
func _said_gone() -> void:
	for id: int in _leaving.duplicate():
		if not _holds_packets_from(id):
			_leaving.erase(id)
			emit_signal("peer_disconnected", id)


func _holds_packets_from(id: int) -> bool:
	for item: Array in _waiting_in:
		if item[1] == id:
			return true
	for item: Array in _ready_in:
		if item[0] == id:
			return true
	return false


func _send_now(to: int, channel: int, mode: TransferMode, bytes: PackedByteArray) -> void:
	_inner.set_target_peer(to)
	_inner.set_transfer_channel(channel)
	_inner.set_transfer_mode(mode)
	_inner.put_packet(bytes)


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _mode != TRANSFER_MODE_RELIABLE and _loss > 0.0 and _rng.randf() < _loss:
		return OK  # dropped on the way out
	_waiting_out.append([_polls + _delay, _target, _channel, _mode, buffer])
	return OK


func _get_packet_script() -> PackedByteArray:
	return _ready_in.pop_front()[3] if not _ready_in.is_empty() else PackedByteArray()


func _get_available_packet_count() -> int:
	return _ready_in.size()


func _get_packet_peer() -> int:
	return _ready_in[0][0] if not _ready_in.is_empty() else 0


func _get_packet_channel() -> int:
	return _ready_in[0][1] if not _ready_in.is_empty() else 0


func _get_packet_mode() -> TransferMode:
	return _ready_in[0][2] if not _ready_in.is_empty() else TRANSFER_MODE_RELIABLE


func _get_max_packet_size() -> int:
	return _inner.get_max_packet_size()


func _get_connection_status() -> ConnectionStatus:
	return _inner.get_connection_status()


func _get_unique_id() -> int:
	return _inner.get_unique_id()


func _is_server() -> bool:
	return _inner.is_server()


func _is_server_relay_supported() -> bool:
	return false


func _is_refusing_new_connections() -> bool:
	return _inner.refuse_new_connections


func _set_refuse_new_connections(enable: bool) -> void:
	_inner.refuse_new_connections = enable


func _set_target_peer(peer: int) -> void:
	_target = peer


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _close() -> void:
	_inner.close()


func _disconnect_peer(peer: int, force: bool) -> void:
	_inner.disconnect_peer(peer, force)
