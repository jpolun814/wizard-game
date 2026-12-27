extends GutTest

## The table of how often each level's hand draws a spell so that it is read (#439): that it is of
## the gestures, drawings, hands and reader there are now, and that what it says is what reading
## them says.

var _got: Array[String] = []


func test_the_file_is_of_these_gestures_and_hands() -> void:
	var table := BrainReads.table()
	var how := "run godot --headless --path . -s tools/measure_read.gd"
	assert_eq(int(table.get("mark", 0)), BrainReads.mark(), how)
	var wrong: Array[String] = []
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		var ways: Dictionary = table["spells"].get(spell_name, {}).get("ways", {})
		# (with care alone, or with each level's wander too)
		var figures := 1 if spell.strikes.is_empty() else 1 + BrainLevel.LEVELS
		if (not ways.has("0")
				or ways.values().any(func(counts: Array) -> bool: return counts.size() != figures)):
			wrong.append(spell_name)
	assert_eq(wrong, [] as Array[String], how)


## A shape with two sides is put to the side it is drawn (Firewall's are read very differently).
func test_each_side_of_a_two_sided_shape_is_told() -> void:
	var slips := BrainSlips.new(null)
	var wrong: Array[String] = []
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		if not BrainReads.two_sided(spell):
			continue
		for way: float in [0.0, PI]:
			if not is_equal_approx(slips.way_of(spell, BrainReads.meant(spell, way)), way):
				wrong.append("%s at %.0f" % [spell_name, rad_to_deg(way)])
	assert_eq(wrong, [] as Array[String])


## The mark cannot see a change in how the recognizer works: a few figures are counted again.
func test_figures_read_again_come_out_the_same() -> void:
	var caster := Caster.new()
	add_child_autofree(caster)
	caster.set_process(false)
	caster.anchor = Vector2(-400.0, -40.0)
	caster.cast_resolved.connect(func(spell: String, _t: String, _o: Vector2, _a: float,
			_i: Dictionary) -> void: _got.append(spell))
	var wanders := BrainReads.wanders()
	# [spell, way in degrees, the level whose hand draws it]
	for cell: Array in [["Hex", 0, 1], ["Frostbolt", 0, 1], ["Firewall", 180, 5]]:
		var spell: Spell = SpellData.spells[cell[0]]
		var column := BrainLevel.LEVELS - int(cell[2])
		var read := 0
		for stroke in BrainReads.strokes(spell, deg_to_rad(cell[1]), wanders[column]):
			_got.clear()
			var drawing := InputRecord.new()
			drawing.buttons = spell.buttons
			drawing.cursor = stroke
			caster.read(drawing)
			caster.read(InputRecord.new())
			read += int(_got == ([spell.spell_name] as Array[String]))
		var counts: Array = BrainReads.table()["spells"][cell[0]]["ways"][str(cell[1])]
		# (a hand may fall the other way on another machine's arithmetic)
		assert_almost_eq(float(read), float(counts[column + 1]), 1.0, "%s at %d, level %d" % cell)
