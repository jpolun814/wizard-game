class_name NetInput
extends RefCounted

## The wire form of a person's input records, and the limits the server holds a client to (Stage 3,
## Slice 3 of docs/handoff/29_authoritative_server.md). A client sends its last few records in
## every packet, so one lost packet does not lose a tick: the next one carries it again. That is for
## speed only, as more may be lost in a row: each record is also sent once on ENet's reliable line
## (SURE_CHANNEL), a packet's worth at a time, and only that line may step over a tick (#440). A
## packet that is too big, has a field of the wrong kind, or asks for a value out of range is
## ignored. A client that sends packets faster than the limit below is disconnected (abuse limit).

const RECORDS_PER_PACKET := 4  # the client sends its last this many records in each packet
# the ENet channel of the reliable line: its own, so that a packet ENet is sending again holds back
# nothing on the others (the newest records among them)
const SURE_CHANNEL := 1
const MAX_BYTES := 4096  # a packet bigger than this is refused before it is read
const MAX_PACKETS_PER_SECOND := 90  # the client sends 75 a second: 60, and 15 on the reliable line
const BURST := 150  # more than an honest backlog after the client's own hitch, less than a flood
const MAX_CURSOR_POINTS := 240  # mouse samples in one tick: far more than a person can draw
# the most of them a person's machine puts on one record (the rest go on the next): a packet of
# records this full is still under MAX_BYTES
const POINTS_PER_RECORD := 100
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
	"hands_taken": [TYPE_BOOL],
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
	"tapped": [TYPE_PACKED_VECTOR2_ARRAY],
	"typed": [TYPE_STRING],
	"sacrifice": [TYPE_STRING],
	"cursor": [TYPE_PACKED_VECTOR2_ARRAY],
}


## The last records as one packet's bytes. The records are plain data (InputRecord.to_data), so the
## packet needs no engine objects.
static func encode(records: Array) -> PackedByteArray:
	var plain: Array = []
	var blank := InputRecord.new().to_data()
	for rec: InputRecord in records:
		plain.append(compact(rec.to_data(), blank))
	return var_to_bytes(plain)


## A record without the fields that are at their default. Most fields are at their default most of
## the time, and each field name costs bytes: four full records are about 1900 bytes, more than one
## packet can carry (ENet's MTU is about 1392), so a packet is split and a lost part loses it whole.
## The tick always stays. from_data fills the missing fields back in from the same defaults.
static func compact(data: Dictionary, blank: Dictionary) -> Dictionary:
	var out := {"tick": data["tick"]}
	for key: String in data:
		if key != "tick" and data[key] != blank.get(key):
			out[key] = data[key]
	return out


## One person's waiting records, made when first asked for.
static func queue_in(queues: Dictionary, peer: int) -> Queue:
	if not queues.has(peer):
		queues[peer] = Queue.new()
	return queues[peer]


## The records to send on the reliable line now: the next packet's worth of those newer than
## `sent`, or none until there is a full one.
static func due(unacked: Array, sent: int) -> Array:
	var fresh := unacked.filter(func(rec: InputRecord) -> bool: return rec.tick > sent)
	return fresh.slice(0, RECORDS_PER_PACKET) if fresh.size() >= RECORDS_PER_PACKET else []


## The records in a packet, or null when the packet is not one (too big, not a list, a record with
## a field of the wrong kind or out of range). Null means the packet is ignored, never a kick.
static func decode(bytes: PackedByteArray) -> Variant:
	if bytes.size() < 4 or bytes.size() > MAX_BYTES:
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
		if not _field_ok(key, data[key]):
			return false
	var typed_ok: bool = not data.has("typed") or String(data["typed"]).length() <= MAX_TYPED
	var sacrifice_ok: bool = (not data.has("sacrifice")
		or String(data["sacrifice"]).length() <= MAX_TYPED)
	var cursor_ok: bool = (not data.has("cursor")
		or (data["cursor"] as PackedVector2Array).size() <= MAX_CURSOR_POINTS)
	# (a tick has one double click at most)
	var tapped_ok: bool = (not data.has("tapped")
		or (data["tapped"] as PackedVector2Array).size() == 1)
	return typed_ok and sacrifice_ok and cursor_ok and tapped_ok


static func _field_ok(key: Variant, value: Variant) -> bool:
	if not FIELDS.has(key):
		return false
	var rule: Array = FIELDS[key]
	if typeof(value) != rule[0]:
		# an int is a fine float, and a float is never an int
		if not (rule[0] == TYPE_FLOAT and typeof(value) == TYPE_INT):
			return false
	# A point must be a real one: it goes into the stroke the server draws, and on into where a spell
	# lands. A number with a range needs no such look, as NAN and INF are never in it.
	if rule[0] == TYPE_PACKED_VECTOR2_ARRAY:
		for point: Vector2 in value:
			if not point.is_finite():
				return false
	return rule.size() != 3 or (float(value) >= rule[1] and float(value) <= rule[2])


