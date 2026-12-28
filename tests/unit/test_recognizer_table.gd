extends GutTest

## $Q's table of nearest points is worked out whole for an example, which is kept, and for a drawn
## stroke only cell by cell as it is looked up. Either way the stroke reads the same.


func test_a_stroke_reads_the_same_whether_its_table_is_filled_whole_or_as_asked() -> void:
	var gestures: Array = GestureLibrary.all_gestures()
	var reader := GestureLibrary.recognizer(gestures)
	var read := 0
	var step := maxi(1, gestures.size() / 12)
	for index in range(0, gestures.size(), step):
		var gesture: String = gestures[index]
		var stroke := GestureTemplates.preview_points(gesture)
		if stroke.size() < 2:
			continue
		# (bent a little, so it is no example's own picture)
		for k in stroke.size():
			stroke[k] += Vector2(sin(k * 1.7), cos(k * 2.3)) * 6.0
		stroke = GestureLibrary._filled(stroke)
		var whole := QRecognizer.make_cloud("", stroke)
		var asked := QRecognizer.make_cloud("", stroke, false)
		var expected: Dictionary = reader.recognize_cloud(whole)
		assert_eq(reader.recognize_cloud(asked), expected, gesture)
		var wrong := 0
		for at in asked.lut.size():
			if asked.lut[at] >= 0 and asked.lut[at] != whole.lut[at]:
				wrong += 1
		assert_eq(wrong, 0, "%s: every cell asked for holds the nearest point" % gesture)
		assert_gt(asked.lut.size() - asked.lut.count(-1), 0, "%s: cells were asked for" % gesture)
		assert_eq(reader.recognize_cloud(asked), expected, "%s, asked again" % gesture)
		read += 1
	assert_gt(read, 8)


## $Q's two sums worked out the long way, to hold the quick ones to them: the same figures to the
## last bit, on strokes that are no example's own picture.
func test_the_matching_and_its_bound_are_the_authors_sums() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 447
	var clouds: Array[QRecognizer.Cloud] = []
	for i in 12:
		var stroke := PackedVector2Array([Vector2.ZERO])
		for k in 40:
			stroke.append(stroke[k] + Vector2(rng.randf_range(-20, 20), rng.randf_range(-20, 20)))
		clouds.append(QRecognizer.make_cloud("", stroke))
	for i in clouds.size():
		var from := clouds[i]
		var to := clouds[(i + 1) % clouds.size()]
		var bound := QRecognizer._lower_bound(from, to, 5)
		var j := 0
		for start in range(0, QRecognizer.POINTS, 5):
			assert_eq(QRecognizer._cloud_distance(from.points, to.points, start, INF),
				_matched(from.points, to.points, start), "distance from %d" % start)
			assert_almost_eq(bound[j], _bounded(from, to, start), 1e-6, "bound from %d" % start)
			j += 1


## The greedy matching: each point in turn takes the nearest of those not taken, the first of
## equals.
func _matched(from: PackedVector2Array, to: PackedVector2Array, start: int) -> float:
	var free := Array(range(to.size()))
	var sum := 0.0
	for k in from.size():
		var point := from[(start + k) % from.size()]
		var near: int = free[0]
		for other: int in free:
			if point.distance_squared_to(to[other]) < point.distance_squared_to(to[near]):
				near = other
		sum += (from.size() - k) * point.distance_squared_to(to[near])
		free.erase(near)
	return sum


## The bound: each point against the one the table names, weighed as the matching from `start`
## would.
func _bounded(from: QRecognizer.Cloud, to: QRecognizer.Cloud, start: int) -> float:
	var n := from.points.size()
	var sum := 0.0
	for k in n:
		var at := (start + k) % n
		var near := to.lut[from.cells[at].x * QRecognizer.LUT_SIZE + from.cells[at].y]
		sum += (n - k) * from.points[at].distance_squared_to(to.points[near])
	return sum


func test_a_read_on_a_worker_brings_the_likeness_the_cast_would_have_asked_for() -> void:
	var options: Dictionary = SpellData.bindings()[SpellData.spells["Frostbolt"].buttons]
	GestureLibrary.ready_likeness(options.keys())
	var stroke := GestureTemplates.preview_points(SpellData.spells["Frostbolt"].gesture)
	var reading := Caster._read_ahead(StrokeReader.new(), stroke, Vector2.ZERO, options, 0.2)
	assert_eq(reading.likeness, StrokeReader.new().likeness(stroke, reading.gesture))
