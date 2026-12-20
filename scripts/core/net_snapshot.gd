class_name NetSnapshot
extends RefCounted

## What the server tells each client about the wizards near it, and how a client draws between two
## of those (Stage 3, Slice 4 of docs/handoff/29_authoritative_server.md). The server simulates at
## 60 ticks a second and sends a snapshot every SEND_EVERY ticks (20 a second). A client draws the
## world a little behind the newest snapshot it has, so there is always one on each side of the
## moment it draws: that is the interpolation delay, two snapshot gaps (100 ms). It never guesses
## past the newest snapshot; a late packet shows as the world pausing, then catching up.

const SIM_TICKS_PER_SECOND := 60
const SEND_EVERY := 3  # ticks between snapshots: 60 / 3 = 20 a second
const DELAY_TICKS := 2 * SEND_EVERY  # the client draws this many ticks behind the newest snapshot
const MAX_BYTES := 8192
const MAX_BODIES := 8  # one per seat, at most
const MAX_NAMES := 16  # wizards named in a list at most (the seats, with room)
const MAX_NAME := 40  # characters in a wizard's name
const MAX_ROCKS := 16  # boulders told of at once, at most
const MAX_STATES := 32  # status bubbles told of at once, at most (there are 28 kinds)
const KEEP := 8  # snapshots a client holds at once
const HISTORY := 32  # snapshots each side keeps to take a delta from (1.6 seconds of them)
# the parts of a snapshot that come whole, and only when they differ from the baseline's
const WHOLE := ["shown", "fallen", "watch", "rocks", "states"]

## One snapshot for one client. `tick` is the server's tick; `ack` is the last of that client's
## input records the server has applied (the client replays the ones after it); `own` is the
## client's own wizard's state (WizardState.snapshot); `bodies` holds the other wizards this client
## is told of, keyed by peer id, as [position, velocity]. Three lists always come (see Interest):
## `shown`, the names of the wizards this client is told of (a likeness not named is not drawn);
## `fallen`, the names of every wizard that has fallen, seen or not, since a match ends on who is
## left; and `watch`, once this client's own wizard has fallen, [the name of the wizard whose view
## it is given, where that wizard is] (empty while it lives).
static func encode(tick: int, ack: int, own: Dictionary, bodies: Dictionary,
	shown := PackedStringArray(), fallen := PackedStringArray(), watch := [],
	rocks := {}, states := {}) -> PackedByteArray:
	return pack(plain(tick, ack, own, bodies, shown, fallen, watch, rocks, states))


## The whole snapshot as plain data: what is packed, and what a later snapshot is told apart from.
static func plain(tick: int, ack: int, own: Dictionary, bodies: Dictionary,
	shown: PackedStringArray, fallen: PackedStringArray, watch: Array, rocks: Dictionary,
	states: Dictionary) -> Dictionary:
	# (a state with no end, such as the waiting room's endless stamina, has an infinite clock: it
	# goes as -1, the clock a state has when it has none)
	var clocks := {}
	for name: String in states:
		var seconds := float(states[name])
		clocks[name] = seconds if is_finite(seconds) and seconds < 1.0e8 else -1.0
	return {"tick": tick, "ack": ack, "own": own, "bodies": bodies, "shown": shown,
		"fallen": fallen, "watch": watch, "rocks": rocks, "states": clocks}