## The abuse limit, as a token bucket (https://en.wikipedia.org/wiki/Token_bucket): a packet takes
## a token, tokens come back at MAX_PACKETS_PER_SECOND, and BURST of them can be saved up. Packets
## are counted when the server reads them, not when they were sent, so after a hitch an honest
## client's backlog arrives all at once; a fixed count in each second took that for a flood. A hitch
## of the server's own is made up for on top of BURST (excuse). Time is passed in, so a test can run
## it on a fixed clock.
class Gate:
	extends RefCounted

	var _tokens := float(BURST)
	var _last_msec := -1

	## True when this packet is within the limit. A packet past it is refused and takes nothing.
	func admit(now_msec: int) -> bool:
		_refill(now_msec)
		if _tokens < 1.0:
			return false
		_tokens -= 1.0
		return true

	## The server read nothing for unread_msec: what the limit allows in that time is saved up too,
	## past BURST, since the packets sent meanwhile are all still to be read.
	func excuse(now_msec: int, unread_msec: int) -> void:
		_refill(now_msec)
		_tokens += unread_msec * MAX_PACKETS_PER_SECOND / 1000.0

	## Tokens come back up to BURST. What is saved past it (excuse) runs out at the same pace, as a
	## backlog may take several reads to come in.
	func _refill(now_msec: int) -> void:
		if _last_msec >= 0:
			var back := (now_msec - _last_msec) * MAX_PACKETS_PER_SECOND / 1000.0
			_tokens = move_toward(_tokens, float(BURST), back)
		_last_msec = now_msec


## Every person's Gate, and when the server last looked at the clock, which is how it knows of a
## stall of its own. The server calls read() each tick and before each packet it counts.
class Gates:
	extends RefCounted

	var _gates := {}
	var _read_msec := -1

	## A gap longer than the engine makes up in physics steps is a stall, not an ordinary frame.
	func read(now_msec: int) -> void:
		var unread := now_msec - _read_msec
		var stall := Engine.max_physics_steps_per_frame * 1000 / Engine.physics_ticks_per_second
		if _read_msec >= 0 and unread > stall:
			for gate: Gate in _gates.values():
				gate.excuse(now_msec, unread)
		_read_msec = now_msec

	## A person's gate, made when first asked for. Made when they are let in, so that a stall before
	## their first packet counts for them too.
	func of(peer: int) -> Gate:
		if not _gates.has(peer):
			_gates[peer] = Gate.new()
		return _gates[peer]

	func forget(peer: int) -> void:
		_gates.erase(peer)


## What one person pressed in records that were read and not walked (`InputRecord.late`), owed to
## the next one that is walked (#450): thrown away with the step, a jump or a punch did nothing and
## said nothing. A press is done once however many records held it. Keys sent as held (`let_go`,
## `drop`, `dive`, the buttons) count only where they go down, and what is only held (walking,
## climbing) is not carried: the records after the stall say it again.
class Presses:
	extends RefCounted

	var _jump := false
	var _strength := 1.0
	var _released := false  # the jump was let go, after the last press of it
	var _punch := false
	var _let_go := false
	var _drop := false
	var _dive := false
	var _buttons := 0
	var _before := InputRecord.new()  # the record before, to tell a key going down from one held
	var _walked := 0  # the buttons the last step was given, which the body still takes for down

	## A record that is read and not walked. `shaped`: the body is a bear or a golem, whose blows are
	## clicks; in a wizard's own body the buttons only draw, and the hand has read them.
	func keep(rec: InputRecord, shaped: bool) -> void:
		_jumping(rec)
		_punch = _punch or rec.punch
		_let_go = _let_go or (rec.let_go and not _before.let_go)
		_drop = _drop or (rec.drop and not _before.drop)
		_dive = _dive or (rec.dive and not _before.dive)
		if shaped:
			_buttons |= rec.buttons & ~_before.buttons
		_before = rec

	## A record about to be walked: what is owed is put on it, and nothing is owed any more. Only the
	## step may see it so: a hand that read it would draw with clicks it has already read.
	func pay(rec: InputRecord) -> void:
		_buttons |= rec.buttons & ~_before.buttons
		_before = rec.duplicate()
		_jumping(rec)
		rec.jump = _jump
		rec.jump_strength = _strength
		rec.jump_released = _released
		rec.punch = rec.punch or _punch
		rec.let_go = rec.let_go or _let_go
		rec.drop = rec.drop or _drop
		rec.dive = rec.dive or _dive
		# A button the body still takes for down, let go and pressed again meanwhile, is let up for
		# this step and pressed in the next: else it sees no click.
		var again := _buttons & _walked
		rec.buttons = (rec.buttons | _buttons) & ~again
		_walked = rec.buttons
		_jump = false
		_strength = 1.0
		_released = false
		_punch = false
		_let_go = false
		_drop = false
		_dive = false
		_buttons = again

	## In the order pressed: a jump let go again is a short one, and one pressed after that is not.
	func _jumping(rec: InputRecord) -> void:
		if rec.jump:
			_jump = true
			_strength = rec.jump_strength
			_released = false
		_released = _released or rec.jump_released


