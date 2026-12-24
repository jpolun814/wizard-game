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
# the steepest a shape that must stay near level is tilted (the examples go this far)
const TILT_MOST := PI / 4.0

static var _human := {}
static var _drift := {}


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


## How big the hand draws a spell's picture: what its data says where it is put down or pointed, and
## full size for the rest.
static func drawn_size(spell: Spell) -> float:
	if spell.drawn.has("at"):
		return spell.drawn.get("size", 1.0)
	if spell.targeting == "pointed" and spell.gesture != "swell":
		return spell.drawn.get("size", 0.8)
	return 1.0


## The shape the hand draws for a spell, at the size it draws it, wherever it then puts it: what a
## slide of the view must be measured against (ai_tools/measure_drift.gd). A smaller stroke stands
## less of one.
static func drawn_shape(spell: Spell) -> PackedVector2Array:
	var out := PackedVector2Array()
	if spell.drawn.has("tall"):  # a wave deep enough not to be read as a flick on the same buttons
		for i in 61:
			out.append(Vector2(180.0 * i / 60.0 - 90.0,
				float(spell.drawn["tall"]) * sin(TAU * 3.0 * i / 60.0)))
		return densify(out)
	for point in GestureTemplates.preview_points(spell.gesture):
		out.append(point * drawn_size(spell))
	return out


## Whether the hand turns a spell's stroke to the side it is meant for, drawing a picture that
## stands a drag differently each way round: it has a row of the drift table for each. (Where the
## hand mirrors a shape the recognizer also mirrors or tilts, one row holds the worse of both.)
static func rows_by_side(spell: Spell) -> bool:
	return spell.gesture == "flick" and not spell.drawn.has("at")


## Whether a spell's shape can be pointed from one place at another: some are read only so far off
## level.
static func points_at(spell: Spell, from: Vector2, point: Vector2) -> bool:
	if spell.targeting != "pointed" or not spell.gesture in GestureLibrary.TILTED:
		return true
	var to := point - from
	return atan2(absf(to.y), absf(to.x)) <= TILT_MOST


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
	return offset(turned(shape, way - StrokeMeasure.far_way(shape).angle()), at, drawn_size(spell))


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


## The way a stroke runs, from where it is begun to where it ends: below 0 is leftward.
static func side_of(stroke: PackedVector2Array) -> float:
	return signf(stroke[stroke.size() - 1].x - stroke[0].x)


## A spell's row of the drift table, for a stroke drawn toward `side` (below 0 is leftward).
static func drift_row(spell_name: String, side: float) -> Dictionary:
	var row: Dictionary = drift_table().get(spell_name, {})
	if side < 0.0:
		return row.get("leftward", row)
	return row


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
