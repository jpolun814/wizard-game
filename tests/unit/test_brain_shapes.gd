extends "res://tests/support/brain_test.gd"

## The strokes the hand draws are the shapes that were measured for how much of a slide they stand
## (#130): the same picture, as big, pointed the same way.


func test_the_hand_draws_the_shape_that_is_measured() -> void:
	_brain.skill = 1.0  # (a true aim: the way it is pointed is what is asked)
	for name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[name]
		if spell.gesture in ["vine", "pads", "wave", "updraft"]:
			continue  # (none of them struck with; drawn as wide or as tall as what they are for)
		for side: float in [1.0, -1.0]:
			var point := _level_with(spell, side)
			var shape := BrainShapes.drawn(spell, 0.0 if side > 0.0 else PI)
			if spell.targeting != "raised":
				_same(_brain.hand.strike_stroke(name, point), shape, name)
			if spell.targeting in ["cone", "angled", "pointed"] or spell.gesture == "flick":
				_same(MoveWorld.stroke_at(_brain.go, spell, point), shape, name)


## A point to one side that the hand points level at: level with where that spell's cast starts, and
## for what falls on the way, as far under it as it will have fallen (#427).
func _level_with(spell: Spell, side: float) -> Vector2:
	var point := _me.center() + Vector2(150.0 * side, 0.0)
	var from := BrainAim.start(_brain, spell, point)
	point.y = from.y
	var does := spell.strikes_at(1)
	if does.has("fall"):
		var flight := from.distance_to(point) / float(does["speed"])
		point.y += 0.5 * float(does["fall"]) * flight * flight
	return point


func test_a_wall_is_drawn_for_a_rival_as_it_is_measured() -> void:
	for side: float in [1.0, -1.0]:
		_rival = _wizard_at(_me.global_position + Vector2(200.0 * side, 0.0))
		await wait_physics_frames(3)
		_brain._sense(0.1)
		_brain._sense(0.1)
		_brain.opponent = _rival
		for name: String in ["Stone Wall", "Push"]:
			var shape := BrainShapes.drawn(SpellData.spells[name], 0.0 if side > 0.0 else PI)
			_same(_brain.hand.stroke_for(name, side), shape, name)
		_rival.free()


func test_an_aimed_stroke_goes_by_the_nearest_way_it_was_measured() -> void:
	var up := BrainStrokes.drift_row("Pebble", Vector2(10.0, -90.0))
	var right := BrainStrokes.drift_row("Pebble", Vector2(90.0, 10.0))
	assert_true(BrainStrokes.stands_slide(up, Vector2(-100.0, 0.0)), "a flick up is only bent by it")
	assert_false(BrainStrokes.stands_slide(up, Vector2(0.0, 100.0)), "and undone by one down")
	assert_false(BrainStrokes.stands_slide(right, Vector2(-100.0, 0.0)))


func test_a_stroke_is_judged_by_the_row_of_the_way_it_is_aimed() -> void:
	for name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[name]
		var row: Dictionary = BrainStrokes.drift_table()[name]
		for way: float in BrainShapes.ways(spell):
			if not BrainStrokes.read_at(name, Vector2.from_angle(way)):
				continue  # (it is never aimed there)
			var aimed := BrainShapes.way_of(spell, BrainShapes.drawn(spell, way))
			if row.has("aims"):
				assert_same(BrainStrokes.drift_row(name, aimed), row["aims"]["%.0f" % rad_to_deg(way)],
					"%s at %.0f" % [name, rad_to_deg(way)])
			elif row.has("leftward") and absf(cos(way)) > 0.1:
				assert_eq(aimed.x < 0.0, cos(way) < 0.0, name)


func test_an_aimed_attack_is_offered_only_where_its_stroke_is_read() -> void:
	# (#283: a Thorn Whip steeply down is nothing, a Water Jet straight up is Icicles, a Shadow Step
	# straight up is a Moonbeam)
	_brain.skill = 1.0
	_me.ledger = Ledger.complete()
	_rival = _wizard_at(_me.global_position)
	var got: Array[String] = []
	_me.caster.cast_resolved.connect(func(spell: String, _t: String, _o: Vector2, _a: float,
			_i: Dictionary) -> void: got.append(spell))
	_me.caster.read_lag = 0
	_me.caster.casts = false
	_me.caster.predicts = true
	for name: String in ["Thorn Whip", "Water Jet", "Shadow Step"]:
		for angle: int in [-137, -110, -90, -75, -44, 0, 44, 90, 136, 180]:
			_rival.global_position = (_me.global_position
				+ Vector2.from_angle(deg_to_rad(angle)) * 120.0)
			_brain._sense(0.1)
			_brain._sense(0.1)
			_brain.opponent = _rival
			var foe := {"w": _rival, "center": _rival.center()}
			if not _brain.hand.can_draw(name, foe):
				continue
			got.clear()
			_me.caster.cast_stroke(SpellData.spells[name].buttons, _brain.hand.attack_stroke(name))
			assert_eq(got, [name] as Array[String], "%s at %d" % [name, angle])