## A snapshot as a packet's bytes, packed with the engine's own compression (plain, it is bigger
## than one packet, about 1392 bytes, and a snapshot split in two is lost when either half is).
## Given
## `base`, a snapshot the client is known to hold (its acknowledgement came back), only what differs
## from it is sent: the own state's changed fields, the bodies that moved, the lists that changed.
## That is delta compression against an acknowledged baseline (Valve's Source networking, Glenn
## Fiedler's "Snapshot Compression"). An empty `base` sends the whole snapshot.
static func pack(whole: Dictionary, base := {}) -> PackedByteArray:
	var sent := whole
	if not base.is_empty():
		sent = {"tick": whole["tick"], "ack": whole["ack"], "base": base["tick"]}
		var changed := {}
		var gone: Array = []
		var was: Dictionary = base["own"]
		var now: Dictionary = whole["own"]
		for key: Variant in now:
			if not was.has(key) or was[key] != now[key]:
				changed[key] = now[key]
		for key: Variant in was:
			if not now.has(key):
				gone.append(key)
		if not changed.is_empty():
			sent["own"] = changed
		if not gone.is_empty():
			sent["own_gone"] = gone
		var moved := {}
		var left: Array = []
		var then: Dictionary = base["bodies"]
		var here: Dictionary = whole["bodies"]
		for seat: Variant in here:
			if not then.has(seat) or then[seat] != here[seat]:
				moved[seat] = here[seat]
		for seat: Variant in then:
			if not here.has(seat):
				left.append(seat)
		if not moved.is_empty():
			sent["bodies"] = moved
		if not left.is_empty():
			sent["bodies_gone"] = left
		for key: String in WHOLE:
			if whole[key] != base[key]:
				sent[key] = whole[key]
	return var_to_bytes(sent).compress(FileAccess.COMPRESSION_DEFLATE)


## The whole snapshot a delta packet stands for, made from the baseline the client holds, or null
## when it is not a delta of one it holds. What the delta says is checked after, like any snapshot.
static func _patched(delta: Dictionary, held: Dictionary) -> Variant:
	if typeof(delta["base"]) != TYPE_INT or not held.has(delta["base"]):
		return null
	var base: Dictionary = held[delta["base"]]
	var own: Variant = delta.get("own", {})
	var own_gone: Variant = delta.get("own_gone", [])
	var moved: Variant = delta.get("bodies", {})
	var left: Variant = delta.get("bodies_gone", [])
	if not (own is Dictionary and own_gone is Array and moved is Dictionary and left is Array):
		return null
	var whole := {"tick": delta["tick"], "ack": delta["ack"]}
	var merged: Dictionary = (base["own"] as Dictionary).duplicate()
	merged.merge(own, true)
	for key: Variant in own_gone:
		merged.erase(key)
	whole["own"] = merged
	var seats: Dictionary = (base["bodies"] as Dictionary).duplicate()
	seats.merge(moved, true)
	for seat: Variant in left:
		seats.erase(seat)
	whole["bodies"] = seats
	for key: String in WHOLE:
		whole[key] = delta[key] if delta.has(key) else base[key]
	return whole


## The snapshot in a packet as {"tick", "ack", "own", "bodies", "shown", "fallen", "watch"}, or
## null when the packet is not one: too big, not a dictionary, no whole-number tick or ack, no own
## state, a body that is not two vectors, a list of names that is not a few short strings, a watch
## that is not a name and a place, or a number that is not finite. A bad snapshot is dropped, never
## used.
static func decode(bytes: PackedByteArray, held := {}) -> Variant:
	var plain: Variant = _unpack(bytes, held)
	if plain == null or not _header_ok(plain):
		return null
	var bodies: Variant = _bodies_from(plain["bodies"])
	if bodies == null:
		return null
	var shown: Variant = plain.get("shown", PackedStringArray())
	var fallen: Variant = plain.get("fallen", PackedStringArray())
	var watch: Variant = plain.get("watch", [])
	var rocks: Variant = plain.get("rocks", {})
	var states: Variant = plain.get("states", {})
	if (not _names(shown) or not _names(fallen) or not _watch_ok(watch)
			or not _rocks_ok(rocks) or not _states_ok(states)):
		return null
	return {"tick": plain["tick"], "ack": plain["ack"], "own": plain["own"], "bodies": bodies,
		"shown": shown, "fallen": fallen, "watch": watch, "rocks": rocks, "states": states}


