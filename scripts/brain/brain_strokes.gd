class_name BrainStrokes
extends RefCounted

## What the AI wizards need to draw like a person, none of it tied to one wizard: the strokes'
## shapes, how much of a stroke's drift each spell stands, and
## the quickest a person draws each spell.

const DRIFT_FILE := "res://data/ai/stroke_drift.json"
# how quickly the view catches up with its wizard: the wizard scene's camera smoothing
const VIEW_SMOOTHING := 7.0
const DRAG_MARGIN := 0.7  # it keeps well inside what a shape stands
# what people's bodies were measured to do (tools/measure_human.py)
const HUMAN_FILE := "res://data/ai/human_limits.json"
# the drift table says of every so many degrees whether an aimed shape is read there (see read_at)
const READ_EVERY := 2
# the steepest a shape that must stay near level is tilted (the examples go this far)
const TILT_MOST := PI / 4.0
# slide-cache rounding (px) for on-the-spot recognizer checks (#285)
const SLIDE_CACHE_PX := 8.0
# aimed-angle rounding (deg) for on-the-spot recognizer checks (#285)
const WAY_CACHE_DEG := 15.0
# strokes placed against the world (a ceiling, water) are never checked for camera drag
const WORLD_STROKE_GESTURES := ["vine", "pads", "wave", "updraft"]

static var _human := {}
static var _drift := {}
static var _reader: StrokeReader
static var _bindings := {}
static var _slide_cache := {}


static func drift_table() -> Dictionary:
	if _drift.is_empty():
		var file := FileAccess.open(DRIFT_FILE, FileAccess.READ)
		_drift = JSON.parse_string(file.get_as_text()) if file != null else {"": {}}
		if _drift == null or _drift.is_empty():
			_drift = {"": {}}
	return _drift


## The quickest a person draws a spell: the quick end (the 25th percentile) of the strokes recorded
## for it, where there are enough of them
## (data/ai/human_limits.json, from tools/measure_human.py). Spells people were not recorded drawing
## often have no floor.
static func quickest_stroke(spell_name: String) -> float:
	if _human.is_empty():
		var file := FileAccess.open(HUMAN_FILE, FileAccess.READ)
		var parsed = JSON.parse_string(file.get_as_text()) if file != null else null
		_human = parsed if parsed is Dictionary else {"strokes": {}}
	var row = _human.get("strokes", {}).get(spell_name)
	if row is Dictionary and row.get("n", 0) >= 3:
		return row["p25"]
	return 0.0


## How long a stroke takes that no recording has timed: the mean of those that have been, at the
## quick end (the 25th percentile) or the middle (the median).
static func untimed_stroke(of := "p25") -> float:
	quickest_stroke("")  # (reads the file)
	var total := 0.0
	var n := 0
	for row: Dictionary in _human.get("strokes", {}).values():
		if row.get("n", 0) >= 3:
			total += float(row[of])
			n += 1
	return total / maxi(n, 1)


## How long a person usually takes over a spell's stroke: the middle of the strokes recorded for it,
## where there are enough of them, else `fallback`.
static func usual_stroke(spell_name: String, fallback: float) -> float:
	quickest_stroke(spell_name)  # (reads the file)
	var row = _human.get("strokes", {}).get(spell_name)
	if row is Dictionary and row.get("n", 0) >= 3:
		return row["median"]
	return fallback


## How long a wizard of this skill takes over a spell's stroke: the middle of what people take for
## the unskilled, the quick end of what they take for the most skilled,
## and (the top two levels only, `slow` under 1) a little quicker still. (Owner, 2026-11-22: they
## drew at the usual person's pace at every level, level 9 too.)
static func skilled_stroke(spell_name: String, skill: float, slow := 1.0) -> float:
	var usual := usual_stroke(spell_name, untimed_stroke("median"))
	var quick := quickest_stroke(spell_name)
	if quick <= 0.0:
		# (no one has been recorded drawing it: its quick end is as the others' is to their middle)
		quick = usual * untimed_stroke() / untimed_stroke("median")
	return lerpf(usual, minf(quick, usual), clampf(skill, 0.0, 1.0)) * (1.0 + minf(slow, 1.0)) * 0.5


