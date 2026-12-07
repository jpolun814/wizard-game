extends GdUnitTestSuite
## Layer: unit (pure: no scene, no world). Rule 1 of CLAUDE.md: a spell's gesture is a picture of its effect and has to be drawable.
## Here: the picture the book shows for every spell, drawn as a stroke, is read back as that same gesture.
## A loop over SpellData.spells, so a spell added tomorrow is tested tomorrow. A failing line names the spell.

## How like itself a gesture's own picture must be (0 to 1). The picture is the very stroke the recognizer's template was made from, so anything
## much under 1 means the picture cannot be drawn or the template is missing.
const OWN_LIKENESS := 0.9


func test_every_spell_has_a_picture_to_draw() -> void:
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		var picture := GestureTemplates.preview_points(spell.gesture)
		assert_bool(picture.size() >= 2) \
			.override_failure_message("%s: gesture '%s' has no picture with two points or more" % [spell_name, spell.gesture]) \
			.is_true()


func test_every_spells_picture_reads_as_its_own_gesture() -> void:
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		var picture := GestureTemplates.preview_points(spell.gesture)
		if picture.size() < 2:
			continue  # (the test above says so)
		var cloud := QRecognizer.make_cloud("", picture)
		var likeness := GestureLibrary.likeness(cloud, spell.gesture)
		assert_float(likeness) \
			.override_failure_message("%s: its picture ('%s') reads as only %.2f like itself, under %.2f" % [spell_name, spell.gesture, likeness, OWN_LIKENESS]) \
			.is_greater_equal(OWN_LIKENESS)
