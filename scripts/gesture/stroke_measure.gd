class_name StrokeMeasure
extends RefCounted

## Plain measures of a stroke drawn as points, by well known methods. Nothing here knows a spell.

# ends this close together, against the reach of the stroke, mean it came back to its start
const RETURNS := 0.4


## The distance traveled along a stroke.
static func length(points: PackedVector2Array) -> float:
	var out := 0.0
	for i in range(1, points.size()):
		out += points[i - 1].distance_to(points[i])
	return out


## The point farthest from the straight line between two points of a stroke (by index): the first
## split of the Ramer-Douglas-Peucker algorithm.
## For a stroke with one corner, that corner. -1 when there is nothing between them.
static func corner(points: PackedVector2Array, from := 0, to := -1) -> int:
	if to < 0:
		to = points.size() - 1
	var out := -1
	var farthest := -1.0
	for i in range(from + 1, to):
		var away := points[i].distance_to(Geometry2D.get_closest_point_to_segment(points[i], points[from],
			points[to]))
		if away > farthest:
			farthest = away
			out = i
	return out


## Ramer-Douglas-Peucker
## (https://en.wikipedia.org/wiki/Ramer%E2%80%93Douglas%E2%80%93Peucker_algorithm): the indices of
## the points that keep the
## stroke's shape to within `epsilon` pixels. Its corners.
static func corners(points: PackedVector2Array, epsilon: float) -> PackedInt32Array:
	var keep := {0: true, points.size() - 1: true}
	var spans: Array[Vector2i] = [Vector2i(0, points.size() - 1)]
	while not spans.is_empty():
		var span: Vector2i = spans.pop_back()
		var at := corner(points, span.x, span.y)
		if at >= 0 and points[at].distance_to(Geometry2D.get_closest_point_to_segment(points[at],
			points[span.x], points[span.y])) > epsilon:
			keep[at] = true
			spans.append(Vector2i(span.x, at))
			spans.append(Vector2i(at, span.y))
	var out := PackedInt32Array(keep.keys())
	out.sort()
	return out


## Stroke-space points moved to where they were drawn in the world, so that an effect can be placed
## there.
static func to_world(points: PackedVector2Array, origin: Vector2) -> PackedVector2Array:
	return Transform2D(0.0, origin) * points


## The way a pointed shape points: from where it began to the point farthest from there. A shape
## that comes back to where it began (a hairpin) is measured from between its two ends, or the leg
## it began on would tip it up or down.
static func far_way(points: PackedVector2Array) -> Vector2:
	var far := _farthest(points, points[0])
	var last := points[points.size() - 1]
	var from := points[0]
	if last.distance_to(from) < far.distance_to(from) * RETURNS:
		from = (from + last) * 0.5
		far = _farthest(points, from)
	return far - from


static func _farthest(points: PackedVector2Array, from: Vector2) -> Vector2:
	var far := from
	for p in points:
		if p.distance_squared_to(from) > far.distance_squared_to(from):
			far = p
	return far


## The first `share` of a line measured along its length, so a traced pen moves evenly.
static func part(line: PackedVector2Array, share: float) -> PackedVector2Array:
	var left := length(line) * share
	var out := PackedVector2Array([line[0]])
	for k in range(1, line.size()):
		var step := line[k - 1].distance_to(line[k])
		if step >= left:
			out.append(line[k - 1].lerp(line[k], left / maxf(step, 0.001)))
			return out
		out.append(line[k])
		left -= step
	return out