static func _unpack(bytes: PackedByteArray, held: Dictionary) -> Variant:
	if bytes.is_empty() or bytes.size() > MAX_BYTES:
		return null
	# (unpacked to MAX_BYTES and no further, whatever the packet claims)
	var unpacked := bytes.decompress_dynamic(MAX_BYTES, FileAccess.COMPRESSION_DEFLATE)
	if unpacked.is_empty():
		return null
	var plain: Variant = bytes_to_var(unpacked)
	if not (plain is Dictionary):
		return null
	if plain.has("base") and plain.has("tick") and plain.has("ack"):
		# a delta: made whole from the baseline this machine holds (none: it is dropped, and the
		# server goes on from the snapshot this machine last acknowledged)
		return _patched(plain, held)
	return plain


static func _header_ok(plain: Dictionary) -> bool:
	for key: String in ["tick", "ack", "own", "bodies"]:
		if not plain.has(key):
			return false
	if typeof(plain["tick"]) != TYPE_INT or typeof(plain["ack"]) != TYPE_INT:
		return false
	return plain["own"] is Dictionary and _own_finite(plain["own"])


static func _bodies_from(raw: Variant) -> Variant:
	if not (raw is Dictionary) or (raw as Dictionary).size() > MAX_BODIES:
		return null
	var out := {}
	for seat: Variant in raw:
		var body: Variant = raw[seat]
		if typeof(seat) != TYPE_INT or not (body is Array) or (body as Array).size() != 2:
			return null
		var pos: Variant = body[0]
		var vel: Variant = body[1]
		if typeof(pos) != TYPE_VECTOR2 or typeof(vel) != TYPE_VECTOR2:
			return null
		if not (is_finite(pos.x) and is_finite(pos.y) and is_finite(vel.x) and is_finite(vel.y)):
			return null
		out[seat] = [pos, vel]
	return out


static func _watch_ok(watch: Variant) -> bool:
	return (watch is Array and ((watch as Array).is_empty() or (
		(watch as Array).size() == 2 and (watch[0] is String)
		and (watch[0] as String).length() <= MAX_NAME
		and typeof(watch[1]) == TYPE_VECTOR2 and _finite(watch[1]))))


## True when a value is a person's status bubbles: a few short names, each with the seconds it has
## left (finite; -1 when it is on no clock).
static func _states_ok(value: Variant) -> bool:
	if not (value is Dictionary) or (value as Dictionary).size() > MAX_STATES:
		return false
	for name: Variant in value:
		if not (name is String) or (name as String).length() > MAX_NAME:
			return false
		if typeof(value[name]) != TYPE_FLOAT or not is_finite(value[name]):
			return false
	return true


## True when a value is a few boulders: each a short name and then [position, turn, velocity], all
## finite.
static func _rocks_ok(value: Variant) -> bool:
	if not (value is Dictionary) or (value as Dictionary).size() > MAX_ROCKS:
		return false
	for name: Variant in value:
		var rock: Variant = value[name]
		if not (name is String) or (name as String).length() > MAX_NAME or not (rock is Array):
			return false
		if (rock as Array).size() != 3 or typeof(rock[0]) != TYPE_VECTOR2:
			return false
		if typeof(rock[1]) != TYPE_FLOAT or typeof(rock[2]) != TYPE_VECTOR2:
			return false
		if not (_finite(rock[0]) and is_finite(rock[1]) and _finite(rock[2])):
			return false
	return true


## True when a value is a short list of short names.
static func _names(value: Variant) -> bool:
	if not (value is PackedStringArray) or (value as PackedStringArray).size() > MAX_NAMES:
		return false
	for name: String in value:
		if name.length() > MAX_NAME:
			return false
	return true


## The own state's numbers are finite, except that `firm` (where the wizard last stood firmly) is
## Vector2.INF until it has stood anywhere: a wizard still falling in, or one that flies, has that.
static func _own_finite(own: Dictionary) -> bool:
	var rest := own.duplicate()
	if rest.get("firm") is Vector2 and rest["firm"] == Vector2.INF:
		rest.erase("firm")
	return _finite(rest)


