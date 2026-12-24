class_name BrainShapes
extends RefCounted

## The shapes the AI wizards draw: which picture, how big and turned which way, wherever the hand
## then puts it. The hand (`BrainHand`, `MoveWorld`) builds its strokes from these, and
## ai_tools/measure_drift.gd measures the very same ones, so that how much of a slide a stroke is
## thought to stand is how much it does (#130).

const AIM_STEP := PI / 4.0  # how far apart the ways are that an aimed shape is measured
# how long a flick is drawn, in px (one that carries its caster is longer)
const FLICK := 90.0


## How big the hand draws a spell's picture: what its data says where it is put down or pointed, and
## full size for the rest.
static func drawn_size(spell: Spell) -> float:
	if spell.drawn.has("at"):
		return spell.drawn.get("size", 1.0)
	if spell.targeting == "pointed" and spell.gesture != "swell":
		return spell.drawn.get("size", 0.8)
	return 1.0


## The shape the hand draws for a spell, at the size it draws it and turned the way it is aimed (an
## angle; a shape that is put down is as its picture is). A smaller stroke stands less of a slide,
## so one drawn longer for a farther mark is given at its shortest.
static func drawn(spell: Spell, way := 0.0) -> PackedVector2Array:
	if spell.drawn.has("tall"):
		return _deep_wave(spell.drawn["tall"])
	if ways(spell).size() > 1:
		return _aimed(spell, way)
	var out := PackedVector2Array()
	for point in GestureTemplates.preview_points(spell.gesture):
		out.append(point * drawn_size(spell))
	return out


## The shape of a spell that is pointed at someone, or drawn toward the side they are on.
static func _aimed(spell: Spell, way: float) -> PackedVector2Array:
	var side := 1.0 if cos(way) >= 0.0 else -1.0
	match spell.targeting:
		"angled":
			return push(Vector2(side, 0.0))
		"raised":
			return raised(side)
		"cone":
			return cone(way)
		"pointed":
			return BrainStrokes.pointed(spell, Vector2.ZERO, way)
	return flick(Vector2.from_angle(way))


## A wave deep enough not to be read as a flick on the same buttons.
static func _deep_wave(tall: float) -> PackedVector2Array:
	var wave := PackedVector2Array()
	for i in 61:
		wave.append(Vector2(180.0 * i / 60.0 - 90.0, tall * sin(TAU * 3.0 * i / 60.0)))
	return BrainStrokes.densify(wave)


## The ways a spell's shape is measured, as angles: every way an aimed one can be pointed, both
## sides for one that is only turned to a side, and one way for the rest.
static func ways(spell: Spell) -> Array[float]:
	var out: Array[float] = [0.0]
	if spell.drawn.has("at"):
		return out
	if spell.targeting in ["angled", "raised"]:
		return [0.0, PI]
	if spell.gesture == "flick" or spell.targeting in ["cone", "pointed"]:
		var any := GestureLibrary.AIMED.has(spell.gesture)
		for k in range(1, roundi(TAU / AIM_STEP)):
			var way := wrapf(k * AIM_STEP, -PI, PI)
			if any or is_zero_approx(sin(way)) or (not spell.strikes.get("level", false)
					and BrainStrokes.points_at(spell, Vector2.ZERO, Vector2.from_angle(way))):
				out.append(way)
	return out


## The way a spell's stroke is aimed: toward its farthest point, as a stroke is read, but down the
## middle of a cone, whose farthest point is a corner of its mouth.
static func way_of(spell: Spell, stroke: PackedVector2Array) -> Vector2:
	var way := StrokeMeasure.far_way(stroke)
	return way.rotated(-StrokeMeasure.far_way(cone(0.0)).angle()) if spell.targeting == "cone" else way


## A flick from the origin.
static func flick(way: Vector2, long := FLICK) -> PackedVector2Array:
	return BrainStrokes.line(Vector2.ZERO, way * long)


## A Push: a circle round the origin, starting on its far side, then a line out of it.
static func push(away: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 33:
		pts.append(Vector2.from_angle(away.angle() + TAU * i / 32.0) * 30.0)
	pts.append(pts[pts.size() - 1] + away * 90.0)
	return BrainStrokes.densify(pts)


## A wall: begun in the ground (the origin is on it), and drawn up and a little to its side.
static func raised(side: float) -> PackedVector2Array:
	return BrainStrokes.line(Vector2(0.0, 4.0), Vector2(side * 20.0, -90.0))


## A cone with its point at the origin.
static func cone(way: float, size := 1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in GestureTemplates.preview_points("cone"):
		out.append(p.rotated(way) * size)
	return BrainStrokes.densify(out)


## How far a hand's stroke wanders, in px: the less skilled the hand is, the farther.
static func wander_of(skill: float, clumsy: float) -> float:
	return lerpf(5.0, 2.0, skill) * clumsy


## A stroke as a hand draws it, wandering this far from the shape it means (see `BrainHand.handed`).
static func wandered(points: PackedVector2Array, wander: float,
	rng: RandomNumberGenerator) -> PackedVector2Array:
	var phase_a := rng.randf() * TAU
	var phase_b := rng.randf() * TAU
	var out := PackedVector2Array()
	for i in points.size():
		var k := float(i) / maxf(float(points.size() - 1), 1.0)
		var off := Vector2(sin(k * 7.0 + phase_a), cos(k * 5.0 + phase_b)) * wander
		var shiver := Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * 0.8
		out.append(points[i] + off + shiver)
	return out


## A shape moved, as it is, from the origin to a point.
static func put(shape: PackedVector2Array, at: Vector2) -> PackedVector2Array:
	return Transform2D(0.0, at) * shape
