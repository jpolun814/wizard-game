class_name NetAbuse
extends RefCounted

## Server-side abuse hardening helpers (`#475 Phase E`):
## - Per-IP connection rate limiting
## - Malformed-input strike counter leading to kick
## - Per-peer rate limits on secondary client RPCs (`ask_insight`, `_said_style`, `_said_scene`,
##   `_stepped_in`, etc.)

const CONNECT_LIMIT := 6        # max new connection attempts per IP within CONNECT_WINDOW_MS
const CONNECT_WINDOW_MS := 10000
const MAX_MALFORMED_STRIKES := 10
const RPC_LIMIT := 20           # default max calls per RPC key per peer within RPC_WINDOW_MS
const RPC_WINDOW_MS := 2000

const MAX_TRACKED_IPS := 512

var _connects := {}   # ip -> Array[int] (timestamps ms)
var _strikes := {}    # peer -> int
var _rpc_hits := {}   # peer -> {key: Array[int]}


## Returns true if a new connection from `ip` is allowed under the per-IP rate limit.
func allow_connect(ip: String, now_ms: int) -> bool:
	if ip == "":
		return true
	if _connects.size() > MAX_TRACKED_IPS:
		_prune_connects(now_ms)
	var hits: Array = _connects.get(ip, [])
	var cutoff := now_ms - CONNECT_WINDOW_MS
	var kept: Array = []
	for ts: int in hits:
		if ts >= cutoff:
			kept.append(ts)
	if kept.size() >= CONNECT_LIMIT:
		_connects[ip] = kept
		return false
	kept.append(now_ms)
	_connects[ip] = kept
	return true


func _prune_connects(now_ms: int) -> void:
	var cutoff := now_ms - CONNECT_WINDOW_MS
	for ip: String in _connects.keys():
		var kept: Array = []
		for ts: int in _connects[ip]:
			if ts >= cutoff:
				kept.append(ts)
		if kept.is_empty():
			_connects.erase(ip)
		else:
			_connects[ip] = kept


## Records a malformed input packet for `peer`. Returns true once strikes reach the kick limit.
func add_malformed_strike(peer: int) -> bool:
	var count := int(_strikes.get(peer, 0)) + 1
	_strikes[peer] = count
	return count >= MAX_MALFORMED_STRIKES


## Returns the current malformed-packet strike count for `peer`.
func strikes_of(peer: int) -> int:
	return int(_strikes.get(peer, 0))


## Returns true if `peer` may call the named RPC right now under its rolling-window limit.
func allow_rpc(peer: int, key: String, now_ms: int, limit := RPC_LIMIT,
		window_ms := RPC_WINDOW_MS) -> bool:
	if not _rpc_hits.has(peer):
		_rpc_hits[peer] = {}
	var by_key: Dictionary = _rpc_hits[peer]
	var hits: Array = by_key.get(key, [])
	var cutoff := now_ms - window_ms
	var kept: Array = []
	for ts: int in hits:
		if ts >= cutoff:
			kept.append(ts)
	if kept.size() >= limit:
		by_key[key] = kept
		return false
	kept.append(now_ms)
	by_key[key] = kept
	return true


## Clears all tracking state for a disconnected peer.
func forget(peer: int) -> void:
	_strikes.erase(peer)
	_rpc_hits.erase(peer)