func test_a_way_the_table_allows_is_read_wherever_the_pen_is() -> void:
	# (#430: a way measured in one place was on a reading's edge, and read as another spell in others)
	var got: Array[String] = []
	_me.caster.cast_resolved.connect(func(spell: String, _t: String, _o: Vector2, _a: float,
			_i: Dictionary) -> void: got.append(spell))
	_me.caster.read_lag = 0
	_me.caster.casts = false
	_me.caster.predicts = true
	var wrong := {}
	for name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[name]
		for span: Array in BrainStrokes.drift_table().get(name, {}).get("misread", []):
			# (where the reading changes: the nearest ways the table lets it be aimed)
			for degrees: int in [int(span[0]) - BrainStrokes.READ_EVERY,
					int(span[1]) + BrainStrokes.READ_EVERY]:
				var shape := BrainStrokes.densify(BrainShapes.drawn(spell, deg_to_rad(degrees)))
				for k in 8:
					var drawing := InputRecord.new()
					drawing.buttons = spell.buttons
					drawing.cursor = BrainShapes.put(shape, _me.center() + Vector2(0.37, 0.73) * k)
					got.clear()
					_me.caster.read(drawing)
					_me.caster.read(InputRecord.new())
					if got != ([name] as Array[String]):
						wrong["%s at %d as %s" % [name, degrees, got]] = true
	assert_eq(wrong.keys(), [])


func test_an_eagle_drawn_by_a_wandering_hand_stands_what_it_is_thought_to() -> void:
	# (#115: a slide it was held to stand bent it into a Spore Puff once the hand wandered too)
	var spell: Spell = SpellData.spells["Eagle"]
	_brain.set_level(BrainLevel.DEFAULT)
	var row := BrainStrokes.drift_row("Eagle", Vector2.RIGHT)
	var shape := BrainStrokes.densify(BrainShapes.drawn(spell))
	for slide: Vector2 in [Vector2(row["right"], 0.0), Vector2(-row["left"], 0.0),
			Vector2(0.0, -row["up"]), Vector2(0.0, row["down"])]:
		for number in 12:
			_brain.rng.seed = 100 + number
			var stroke := _brain.hand.handed(shape)
			for i in stroke.size():
				stroke[i] += _me.center() + slide * BrainStrokes.DRAG_MARGIN * i / stroke.size()
			var read: String = _me.caster.glimpse(spell.buttons, stroke).get("spell", "nothing")
			assert_eq(read, "Eagle", "slid %s, hand %d" % [slide, number])


func test_stands_path_checks_bent_stroke_on_the_spot() -> void:
	# (#285: bending a planned stroke by camera movement checks directly with the recognizer)
	var pebble: Spell = SpellData.spells["Pebble"]
	assert_true(BrainStrokes.stands_path(pebble, Vector2.RIGHT,
		PackedVector2Array([Vector2.ZERO, Vector2.ZERO])), "still screen keeps shape")
	assert_false(BrainStrokes.stands_path(pebble, Vector2.RIGHT,
		PackedVector2Array([Vector2.ZERO, Vector2(-120.0, 0.0)])), "opposite slide cancels flick")
	assert_true(BrainStrokes.stands_path(pebble, Vector2.RIGHT,
		PackedVector2Array([Vector2.ZERO, Vector2(60.0, 0.0)])), "same-way slide keeps flick")


func _same(stroke: PackedVector2Array, shape: PackedVector2Array, said: String) -> void:
	var a := GestureTemplates.bounds(stroke).size
	var b := GestureTemplates.bounds(shape).size
	assert_lt(a.distance_to(b), 5.0, "%s: drawn %s, measured %s" % [said, a, b])
	var ran := StrokeMeasure.far_way(stroke)
	if BrainShapes.ways(SpellData.spells[said]).size() > 1:
		assert_lt(absf(angle_difference(ran.angle(), StrokeMeasure.far_way(shape).angle())), 0.1,
			"%s runs the way it was measured" % said)
