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
## remembers it on the arena so peers that come within range later receive it once (no leak while
## off-screen, no missing spoils/bells/wall damage when walking over later).
static func persistent(arena: Arena, node: Node, method: StringName, at: Vector2,
		args: Array = [], extra := 0.0) -> void:
	if not Net.online():
		return
	var sent := {}
	for peer in Net.peers_here():
		if not Net.interest.active or Net.interest.sees_point(peer, at, extra):
			node.callv(&"rpc_id", [peer, method] + args)
			sent[peer] = true
	if arena != null and Net.interest.active:
		arena.net_pending.append({"node": node, "method": method, "at": at, "args": args,
			"extra": extra, "sent": sent})
		while arena.net_pending.size() > MAX_PENDING:
			arena.net_pending.pop_front()


## Drops queued persistent events matching `method` (and optionally `first_arg`) so a pickup or
## bell that was already taken never spawns on a distant peer later.
static func cancel_pending(arena: Arena, method: StringName, first_arg: Variant = null) -> void:
	if arena == null or arena.net_pending.is_empty():
		return
	var keep: Array[Dictionary] = []
	for item: Dictionary in arena.net_pending:
		var args: Array = item["args"]
		var matches: bool = item["method"] == method and (
			first_arg == null or (not args.is_empty() and args[0] == first_arg))
		if not matches:
			keep.append(item)
	arena.net_pending = keep


## Delivers any queued persistent events whose position has entered a peer's Interest window.
## Called on the server right after `interest.refresh()`.
static func flush_pending(arena: Arena, here: Array) -> void:
	if arena == null or arena.net_pending.is_empty():
		return
	var keep: Array[Dictionary] = []
	for item: Dictionary in arena.net_pending:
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
	arena.net_pending = keep


## Kept for callers clearing network session state; per-arena queues free with their arena.
static func clear() -> void:
	pass
