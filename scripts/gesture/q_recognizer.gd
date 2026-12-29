class_name QRecognizer
extends RefCounted

## The $Q point-cloud recognizer, ported to GDScript from its authors' JavaScript version
## (https://depts.washington.edu/acelab/proj/dollar/qdollar.html). It ignores which way and in what
## order a shape was drawn.
## The steps and constants are theirs; do not tune them here. Three differences: a stroke here is
## always one line (the original also takes several); a lookup-table cell is kept inside the table
## (the original's rounding can step one past its edge); and a drawn stroke's table is filled cell
## by cell as it is looked up, with what the whole table would hold, since the examples look in a
## small part of it and filling all of it was a third of the time a reading took.
##
## Vatavu, R.-D., Anthony, L. and Wobbrock, J.O. (2018). $Q: A super-quick, articulation-invariant
## stroke-gesture recognizer
##    for low-resource devices. MobileHCI '18. https://dl.acm.org/citation.cfm?id=3229434.3229465
##
## The original is distributed under the "New BSD License":
##
## Copyright (c) 2018-2019, Nathan Magrofuoco, Jacob O. Wobbrock, Radu-Daniel Vatavu, and Lisa
## Anthony. All rights reserved.
##
## Redistribution and use in source and binary forms, with or without modification, are permitted
## provided that the following conditions are met:
## * Redistributions of source code must retain the above copyright notice, this list of conditions
## and the following disclaimer.
## * Redistributions in binary form must reproduce the above copyright notice, this list of
## conditions and the following disclaimer in the
##      documentation and/or other materials provided with the distribution.
## * Neither the names of the University Stefan cel Mare of Suceava, University of Washington, nor
## University of Florida, nor the names of its
## contributors may be used to endorse or promote products derived from this software without
## specific prior written permission.
##
## THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR
## IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED
## TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
## DISCLAIMED. IN NO EVENT SHALL Radu-Daniel Vatavu OR
## Lisa Anthony OR Jacob O. Wobbrock BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL,
## EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING,
## BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS;
## OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
## ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE
## OR OTHERWISE) ARISING IN ANY WAY OUT OF THE
## USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

const POINTS := 32
const MAX_INT_COORD := 1024
const LUT_SIZE := 64
const LUT_SCALE := float(MAX_INT_COORD) / LUT_SIZE


static var _native_checked := false
static var _native_available := false

var _templates: Array[Cloud] = []
var _native: RefCounted


## True when the optional C++ GDExtension (`addons/q_recognizer_cpp`) is loaded.
static func has_native() -> bool:
	if not _native_checked:
		_native_checked = true
		_native_available = ClassDB.class_exists(&"QRecognizerNative")
	return _native_available


## A recognizer holding its templates in C++ when the native extension is loaded, or null to use
## the GDScript fallback.
func _ensure_native() -> RefCounted:
	if _native == null and has_native():
		_native = ClassDB.instantiate(&"QRecognizerNative") as RefCounted
	return _native


## A stroke made ready to be compared.
class Cloud:
	var name: String
	var points: PackedVector2Array
	var cells: Array[Vector2i] = []  # each point's cell in the table
	# the same cells as places in `lut`, worked out once since every comparison asks for them
	var places := PackedInt32Array()
	var cells_x := PackedInt32Array()
	var cells_y := PackedInt32Array()
	# for every cell, the nearest point (x * LUT_SIZE + y); -1 in one not yet asked for
	var lut := PackedInt32Array()

	## Fills `places`, `cells_x`, and `cells_y` from `cells`, once they are all in.
	func place_cells() -> void:
		places.resize(cells.size())
		cells_x.resize(cells.size())
		cells_y.resize(cells.size())
		for i in cells.size():
			places[i] = cells[i].x * LUT_SIZE + cells[i].y
			cells_x[i] = cells[i].x
			cells_y[i] = cells[i].y


