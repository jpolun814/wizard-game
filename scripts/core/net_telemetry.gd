class_name NetTelemetry
extends RefCounted

## ENet telemetry and sustained high-ping protection (`#475 Phase E`, `#458`).
## Reads `PEER_ROUND_TRIP_TIME` and host byte counters, configures ENet packet throttling, and
## tracks peers whose ping stays above `HIGH_PING_MS` long enough to warn and then disconnect.

const HIGH_PING_MS := 500
const WARN_AFTER_MS := 5000       # sustained >500 ms before warning the peer
const KICK_AFTER_MS := 15000      # sustained >500 ms before disconnecting the peer
# ENet throttle defaults (#458): 5s interval, gentle +2 acceleration, -2 deceleration
const THROTTLE_INTERVAL_MS := 5000
const THROTTLE_ACCEL := 2
const THROTTLE_DECEL := 2

var ping_ms := 0                  # client-side measured RTT to server (ms)
var server_tick_ms := 0.0         # latest server physics tick duration (ms)
var sent_bytes := 0
var received_bytes := 0

var _high_since := {}             # peer -> ms when RTT first crossed HIGH_PING_MS
var _warned := {}                 # peer -> true once warning was emitted


## Applies standard ENet throttle configuration so transient stalls do not fall back to stalled
## reliable delivery (#458).
static func configure_peer(peer: ENetPacketPeer) -> void:
	if peer != null:
		peer.throttle_configure(THROTTLE_INTERVAL_MS, THROTTLE_ACCEL, THROTTLE_DECEL)


## Reads current RTT (ms) for a specific ENet peer, or 0 if unavailable.
static func rtt_of(mp: MultiplayerPeer, peer_id: int) -> int:
	if mp is ENetMultiplayerPeer:
		var enet_peer := (mp as ENetMultiplayerPeer).get_peer(peer_id)
		if enet_peer != null:
			return int(enet_peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
	return 0


## Applies timeout and throttle settings to a connected ENet peer.
static func prepare_peer(mp: MultiplayerPeer, peer_id: int, silent_ms: int) -> void:
	if mp is ENetMultiplayerPeer:
		var enet_peer := (mp as ENetMultiplayerPeer).get_peer(peer_id)
		if enet_peer != null:
			enet_peer.set_timeout(0, silent_ms, silent_ms)
			configure_peer(enet_peer)


## Returns the remote IP address for an ENet peer, or empty if not over ENet.
static func address_of(mp: MultiplayerPeer, peer_id: int) -> String:
	if mp is ENetMultiplayerPeer:
		var enet_peer := (mp as ENetMultiplayerPeer).get_peer(peer_id)
		if enet_peer != null:
			return enet_peer.get_remote_address()
	return ""


## Samples client-side ENet RTT and host sent/received byte counters.
func sample_client(mp: MultiplayerPeer) -> void:
	if not (mp is ENetMultiplayerPeer):
		return
	var enet := mp as ENetMultiplayerPeer
	ping_ms = rtt_of(enet, 1)
	if enet.host != null:
		sent_bytes = int(enet.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA))
		received_bytes = int(enet.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA))


## Updates sustained high-ping state for `peer`. Returns `"ok"`, `"warn"`, `"high"`, or `"kick"`.
func check_peer_ping(peer: int, rtt_ms: int, now_ms: int) -> String:
	if rtt_ms <= HIGH_PING_MS:
		_high_since.erase(peer)
		_warned.erase(peer)
		return "ok"
	if not _high_since.has(peer):
		_high_since[peer] = now_ms
		return "ok"
	var duration := now_ms - int(_high_since[peer])
	if duration >= KICK_AFTER_MS:
		return "kick"
	if duration >= WARN_AFTER_MS:
		if not _warned.has(peer):
			_warned[peer] = true
			return "warn"
		return "high"
	return "ok"


## Resets all measured counters and high-ping tracking (called on Net.leave()).
func reset() -> void:
	ping_ms = 0
	server_tick_ms = 0.0
	sent_bytes = 0
	received_bytes = 0
	_high_since.clear()
	_warned.clear()


## Clears high-ping tracking for a disconnected peer.
func forget(peer: int) -> void:
	_high_since.erase(peer)
	_warned.erase(peer)
