extends GdUnitTestSuite
## The answers saved ahead of time (data/drag_reads.bin) are those the game gives now. When this fails, run tools/bake_drag_reads.gd (see its top).

const EVERY := 1999  # a shape in this many is read again (a prime, so that the samples fall all over the table)


func test_the_saved_answers_are_up_to_date() -> void:
	DragReads._load()
	assert_int(DragReads.made_from).is_equal(DragReads.mark())


func test_the_saved_answers_are_what_the_reader_says() -> void:
	var bindings := SpellData.bindings()
	var reader := StrokeReader.new()
	assert_array(DragReads.spells()).is_not_empty()
	for spell_name in DragReads.spells():
		var options: Dictionary = bindings[SpellData.SPELLS[spell_name].buttons]
		var wrong := 0
		for i in range(0, DragReads.TURNS * DragReads.TURNS * DragReads.RATIOS, EVERY):
			var shape := Vector3i(i / (DragReads.TURNS * DragReads.RATIOS), (i / DragReads.RATIOS) % DragReads.TURNS, i % DragReads.RATIOS + DragReads.RATIO_FIRST)
			if DragReads.at(spell_name, shape) != int(Caster.reads(reader, options, DragReads.stroke(shape), spell_name, Caster.TOLERANCE)):
				wrong += 1
		assert_int(wrong).is_equal(0)