## True when every number in a value (nested dictionaries and arrays included) is finite.
static func _finite(value: Variant) -> bool:
	var ok := true
	if value is float:
		ok = is_finite(value)
	elif value is Vector2:
		ok = is_finite(value.x) and is_finite(value.y)
	elif value is Dictionary:
		for key: Variant in value:
			if not _finite(value[key]):
				ok = false
				break
	elif value is Array:
		for item: Variant in value:
			if not _finite(item):
				ok = false
				break
	return ok


## What the server has sent one person and which of it that person has acknowledged: the baseline
## the next snapshot is a delta from.
class Line:
	extends RefCounted

	var acked := -1  # the newest tick the person said it holds
	var _sent := {}  # tick -> the snapshot as sent, the last HISTORY of them

	## The packet for a snapshot: a delta from the acknowledged one while the server still holds it.
	func pack(whole: Dictionary) -> PackedByteArray:
		var base: Dictionary = _sent.get(acked, {})
		_sent[whole["tick"]] = whole
		while _sent.size() > NetSnapshot.HISTORY:
			_sent.erase(_sent.keys()[0])
		return NetSnapshot.pack(whole, base)

	## The person says it holds the snapshot of this tick. One never sent, or older than the last
	## acknowledged, changes nothing.
	func ack(tick: int) -> void:
		if _sent.has(tick) and tick > acked:
			acked = tick


## What a client has made whole, by tick: the baselines the server's deltas are taken from.
class Held:
	extends RefCounted

	var snaps := {}  # tick -> the whole snapshot, the last HISTORY of them

	func keep(snap: Dictionary) -> void:
		snaps[snap["tick"]] = snap
		while snaps.size() > NetSnapshot.HISTORY:
			snaps.erase(snaps.keys()[0])


## The snapshots a client holds, oldest first, and the drawing of the world between them.
class Buffer:
	extends RefCounted

	var _snaps: Array[Dictionary] = []  # each {"tick", "bodies"}, in tick order

	## Keeps a snapshot if it is newer than the ones held. A late or repeated one is dropped.
	func add(snap: Dictionary) -> void:
		if not _snaps.is_empty() and int(snap["tick"]) <= int(_snaps[-1]["tick"]):
			return
		_snaps.append(snap)
		while _snaps.size() > NetSnapshot.KEEP:
			_snaps.pop_front()

	## The bodies as they should be drawn at the newest tick minus the delay: each seat's [position,
	## velocity] blended between the two snapshots around that tick. Before the oldest snapshot the
	## oldest is drawn; after the newest, the newest (no guessing past it). Empty while nothing is
	## held.
	func at_delay() -> Dictionary:
		if _snaps.is_empty():
			return {}
		var newest: int = int(_snaps[-1]["tick"])
		var when := newest - NetSnapshot.DELAY_TICKS
		if when <= int(_snaps[0]["tick"]):
			return _snaps[0]["bodies"]
		for i in range(_snaps.size() - 1):
			var a: Dictionary = _snaps[i]
			var b: Dictionary = _snaps[i + 1]
			var ta := int(a["tick"])
			var tb := int(b["tick"])
			if when >= ta and when <= tb:
				return _between(a["bodies"], b["bodies"], float(when - ta) / float(tb - ta))
		return _snaps[-1]["bodies"]


	## Each seat in both snapshots is blended by `t` (0 at a, 1 at b). A seat in only one is taken as
	## it is there: a body that just came into view, or went out, does not slide in from nowhere.
	static func _between(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
		var out := {}
		for seat: Variant in b:
			if a.has(seat):
				var pa: Vector2 = a[seat][0]
				var pb: Vector2 = b[seat][0]
				var va: Vector2 = a[seat][1]
				var vb: Vector2 = b[seat][1]
				out[seat] = [pa.lerp(pb, t), va.lerp(vb, t)]
			else:
				out[seat] = b[seat]
		for seat: Variant in a:
			if not out.has(seat):
				out[seat] = a[seat]
		return out
