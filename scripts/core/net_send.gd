class_name NetSend
extends RefCounted

## Interest-scoped RPC delivery helpers (#475 Phase C).
## Keeps filtered broadcast logic separate from Interest's visibility calculations
## and Net's connection lifecycle.
##
## Ephemeral events (sounds, swings, shots, transient movement) use `near()` / `seeing()`.
## Persistent world-state events (dropped spoils/bells, bell bonds, damaged walls) use
## `persistent()`, which sends immediately to peers currently in range and lazily delivers
## once to any other peer when its Interest window first reaches that point.

const MAX_PENDING := 512

static var _pending_arena_id := 0
static var _pending: Array[Dictionary] = []  # [{node, method, at, args, sent: {peer: true}}]


## Calls a method only on peers whose Interest window contains `at` (grown by `extra`).
static func near(node: Node, method: StringName, at: Vector2, args: Array = [],
		extra := 0.0) -> void:
	if not Net.online():
		return
	for peer in Net.peers_here():
		if Net.interest.active and not Net.interest.sees_point(peer, at, extra):
			continue
		node.callv(&"rpc_id", [peer, method] + args)


## Calls a method only on peers that are currently told of `wizard` by Interest.
static func seeing(node: Node, wizard: Wizard, method: StringName, args: Array = []) -> void:
	if not Net.online():
		return
	for peer in Net.peers_here():
		if Net.interest.active and not Net.interest.tells(peer, wizard):
			continue
		node.callv(&"rpc_id", [peer, method] + args)


## Sends a persistent world-state change immediately to peers that currently see `at`, and
## remembers it so peers that come within range later receive it once (no leak while off-screen,
## no missing spoils/bells/wall damage when walking over later).
static func persistent(arena: Arena, node: Node, method: StringName, at: Vector2,
		args: Array = [], extra := 0.0) -> void:
	if not Net.online():
		return
	var aid := arena.get_instance_id() if arena != null else 0
	if aid != _pending_arena_id:
		_pending.clear()
		_pending_arena_id = aid
	var sent := {}
	for peer in Net.peers_here():
		if not Net.interest.active or Net.interest.sees_point(peer, at, extra):
			node.callv(&"rpc_id", [peer, method] + args)
			sent[peer] = true
	if Net.interest.active:
		_pending.append({"node": node, "method": method, "at": at, "args": args,
			"extra": extra, "sent": sent})
		while _pending.size() > MAX_PENDING:
			_pending.pop_front()


## Delivers any queued persistent events whose position has entered a peer's Interest window.
## Called on the server right after `interest.refresh()`.
static func flush_pending(arena: Arena, here: Array) -> void:
	if _pending.is_empty():
		return
	if arena == null or arena.get_instance_id() != _pending_arena_id:
		_pending.clear()
		_pending_arena_id = arena.get_instance_id() if arena != null else 0
		return
	var keep: Array[Dictionary] = []
	for item: Dictionary in _pending:
		var node: Node = item["node"]
		if not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var sent: Dictionary = item["sent"]
		var at: Vector2 = item["at"]
		var extra: float = item["extra"]
		var missing := false
		for peer: int in here:
			if not Net.is_here(peer) or sent.has(peer):
				continue
			if Net.interest.sees_point(peer, at, extra):
				node.callv(&"rpc_id", [peer, item["method"]] + (item["args"] as Array))
				sent[peer] = true
			else:
				missing = true
		if missing:
			keep.append(item)
	_pending = keep


## Drops all queued persistent events (called when leaving a network game).
static func clear() -> void:
	_pending.clear()
	_pending_arena_id = 0
