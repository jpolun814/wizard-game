extends GutTest

var _lab: Lab


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(2)


func after_all() -> void:
	TestStage.close(_lab)


func test_spellbook_high_level_pages_stay_valid() -> void:
	var ledger := _lab.player.ledger
	ledger.everything = true
	for name: String in SpellData.spells:
		ledger.test_levels[name] = 10
	var book := Spellbook.new()
	_lab.add_child(book)
	await wait_physics_frames(2)

	for name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[name]
		var lines := spell.level_lines(10)
		assert_false(lines.is_empty(), "%s at level 10 should have level_lines" % name)
		var mark := book._level_mark(spell, 10)
		assert_not_null(mark, "%s at level 10 should build a level mark" % name)
		assert_gt(mark.custom_minimum_size.x, 0.0)
		assert_gt(mark.custom_minimum_size.y, 0.0)
		mark.free()

		var mark2 := book._level_mark(spell, 2)
		assert_not_null(mark2, "%s at level 2 should build a level mark" % name)
		mark2.free()

	book.show_page("Ignite")
	await wait_physics_frames(1)
	book.show_page("Bathe")
	await wait_physics_frames(1)
	book.queue_free()
