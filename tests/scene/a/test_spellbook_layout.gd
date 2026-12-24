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


func _words_on(book: Spellbook) -> Array:
	var words := []
	for label: Label in book.find_children("*", "Label", true, false):
		if label.is_visible_in_tree() and not label.is_queued_for_deletion():
			words.append(label.text)
	return words


func test_a_page_reads_what_the_ledger_holds_now() -> void:
	var kept := _lab.player.ledger
	_lab.player.ledger = Ledger.of(["Ignite"])
	var ignite: Spell = SpellData.spells["Ignite"]
	var book := Spellbook.new()
	_lab.add_child(book)
	await wait_process_frames(2)
	book.show_page("Ignite")
	await wait_seconds(0.3)
	assert_has(_words_on(book), "NEW!")

	_lab.player.ledger.mark_cast("Ignite")
	await wait_process_frames(2)
	assert_does_not_have(_words_on(book), "NEW!", "cast with the book open")

	book._toggle()
	await wait_seconds(0.3)
	_lab.player.ledger.learn("Ignite")  # a second copy, read with the book shut
	book._toggle()
	await wait_seconds(0.3)
	assert_has(_words_on(book), ignite.damage_line(2))
	assert_has(_words_on(book), ignite.cost_line(2))

	book.queue_free()
	_lab.player.ledger = kept