## One person's records waiting on the server, and which of them to run this tick. It is Source's
## rule (CBasePlayer::PhysicsSimulate and sv_maxusrcmdprocessticks, src/game/server/player.cpp in
## github.com/ValveSoftware/source-sdk-2013): a person's time budget gains one tick for each server
## tick, and as many waiting records run as the budget covers. So records that come late are made up
## at once, and a client that sends records faster than time passes gains nothing by it. A tick with
## no record does not move the wizard, until the person has been quiet for QUIET_TICKS (Source's
## sv_player_usercommand_timeout). A record there is no time for moves nothing, but what the hand
## did in it is still read (`late`): thrown away, it took a stroke, a typed letter or Enter with it,
## and the spell was gone without a word (#440). What was pressed in it for the body is done with
## the next record walked (`owed`).
class Queue:
	extends RefCounted

	const QUIET_TICKS := 180  # three seconds: then the wizard goes on with nothing held
	const HELD := 2  # records kept waiting, so a late packet does not run two in one tick
	# ten seconds of records, to be read after a stall: a bound on memory, not on time
	const MOST_WAITING := 600

	var applied := 0  # the tick of the last record run
	# records of theirs were passed over because they were in another scene: the ticks stepped over
	# next are those, and none that went missing
	var away := false
	var owed := Presses.new()
	var taken_frame := -1  # the physics frame the records were last taken in (see take)
	# the ticks of real time that no record has been given out for yet, and when that was last counted
	var _unspent := 0.0
	var _clock_msec := -1
	var _waiting: Array[InputRecord] = []
	var _budget := 0
	var _primed := false
	var _quiet := 0

	## A packet's records: those not seen yet join the queue (each is sent several times). From the
	## unreliable line (`sure` false) only the next tick is taken: a record lost there is on its way
	## by the reliable one, which would find its place gone. The reliable line is in order, so a tick
	## it steps over was never sent here. Gives how many ticks were stepped over.
	func add(records: Array, sure := true) -> int:
		var missed := 0
		for rec: InputRecord in records:
			var newest := applied if _waiting.is_empty() else _waiting[-1].tick
			if rec.tick > newest:
				if not sure and rec.tick != newest + 1:
					break
				if newest > 0:
					missed += rec.tick - newest - 1
				_waiting.append(rec)
				if away:
					away = false
					missed = 0
		while _waiting.size() > MOST_WAITING:
			_waiting.pop_front()
		return missed

	## The records to run this server tick, in order, those marked `late` among them (read, not
	## walked). Call once a tick. Time is passed in, so a test can run it on a fixed clock.
	func take(now_msec := Time.get_ticks_msec()) -> Array[InputRecord]:
		# by the clock, not by ticks: a stalled server's engine drops ticks, and the records of that
		# time are honest ones
		if _clock_msec >= 0:
			_unspent = minf(_unspent
				+ (now_msec - _clock_msec) * Engine.physics_ticks_per_second / 1000.0, MOST_WAITING)
		_clock_msec = now_msec
		# the cap is the most steps the engine itself makes up in one frame after a hitch
		_budget = mini(_budget + 1, Engine.max_physics_steps_per_frame)
		taken_frame = Engine.get_physics_frames()
		var out: Array[InputRecord] = []
		if not _primed:
			_primed = _waiting.size() >= HELD
			if not _primed and _quiet <= QUIET_TICKS:
				_quiet += 1
				return out
		# one record a tick while it can; two when a short jitter backlog built up; up to the engine's
		# max physics steps per frame when real wall-clock time (_unspent) has passed during a server
		# stall, so honest records are walked instead of snapping the prediction behind (#454).
		var allowed := 2 if _waiting.size() > HELD + 2 else 1
		if _unspent >= 2.0:
			var caught := mini(int(_unspent), Engine.max_physics_steps_per_frame)
			allowed = maxi(allowed, caught)
			_budget = maxi(_budget, caught)
		_budget = mini(_budget, allowed)
		while _budget > 0 and not _waiting.is_empty():
			var rec: InputRecord = _waiting.pop_front()
			applied = rec.tick
			_budget -= 1
			_unspent = maxf(_unspent - 1.0, 0.0)
			out.append(rec)
		# What there is no time left for would stand in the queue for ever, as delay: it builds up
		# when the server itself stalls (its engine drops the time, the clients go on). Only a
		# packet's worth is kept; older records are given out now, for the hand alone.
		while _waiting.size() > RECORDS_PER_PACKET:
			var rec: InputRecord = _waiting.pop_front()
			rec.late = true
			rec.beyond_time = _unspent < 1.0
			_unspent = maxf(_unspent - 1.0, 0.0)
			applied = rec.tick
			out.append(rec)
		_quiet = 0 if not out.is_empty() else _quiet + 1
		if _quiet > QUIET_TICKS:
			var nothing := InputRecord.new()
			nothing.tick = applied
			out.append(nothing)
		return out