func add_template(name: String, points: PackedVector2Array) -> void:
	var cloud := make_cloud(name, points)
	if cloud != null:
		_templates.append(cloud)
		var native := _ensure_native()
		if native != null:
			native.call(&"add_template", cloud.name, cloud.points, cloud.places, cloud.lut,
				cloud.cells_x, cloud.cells_y)


## Templates made ready elsewhere (see GestureLibrary), shared rather than made again.
func add_clouds(clouds: Array) -> void:
	var native := _ensure_native()
	for cloud: Cloud in clouds:
		_templates.append(cloud)
		if native != null:
			native.call(&"add_template", cloud.name, cloud.points, cloud.places, cloud.lut,
				cloud.cells_x, cloud.cells_y)


## {"name": the closest template's name or "", "score": up to 1.0, higher is closer}. `accepted`,
## when given, are the only names looked at.
func recognize(points: PackedVector2Array, accepted: Array = []) -> Dictionary:
	return recognize_cloud(make_cloud("", points, false), accepted)


## The same for a stroke already made ready (see StrokeReader, which makes it once for the several
## things asked of one stroke). It holds nothing of it afterward:
## many wizards' recognizers share their templates, and what a stroke was is for whoever drew it.
func recognize_cloud(candidate: Cloud, accepted: Array = []) -> Dictionary:
	var native := _ensure_native()
	if native != null and candidate != null:
		var out: Dictionary = native.call(&"recognize_cloud", candidate.points, candidate.places,
			candidate.lut, candidate.cells_x, candidate.cells_y, accepted)
		if out.has("lut"):
			candidate.lut = out["lut"]
			out.erase("lut")
		return out
	var best := INF
	var found := ""
	if candidate != null:
		for template: Cloud in _templates:
			if accepted.is_empty() or template.name in accepted:
				var d := cloud_match(candidate, template, best)
				if d < best:
					best = d
					found = template.name
	if found == "":
		return {"name": "", "score": 0.0}
	return {"name": found, "score": 1.0 / best if best > 1.0 else 1.0}


## Null for a stroke with no length, which has no shape. `all_cells` is for an example, which is
## kept and saved with all its table (see the difference above).
static func make_cloud(name: String, points: PackedVector2Array, all_cells := true) -> Cloud:
	if _path_length(points) <= 0.0:
		return null
	var cloud := Cloud.new()
	cloud.name = name
	cloud.points = _translate_to_origin(_scale(_resample(points, POINTS)))
	for p in cloud.points:
		var whole := Vector2(roundf((p.x + 1.0) / 2.0 * (MAX_INT_COORD - 1)),
			roundf((p.y + 1.0) / 2.0 * (MAX_INT_COORD - 1)))
		cloud.cells.append(Vector2i(mini(roundi(whole.x / LUT_SCALE), LUT_SIZE - 1),
			mini(roundi(whole.y / LUT_SCALE), LUT_SIZE - 1)))
	cloud.place_cells()
	if all_cells:
		cloud.lut = _compute_lut(cloud.cells)
	else:
		cloud.lut.resize(LUT_SIZE * LUT_SIZE)
		cloud.lut.fill(-1)
	return cloud


static func _path_length(points: PackedVector2Array) -> float:
	var length := 0.0
	for i in range(1, points.size()):
		length += points[i - 1].distance_to(points[i])
	return length


static func _resample(points: PackedVector2Array, n: int) -> PackedVector2Array:
	var interval := _path_length(points) / (n - 1)
	var traveled := 0.0
	var out := PackedVector2Array([points[0]])
	var previous := points[0]
	for i in range(1, points.size()):
		while true:
			var d := previous.distance_to(points[i])
			if d > 0.0 and traveled + d >= interval:
				previous = previous.lerp(points[i], (interval - traveled) / d)
				out.append(previous)
				traveled = 0.0
			else:
				traveled += d
				previous = points[i]
				break
	if out.size() == n - 1:  # a rounding error short of the last point
		out.append(points[points.size() - 1])
	return out


