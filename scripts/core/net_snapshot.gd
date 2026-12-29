class_name NetSnapshot
extends RefCounted

## What the server tells each client about the wizards near it (#475 Phase C).
## The server simulates at 60 ticks a second and sends a snapshot every SEND_EVERY ticks (20 Hz).
## Each visible wizard's complete replicated state travels inside the same atomic delta-compressed
## packet, eliminating split-channel visibility races and 60 Hz synchronizer stomping.

const SIM_TICKS_PER_SECOND := 60
const SEND_EVERY := 3  # ticks between snapshots: 60 / 3 = 20 a second
const DELAY_TICKS := 2 * SEND_EVERY  # how far behind a client is reckoned to draw others (Interest)
const MAX_BYTES := 16384
const MAX_BODIES := 8  # one per seat, at most
const MAX_NAMES := 16  # wizards named in a list at most (the seats, with room)
const MAX_NAME := 40  # characters in a wizard's name
const MAX_ROCKS := 16  # boulders told of at once, at most
const MAX_STATES := 32  # status bubbles told of at once, at most (there are 28 kinds)
const MAX_STROKE := 256  # thinned points in a wizard's drawn stroke at most
const MAX_WORDS := 128  # characters in a wizard's typed chant at most
const HISTORY := 32  # snapshots each side keeps to take a delta from (1.6 seconds of them)
# the parts of a snapshot that come whole, and only when they differ from the baseline's
const WHOLE := ["shown", "fallen", "watch", "rocks", "states", "watch_hud"]

## One snapshot for one client. `tick` is the server's tick; `ack` is the last of that client's
## input records the server has applied (the client replays the ones after it); `own` is the
## client's own wizard's state (WizardState.snapshot); `bodies` holds the other wizards this client
## is told of, keyed by uniform Seat<k> name, as a dict of replicated fields. Three lists always
## come (see Interest):
## `shown`, the names of the wizards this client is told of (a likeness not named is not drawn);
## `fallen`, the names of every wizard that has fallen, seen or not, since a match ends on who is
## left; and `watch`, once this client's own wizard has fallen, [the name of the wizard whose view
## it is given, where that wizard is] (empty while it lives). `watch_hud` carries that watched
## wizard's stamina/max/states for fallen spectators.
static func encode(tick: int, ack: int, own: Dictionary, bodies: Dictionary,
	shown := PackedStringArray(), fallen := PackedStringArray(), watch := [],
	rocks := {}, states := {}, watch_hud := {}) -> PackedByteArray:
	return pack(plain(tick, ack, own, bodies, shown, fallen, watch, rocks, states, watch_hud))


## The whole snapshot as plain data: what is packed, and what a later snapshot is told apart from.
static func plain(tick: int, ack: int, own: Dictionary, bodies: Dictionary,
	shown: PackedStringArray, fallen: PackedStringArray, watch: Array, rocks: Dictionary,
	states: Dictionary, watch_hud := {}) -> Dictionary:
	# (a state with no end, such as the waiting room's endless stamina, has an infinite clock: it
	# goes as -1, the clock a state has when it has none)
	var clocks := {}
	for name: String in states:
		var seconds := float(states[name])
		clocks[name] = seconds if is_finite(seconds) and seconds < 1.0e8 else -1.0
	return {"tick": tick, "ack": ack, "own": own, "bodies": bodies, "shown": shown,
		"fallen": fallen, "watch": watch, "rocks": rocks, "states": clocks,
		"watch_hud": watch_hud}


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
		for wname: Variant in here:
			if not then.has(wname):
				moved[wname] = here[wname]
			else:
				var prev_body: Dictionary = then[wname]
				var curr_body: Dictionary = here[wname]
				var bdiff := {}
				for field: Variant in curr_body:
					if not prev_body.has(field) or prev_body[field] != curr_body[field]:
						bdiff[field] = curr_body[field]
				if not bdiff.is_empty():
					moved[wname] = bdiff
		for wname: Variant in then:
			if not here.has(wname):
				left.append(wname)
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
	for wname: Variant in moved:
		var patch: Variant = moved[wname]
		if not (patch is Dictionary):
			return null
		if seats.has(wname) and seats[wname] is Dictionary:
			var merged_body: Dictionary = (seats[wname] as Dictionary).duplicate()
			merged_body.merge(patch, true)
			seats[wname] = merged_body
		else:
			seats[wname] = (patch as Dictionary).duplicate()
	for wname: Variant in left:
		seats.erase(wname)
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
	var watch_hud: Variant = plain.get("watch_hud", {})
	if (not _names(shown) or not _names(fallen) or not _watch_ok(watch)
			or not _rocks_ok(rocks) or not _states_ok(states)
			or not (watch_hud is Dictionary and _finite(watch_hud))):
		return null
	return {"tick": plain["tick"], "ack": plain["ack"], "own": plain["own"], "bodies": bodies,
		"shown": shown, "fallen": fallen, "watch": watch, "rocks": rocks, "states": states,
		"watch_hud": watch_hud}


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
	for wname: Variant in raw:
		var body: Variant = raw[wname]
		if not _body_ok(wname, body):
			return null
		out[wname] = body
	return out


## Validates one wizard entry inside a decoded NetSnapshot's `bodies` dictionary.
static func _body_ok(wname: Variant, body: Variant) -> bool:
	if not (wname is String) or (wname as String).length() > MAX_NAME or not (body is Dictionary):
		return false
	var b: Dictionary = body
	if (not b.has("pos") or not b.has("vel")
			or typeof(b["pos"]) != TYPE_VECTOR2 or typeof(b["vel"]) != TYPE_VECTOR2):
		return false
	if b.has("states") and not _states_ok(b["states"]):
		return false
	if b.has("stroke") and (not (b["stroke"] is PackedVector2Array)
			or (b["stroke"] as PackedVector2Array).size() > MAX_STROKE):
		return false
	if b.has("words") and (not (b["words"] is String)
			or (b["words"] as String).length() > MAX_WORDS):
		return false
	return _finite(b)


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
	elif value is PackedVector2Array:
		for point: Vector2 in value:
			if not (is_finite(point.x) and is_finite(point.y)):
				ok = false
				break
	elif value is Color:
		ok = is_finite(value.r) and is_finite(value.g) and is_finite(value.b) and is_finite(value.a)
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
