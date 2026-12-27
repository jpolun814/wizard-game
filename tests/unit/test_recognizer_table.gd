extends GutTest

## $Q's table of nearest points is worked out whole for an example, which is kept, and for a drawn
## stroke only cell by cell as it is looked up. Either way the stroke reads the same.


func test_a_stroke_reads_the_same_whether_its_table_is_filled_whole_or_as_asked() -> void:
	var gestures: Array = GestureLibrary.all_gestures()
	var reader := GestureLibrary.recognizer(gestures)
	var read := 0
	for gesture: String in gestures:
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
	assert_gt(read, 20)
