class_name NetInput
extends RefCounted

## The wire form of a person's input records, and the limits the server holds a client to (Stage 3,
## Slice 3 of docs/handoff/29_authoritative_server.md). A client sends its last few records in
## every packet, so one lost packet does not lose a tick: the next one carries it again. A packet
## that is too big, has a field of the wrong kind, or asks for a value out of range is ignored. A
## client that sends packets faster than MAX_PACKETS_PER_SECOND is disconnected: the abuse limit.

const RECORDS_PER_PACKET := 4  # the client sends its last this many records in each packet
const MAX_BYTES := 4096  # a packet bigger than this is refused before it is read
const MAX_PACKETS_PER_SECOND := 90  # the client sends 60 a second; 90 leaves room for a burst
const MAX_CURSOR_POINTS := 240  # mouse samples in one tick: far more than a person can draw
const MAX_TYPED := 64  # letters typed in one tick

# the kind each field must be, and its range where it has one (null: no range). Anything missing
# from a record is taken as the record's default, so only what is sent is checked.
const FIELDS := {
	"tick": [TYPE_INT, 0, 2147483647],
	"walk": [TYPE_FLOAT, -1.0, 1.0],
	"fly": [TYPE_FLOAT, -1.0, 1.0],
	"decoy": [TYPE_FLOAT, -1.0, 1.0],
	"jump_strength": [TYPE_FLOAT, 0.0, 1.0],
	"buttons": [TYPE_INT, 0, 7],
	"jump": [TYPE_BOOL],
	"jump_released": [TYPE_BOOL],
	"down": [TYPE_BOOL],
	"drop": [TYPE_BOOL],
	"dive": [TYPE_BOOL],
	"climb": [TYPE_BOOL],
	"let_go": [TYPE_BOOL],
	"punch": [TYPE_BOOL],
	"read": [TYPE_BOOL],
	"enter": [TYPE_BOOL],
	"escape": [TYPE_BOOL],
	"watch_next": [TYPE_BOOL],
	"typed": [TYPE_STRING],
	"cursor": [TYPE_PACKED_VECTOR2_ARRAY],
}


## The last records as one packet's bytes. The records are plain data (InputRecord.to_data), so the
## packet needs no engine objects.
static func encode(records: Array) -> PackedByteArray:
	var plain: Array = []
	for rec: InputRecord in records:
		plain.append(rec.to_data())
	return var_to_bytes(plain)


## The records in a packet, or null when the packet is not one (too big, not a list, a record with
## a field of the wrong kind or out of range). Null means the packet is ignored, never a kick.
static func decode(bytes: PackedByteArray) -> Variant:
	if bytes.size() > MAX_BYTES:
		return null
	var plain: Variant = bytes_to_var(bytes)
	if not (plain is Array) or (plain as Array).size() > RECORDS_PER_PACKET:
		return null
	var out: Array[InputRecord] = []
	for data: Variant in plain:
		if not well_formed(data):
			return null
		out.append(InputRecord.from_data(data))
	return out


## True when a record's data has only known fields, of the right kind, and in range.
static func well_formed(data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	for key: Variant in data:
		if not FIELDS.has(key):
			return false
		var value: Variant = data[key]
		var rule: Array = FIELDS[key]
		if typeof(value) != rule[0]:
			# an int is a fine float, and a float is never an int
			if not (rule[0] == TYPE_FLOAT and typeof(value) == TYPE_INT):
				return false
		if rule.size() == 3 and (float(value) < rule[1] or float(value) > rule[2]):
			return false
	if data.has("typed") and String(data["typed"]).length() > MAX_TYPED:
		return false
	if data.has("cursor") and (data["cursor"] as PackedVector2Array).size() > MAX_CURSOR_POINTS:
		return false
	return true


## Counts the packets one client sends in the last second. Time is passed in, so a check can run it
## on a fixed clock.
class Gate:
	extends RefCounted

	var _times: Array[int] = []

	## True when this packet is within the limit. A packet past it is refused and not counted.
	func admit(now_msec: int) -> bool:
		var recent: Array[int] = []
		for when: int in _times:
			if now_msec - when < 1000:
				recent.append(when)
		_times = recent
		if _times.size() >= MAX_PACKETS_PER_SECOND:
			return false
		_times.append(now_msec)
		return true