static func _scale(points: PackedVector2Array) -> PackedVector2Array:
	var low := points[0]
	var high := points[0]
	for p in points:
		low = low.min(p)
		high = high.max(p)
	var size := maxf(high.x - low.x, high.y - low.y)
	var out := PackedVector2Array()
	for p in points:
		out.append((p - low) / size)
	return out


static func _translate_to_origin(points: PackedVector2Array) -> PackedVector2Array:
	var centroid := Vector2.ZERO
	for p in points:
		centroid += p
	centroid /= points.size()
	var out := PackedVector2Array()
	for p in points:
		out.append(p - centroid)
	return out


## For every cell, the nearest point (the first of equals). Along a row the squared distance is
## stepped on instead of worked out afresh.
static func _compute_lut(cells: Array[Vector2i]) -> PackedInt32Array:
	var best := PackedInt32Array()
	best.resize(LUT_SIZE * LUT_SIZE)
	best.fill(0x7fffffff)
	var lut := PackedInt32Array()
	lut.resize(LUT_SIZE * LUT_SIZE)
	for i in cells.size():
		var cx := cells[i].x
		var cy := cells[i].y
		var at := 0
		for x in LUT_SIZE:
			var d := (cx - x) * (cx - x) + cy * cy
			var step := 1 - 2 * cy
			for y in LUT_SIZE:
				if d < best[at]:
					best[at] = d
					lut[at] = i
				d += step
				step += 2
				at += 1
	return lut


## One cell of `_compute_lut`'s table: the nearest point, the first of equals.
static func _nearest(cells: Array[Vector2i], cell: Vector2i) -> int:
	var best := 0x7fffffff
	var found := 0
	for i in cells.size():
		var d := (cells[i] - cell).length_squared()
		if d < best:
			best = d
			found = i
	return found


static func cloud_match(candidate: Cloud, template: Cloud, so_far: float) -> float:
	var n := candidate.points.size()
	var step := int(sqrt(n))
	var bound_there := _lower_bound(candidate, template, step)
	var bound_back := _lower_bound(template, candidate, step)
	var j := 0
	for i in range(0, n, step):
		if bound_there[j] < so_far:
			so_far = minf(so_far, _cloud_distance(candidate.points, template.points, i, so_far))
		if bound_back[j] < so_far:
			so_far = minf(so_far, _cloud_distance(template.points, candidate.points, i, so_far))
		j += 1
	return so_far


## The greedy matching of one cloud to the other, starting at one point; early points weigh most.
## Gives up once it passes the best so far.
static func _cloud_distance(from: PackedVector2Array, to: PackedVector2Array, start: int,
	so_far: float) -> float:
	var n := from.size()
	# the points of `to` not yet matched, in their order (the first of two equally near is taken)
	var unmatched := to.duplicate()
	var i := start
	var weight := n
	var sum := 0.0
	while true:
		var point := from[i]
		var nearest := 0
		var best := point.distance_squared_to(unmatched[0])
		for j in range(1, weight):  # (as many are unmatched as the weight)
			var d := point.distance_squared_to(unmatched[j])
			if d < best:
				best = d
				nearest = j
		unmatched.remove_at(nearest)
		sum += weight * best
		if sum >= so_far:
			return sum
		weight -= 1
		i = (i + 1) % n
		if i == start:
			break
	return sum


static func _lower_bound(from: Cloud, to: Cloud, step: int) -> PackedFloat64Array:
	var points := from.points
	var places := from.places
	var others := to.points
	var n := points.size()
	var summed := PackedFloat64Array()
	summed.resize(n)
	var sum := 0.0
	var first := 0.0
	for i in n:
		var at := places[i]
		var near := to.lut[at]
		if near < 0:
			near = _nearest(to.cells, from.cells[i])
			to.lut[at] = near
		var d := points[i].distance_squared_to(others[near])
		sum += d
		summed[i] = sum
		first += (n - i) * d
	var bound := PackedFloat64Array([first])
	for i in range(step, n, step):
		bound.append(first + i * sum - n * summed[i - 1])
	return bound
