extends GdUnitTestSuite
## The GDScript $Q gives the answers its authors' JavaScript version gives. The names and scores below were produced by their unmodified
## qdollar.js (https://depts.washington.edu/acelab/proj/dollar/qdollar.html) from these same templates and strokes.

const CLOSE := 0.001  # their numbers are doubles, ours are the engine's single-precision vectors


## Corner points filled in about every two pixels, as the authors were given them.
func _dense(corners: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in corners.size() - 1:
		var from: Vector2 = corners[i]
		var to: Vector2 = corners[i + 1]
		var n := maxi(1, int(from.distance_to(to) / 2.0 + 0.5))
		for k in n:
			out.append(from.lerp(to, float(k) / n))
	out.append(corners[-1])
	return out


func _recognizer() -> QRecognizer:
	var q := QRecognizer.new()
	q.add_template("triangle", _dense([Vector2(0, 0), Vector2(50, 87), Vector2(100, 0), Vector2(0, 0)]))
	q.add_template("box", _dense([Vector2(0, 0), Vector2(100, 0), Vector2(100, 100), Vector2(0, 100), Vector2(0, 0)]))
	q.add_template("ell", _dense([Vector2(0, 0), Vector2(0, 100), Vector2(60, 100)]))
	return q


func _check(stroke: Array, name: String, score: float) -> void:
	var got := _recognizer().recognize(PackedVector2Array(stroke))
	assert_str(got.name).is_equal(name)
	assert_float(got.score).is_equal_approx(score, CLOSE)


func test_the_authors_answers() -> void:
	_check([Vector2(4, 2), Vector2(55, 80), Vector2(96, 5), Vector2(8, 1)], "triangle", 1.0)
	_check([Vector2(2, 3), Vector2(90, 8), Vector2(104, 95), Vector2(5, 108), Vector2(1, 9)], "box", 0.613726)
	_check([Vector2(3, 0), Vector2(0, 90), Vector2(70, 104)], "ell", 0.951181)


func test_a_stroke_with_no_length_is_nothing() -> void:
	assert_str(_recognizer().recognize(PackedVector2Array([Vector2(5, 5), Vector2(5, 5)])).name).is_equal("")