## How long a wizard of this skill pauses after finishing a cast before starting the next stroke:
## shorter when repeating the same spell than when switching to a different one, scaled from the
## middle (unskilled) to the quick end (most skilled) of recorded play (data/ai/human_limits.json).
static func cast_gap(switched: bool, skill: float, slow := 1.0) -> float:
	quickest_stroke("")  # (reads the file)
	var key := "cast_gap_switch" if switched else "cast_gap_same"
	var row = _human.get(key)
	if not (row is Dictionary and row.get("n", 0) >= 3):
		row = _human.get("cast_gap")
	if not (row is Dictionary and row.get("n", 0) >= 3):
		return 0.0
	var usual := float(row["median"])
	var quick := float(row["p25"])
	return lerpf(usual, minf(quick, usual), clampf(skill, 0.0, 1.0)) * (1.0 + minf(slow, 1.0)) * 0.5


## Whether a spell's shape can be pointed from one place at another: some are read only so far off
## level, and some are another spell's shape when turned some way.
static func points_at(spell: Spell, from: Vector2, point: Vector2) -> bool:
	var to := point - from
	if (spell.targeting == "pointed" and spell.gesture in GestureLibrary.TILTED
			and atan2(absf(to.y), absf(to.x)) > TILT_MOST):
		return false
	return read_at(spell.spell_name, to)


## Whether a spell's stroke is read as that spell when it is aimed this way, by the drift table
## (ai_tools/measure_drift.gd draws every aimed one every so many degrees for the recognizer). A way
## between two it was drawn at is read only if both were: the table says nothing of where between
## them the reading changes.
static func read_at(spell_name: String, way: Vector2) -> bool:
	var degrees := rad_to_deg(way.angle())
	var spans: Array = drift_table().get(spell_name, {}).get("misread", [])
	for measured: int in [floori(degrees / READ_EVERY), ceili(degrees / READ_EVERY)]:
		var angle := wrapi(measured * READ_EVERY, -180, 180)
		for span: Array in spans:
			if angle >= int(span[0]) and angle <= int(span[1]):
				return false
	return true


## A shape drawn about a point and pointed a way (an angle): what it sends goes the way its farthest
## point is from its start (as a stroke is read), which is a little off the shape's own level.
static func pointed(spell: Spell, at: Vector2, way: float) -> PackedVector2Array:
	var shape := GestureTemplates.preview_points(spell.gesture)
	# (a shape read only near level is turned to its side and tilted from there, no farther than it is
	# read: on its head it is another shape)
	if not GestureLibrary.AIMED.has(spell.gesture):
		var side := 0.0 if cos(way) >= 0.0 else PI
		var most := 0.0 if spell.strikes.get("level", false) else TILT_MOST
		shape = facing_flipped(shape, cos(side))
		way = side + clampf(angle_difference(side, way), -most, most)
	return offset(turned(shape, way - StrokeMeasure.far_way(shape).angle()), at,
		BrainShapes.drawn_size(spell))


