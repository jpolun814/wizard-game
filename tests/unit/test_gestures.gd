extends GutTest


func test_stroke_measure_helpers() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(30, 0), Vector2(30, 40)])
	assert_almost_eq(StrokeMeasure.length(line), 70.0, 0.01)
	var corner_idx := StrokeMeasure.corner(line)
	assert_eq(corner_idx, 1)
	var shifted := StrokeMeasure.to_world(line, Vector2(10, 20))
	assert_eq(shifted[0], Vector2(10, 20))
	assert_eq(shifted[2], Vector2(40, 60))


func test_every_spell_preview_scores_against_its_own_gesture() -> void:
	var bindings := SpellData.bindings()
	var problems: Array[String] = []
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		var points := GestureTemplates.preview_points(spell.gesture)
		if points.size() < 2:
			problems.append("%s: preview too short for '%s'" % [spell_name, spell.gesture])
			continue
		var cloud := QRecognizer.make_cloud(spell.gesture, points)
		var score := GestureLibrary.likeness(cloud, spell.gesture)
		if score < 0.7:
			problems.append("%s: self-likeness too low (%.3f) for '%s'" % [
				spell_name, score, spell.gesture
			])
		var school_gestures: Array = bindings[spell.buttons].keys()
		var rec := GestureLibrary.recognizer(school_gestures)
		var got: Dictionary = rec.recognize_cloud(cloud)
		var expected := "flick" if spell.gesture in [
			"wall", "stone_wall", "flick_toward"
		] else spell.gesture
		if String(got.get("name", "")) != expected:
			problems.append("%s: expected '%s', got '%s' (score %.3f)" % [
				spell_name, expected, String(got.get("name", "")), float(got.get("score", 0.0))
			])
	assert_eq(problems.size(), 0, "Gesture audit failed:\n%s" % "\n".join(problems))


func test_likeness_scores_mirrored_variant_high() -> void:
	var pts := GestureTemplates.preview_points("wave")
	var mirrored := PackedVector2Array()
	for p: Vector2 in pts:
		mirrored.append(Vector2(-p.x, p.y))
	var cloud := QRecognizer.make_cloud("wave", mirrored)
	var score := GestureLibrary.likeness(cloud, "wave")
	assert_gt(score, 0.7, "Mirrored wave should match gesture clouds")
