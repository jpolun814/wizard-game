class_name DragReads
extends RefCounted

## Whether the game reads a straight stroke, bent by a view that moved while it was drawn, as the
## spell it was meant for: worked out ahead of time for every
## shape such a stroke can take (a lookup table), since planning a way asks it hundreds of times
## over and each reading takes milliseconds.
## The stroke is its middle and its end from where it began; the table goes by their two angles and
## how much longer the whole is than its first half.
## A shape past the table's ends is read the first time it is asked, the same way (as the stroke at
## the middle of its cell), and the answer is kept for every wizard. Made by
## tools/bake_drag_reads.gd; rerun it when the table changes.

const FILE := "res://data/drag_reads.bin"
# what was read as it was wanted, kept from one match to the next (a cache; the table is not changed
# by it)
const ASKED_FILE := "user://drag_reads_asked.bin"
const SAVE_EVERY := 600           # physics frames at most between two savings of it
const TURN := 2.0                  # degrees to a step of angle
const TURNS := int(360.0 / TURN)
const RATIO := 0.1                 # a step of the ratio
# in steps: 1.0 (a computing and storage budget: next to every stroke drawn in recorded matches lies
# between)
const RATIO_FIRST := 10
const RATIOS := 21                 # to 3.0
# how long the first half is drawn when it is read: the reader takes no account of a shape's size
const MIDDLE := 100.0

static var _read := false
static var made_from := 0          # the mark the saved file carries (see mark)
# spell name -> PackedByteArray, a byte for each shape: 1 where it reads as the spell
static var _tables := {}
# spell name -> {shape: whether it reads}: what was not in the table, read when it was first wanted
static var _asked := {}
static var _reader: StrokeReader
static var _bindings := {}
static var _warm := false
static var _saved_at := 0
static var _unsaved := false
static var _cached_mark := 0
static var _has_mark := false
static var _mutex := Mutex.new()


## The spells a body is carried by along a straight stroke of its own: the ones whose strokes get
## dragged.
static func spells() -> Array[String]:
	var out: Array[String] = []
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		if (spell.gesture == "flick"
				and spell.parts.any(func(part: Dictionary) -> bool: return part.get("where",
				"") == "self" and part.get("does",
				[]).any(func(one: Dictionary) -> bool: return one.get("do", "") == "carry"))):
			out.append(spell_name)
	out.sort()
	return out


## The shape a stroke is, as steps: [first angle, second angle, ratio]. Past the table when the
## ratio's is out of range.
static func shape(middle: Vector2, end: Vector2) -> Vector3i:
	return Vector3i(posmod(roundi(rad_to_deg(middle.angle()) / TURN), TURNS),
		posmod(roundi(rad_to_deg(end.angle()) / TURN), TURNS),
		roundi(end.length() / maxf(middle.length(), 0.001) / RATIO))


static func index(of: Vector3i) -> int:
	var r := of.z - RATIO_FIRST
	return (of.x * TURNS + of.y) * RATIOS + r if r >= 0 and r < RATIOS else -1


## The stroke of a shape, as it is read.
static func stroke(of: Vector3i) -> PackedVector2Array:
	var middle := Vector2.from_angle(deg_to_rad(of.x * TURN)) * MIDDLE
	var end := Vector2.from_angle(deg_to_rad(of.y * TURN)) * MIDDLE * (of.z * RATIO)
	return BrainStrokes.densify(PackedVector2Array([Vector2.ZERO, middle, end]))


## 1 or 0 where the table says, -1 where it does not.
static func at(spell_name: String, of: Vector3i) -> int:
	_load()
	var i := index(of)
	return _tables[spell_name][i] if i >= 0 and _tables.has(spell_name) else -1


## Everything that takes time to get ready, done when a match is being made and not in the middle of
## it: the table, the reader, and what earlier matches read.
static func warm() -> void:
	if _warm:
		return
	_warm = true
	_load()
	_reader = StrokeReader.new()
	_bindings = SpellData.bindings()
	var file := FileAccess.open(ASKED_FILE, FileAccess.READ)
	if file != null:
		var saved: Variant = file.get_var()
		if saved is Dictionary and saved.get("made_from", 0) == _mark_cached():
			_asked = saved["asked"]


static func _mark_cached() -> int:
	if not _has_mark:
		_cached_mark = mark()
		_has_mark = true
	return _cached_mark


## Whether a shape reads as the spell: from the table where it is in it, and otherwise read now
## (about 20 ms) and kept, so that no shape is read twice by anyone.
static func reads(spell_name: String, of: Vector3i) -> bool:
	var saved := at(spell_name, of)
	if saved >= 0:
		return saved == 1
	_mutex.lock()
	var kept: Dictionary = _asked.get_or_add(spell_name, {})
	if not kept.has(of):
		warm()
		kept[of] = Caster.reads(_reader, _bindings[SpellData.spells[spell_name].buttons], stroke(of),
			spell_name, Caster.TOLERANCE)
		_unsaved = true
	var out: bool = kept[of]
	_mutex.unlock()
	return out


## Keeps what was read for the next match, when it has grown and it is some time since it was last
## kept.
static func keep() -> void:
	if not _unsaved or Engine.get_physics_frames() - _saved_at < SAVE_EVERY:
		return
	_saved_at = Engine.get_physics_frames()
	var stamp := _mark_cached()
	_mutex.lock()
	_unsaved = false
	var file := FileAccess.open(ASKED_FILE, FileAccess.WRITE)
	if file != null:
		file.store_var({"made_from": stamp, "asked": _asked})
	_mutex.unlock()


## A mark of all that a reading depends on, to tell whether the saved file is of it: the examples,
## which shapes share each spell's buttons, and the table's own steps.
static func mark() -> int:
	var by := {}
	var bindings := SpellData.bindings()
	for spell_name in spells():
		var gestures: Array = bindings[SpellData.spells[spell_name].buttons].keys()
		gestures.sort()
		by[spell_name] = gestures
	return hash(var_to_bytes([GestureLibrary.inputs(GestureLibrary.all_gestures()), by,
		Caster.TOLERANCE, TURN, RATIO, RATIO_FIRST, RATIOS, MIDDLE]))


static func save(tables: Dictionary) -> void:
	var file := FileAccess.open_compressed(FILE, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	file.store_var({"made_from": mark(), "reads": tables})
	_read = false


static func _load() -> void:
	if _read:
		return
	_read = true
	_tables = {}
	var file := FileAccess.open_compressed(FILE, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if file == null:
		return
	var saved: Dictionary = file.get_var()
	made_from = saved["made_from"]
	_tables = saved["reads"]