## A stroke turned by an angle, about its own origin.
static func turned(points: PackedVector2Array, angle: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(p.rotated(angle))
	return out


## A stroke drawn the other way round, for a foe on the left.
static func facing_flipped(points: PackedVector2Array, side: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(Vector2(p.x * (side if side != 0.0 else 1.0), p.y))
	return out


## A spell's row of the drift table, for a stroke that runs this way: an aimed shape has one for
## each way it was measured (`BrainShapes.ways`), and where only its two sides were, the nearer of
## them.
static func drift_row(spell_name: String, way: Vector2) -> Dictionary:
	var row: Dictionary = drift_table().get(spell_name, {})
	var aims: Dictionary = row.get("aims", {})
	if not aims.is_empty():
		return aims[_nearest(aims, way.angle())]
	if way.x < 0.0:
		return row.get("leftward", row)
	return row


## The way measured (its angle in degrees, as the table names it) nearest to an angle.
static func _nearest(aims: Dictionary, angle: float) -> String:
	var best := ""
	var least := INF
	for aim: String in aims:
		var off := absf(angle_difference(deg_to_rad(float(aim)), angle))
		if off < least:
			least = off
			best = aim
	return best


## Whether a spell's planned stroke still reads as that spell when bent by the camera's slide path
## (`#285`: replaces the offline `stroke_drift.json` lookup in `BrainHand` and `MovePlan`).
## Runs through `QRecognizerNative` when loaded (~0.57 ms debug), with results cached on quantized
## `(spell, way_bin, mid_slide, end_slide)`.
static func stands_path(spell: Spell, way: Vector2, path: PackedVector2Array) -> bool:
	if spell.gesture in WORLD_STROKE_GESTURES or path.is_empty():
		return true
	var peak_sq := 0.0
	for slide: Vector2 in path:
		peak_sq = maxf(peak_sq, slide.length_squared())
	if peak_sq < 1.0:
		return true  # the screen is still: it moves by less than a pixel
	var way_bin := _way_bin(spell, way)
	var mid := path[path.size() / 2]
	var end := path[path.size() - 1]
	var key := [
		spell.spell_name, way_bin,
		roundi(mid.x / SLIDE_CACHE_PX), roundi(mid.y / SLIDE_CACHE_PX),
		roundi(end.x / SLIDE_CACHE_PX), roundi(end.y / SLIDE_CACHE_PX),
	]
	if _slide_cache.has(key):
		return _slide_cache[key]
	var ok := _reads_bent(spell, way.angle(), path)
	_slide_cache[key] = ok
	return ok


static func _way_bin(spell: Spell, way: Vector2) -> int:
	if spell.drawn.has("at"):
		return 0
	if spell.targeting in ["angled", "raised"]:
		return 0 if way.x >= 0.0 else 1
	return roundi(rad_to_deg(way.angle()) / WAY_CACHE_DEG)


## Bends `BrainShapes.drawn(spell, angle)` across `path` and asks the game's own recognizer whether
## it still resolves to `spell` and keeps its aim direction.
static func _reads_bent(spell: Spell, angle: float, path: PackedVector2Array) -> bool:
	if _reader == null:
		_reader = StrokeReader.new()
		_bindings = SpellData.bindings()
	var shape := BrainShapes.drawn(spell, angle)
	if shape.size() < 2:
		return true
	var bent := PackedVector2Array()
	bent.resize(shape.size())
	var rel := PackedVector2Array()
	rel.resize(shape.size())
	var max_p := maxi(shape.size() - 1, 1)
	var max_s := path.size() - 1
	for i in shape.size():
		var pos := float(i) * max_s / max_p
		var lo := int(pos)
		var hi := mini(lo + 1, max_s)
		bent[i] = shape[i] + path[lo].lerp(path[hi], pos - lo)
	var origin := bent[0]
	for i in shape.size():
		rel[i] = bent[i] - origin
	var options: Dictionary = _bindings.get(spell.buttons, {})
	var reading := _reader.read(rel, origin, options)
	_reader.settle(reading, rel, options, bent, Vector2.ZERO, Callable())
	var entry: Variant = options.get(reading.gesture)
	if entry == null or reading.score < Caster.TOLERANCE or entry.spell != spell.spell_name:
		return false
	if not spell.drawn.has("at"):
		var bent_way := BrainShapes.way_of(spell, bent)
		if bent_way.length_squared() < 1.0:
			return false
		if absf(angle_difference(bent_way.angle(), angle)) > BrainShapes.AIM_STEP * 0.5:
			return false
	return true


## Whether a shape, by its row of the drift table, stands the view having slid this far.
static func stands_slide(row: Dictionary, slide: Vector2) -> bool:
	if slide.length() < 1.0:  # the screen is still: it moves by less than a pixel
		return true
	var allow_x: float = row["right"] if slide.x >= 0.0 else row["left"]
	var allow_y: float = row["down"] if slide.y >= 0.0 else row["up"]
	return absf(slide.x) <= allow_x * DRAG_MARGIN and absf(slide.y) <= allow_y * DRAG_MARGIN


static func line(a: Vector2, b: Vector2) -> PackedVector2Array:
	return densify(PackedVector2Array([a, b]))


## A preview shape, scaled, with the middle of its bounding box moved to a point.
static func offset(shape: PackedVector2Array, middle: Vector2, scale: float) -> PackedVector2Array:
	var center := box_center(shape)
	var out := PackedVector2Array()
	for p in shape:
		out.append(middle + (p - center) * scale)
	return densify(out)


static func box_center(points: PackedVector2Array) -> Vector2:
	return GestureTemplates.bounds(points).get_center()


## The stroke with points every two pixels, as dense as one drawn with the mouse.
static func densify(points: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in points.size() - 1:
		var steps := maxi(1, int(points[i].distance_to(points[i + 1]) / 2.0))
		for k in steps:
			out.append(points[i].lerp(points[i + 1], float(k) / steps))
	out.append(points[points.size() - 1])
	return out
