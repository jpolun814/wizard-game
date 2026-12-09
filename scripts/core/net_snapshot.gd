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
const KEEP := 8  # snapshots a client holds at once

## One snapshot for one client. `tick` is the server's tick; `ack` is the last of that client's
## input records the server has applied (the client replays the ones after it); `own` is the
## client's own wizard's state (WizardState.snapshot); `bodies` holds every other wizard, keyed by
## its peer id, as [position, velocity].
static func encode(tick: int, ack: int, own: Dictionary, bodies: Dictionary) -> PackedByteArray:
	# packed with the engine's own compression: plain, it is bigger than one packet (about 1392
	# bytes), and a snapshot split in two is lost when either half is
	return var_to_bytes({"tick": tick, "ack": ack, "own": own, "bodies": bodies}).compress(
		FileAccess.COMPRESSION_DEFLATE)


## The snapshot in a packet as {"tick", "ack", "own", "bodies"}, or null when the packet is not one:
## too big, not a dictionary, no whole-number tick or ack, no own state, a body that is not two
## vectors, or a number that is not finite. A bad snapshot is dropped, never used.
static func decode(bytes: PackedByteArray) -> Variant:
	if bytes.is_empty() or bytes.size() > MAX_BYTES:
		return null
	# (unpacked to MAX_BYTES and no further, whatever the packet claims)
	var unpacked := bytes.decompress_dynamic(MAX_BYTES, FileAccess.COMPRESSION_DEFLATE)
	if unpacked.is_empty():
		return null
	var plain: Variant = bytes_to_var(unpacked)
	if not (plain is Dictionary):
		return null
	for key: String in ["tick", "ack", "own", "bodies"]:
		if not plain.has(key):
			return null
	if typeof(plain["tick"]) != TYPE_INT or typeof(plain["ack"]) != TYPE_INT:
		return null
	if not (plain["own"] is Dictionary) or not _own_finite(plain["own"]):
		return null
	var bodies: Variant = plain["bodies"]
	if not (bodies is Dictionary) or (bodies as Dictionary).size() > MAX_BODIES:
		return null
	var out := {}
	for seat: Variant in bodies:
		var body: Variant = bodies[seat]
		if typeof(seat) != TYPE_INT or not (body is Array) or (body as Array).size() != 2:
			return null
		var pos: Variant = body[0]
		var vel: Variant = body[1]
		if typeof(pos) != TYPE_VECTOR2 or typeof(vel) != TYPE_VECTOR2:
			return null
		if not (is_finite(pos.x) and is_finite(pos.y) and is_finite(vel.x) and is_finite(vel.y)):
			return null
		out[seat] = [pos, vel]
	return {"tick": plain["tick"], "ack": plain["ack"], "own": plain["own"], "bodies": out}


## The own state's numbers are finite, except that `firm` (where the wizard last stood firmly) is
## Vector2.INF until it has stood anywhere: a wizard still falling in, or one that flies, has that.
static func _own_finite(own: Dictionary) -> bool:
	var rest := own.duplicate()
	if rest.get("firm") is Vector2 and rest["firm"] == Vector2.INF:
		rest.erase("firm")
	return _finite(rest)


## True when every number in a value (nested dictionaries and arrays included) is finite.
static func _finite(value: Variant) -> bool:
	if value is float:
		return is_finite(value)
	if value is Vector2:
		return is_finite(value.x) and is_finite(value.y)
	if value is Dictionary:
		for key: Variant in value:
			if not _finite(value[key]):
				return false
		return true
	if value is Array:
		for item: Variant in value:
			if not _finite(item):
				return false
		return true
	return true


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
