extends GdUnitTestSuite
## Layer: scene. The spellbook's level arrow counts a familiar's levels (docs/handoff/33b_familiars_build.md step 5): a spell
## of the familiar's school known once shows level 4 (one copy plus the familiar's three) and the arrow; a spell of
## another school shows none at one copy. Header limit: this proves the number and the arrow, not how they look.


func test_own_school_spell_shows_level_four_with_an_arrow() -> void:
	var book := await _book()
	var wizard: Wizard = _player()
	wizard.ledger.learn("Frostbolt")  # Water
	wizard.ledger.set_familiar("Water")
	book.refresh()
	book.show_page("Frostbolt")
	await SuiteRoom.frames(self, 5)
	var marks := _marks_of(book, "Frostbolt")
	assert_int(marks.size()).override_failure_message("a one-copy Water spell with a Water familiar should show an arrow").is_equal(1)
	if marks.size() == 1:
		assert_str(_number_of(marks[0])).is_equal("4")


func test_other_school_spell_shows_no_arrow_at_one_copy() -> void:
	var book := await _book()
	var wizard: Wizard = _player()
	wizard.ledger.learn("Frostbolt")  # Water
	# The control first: with a Water familiar the same page does show the arrow, so an empty book cannot pass the Fire check below.
	wizard.ledger.set_familiar("Water")
	book.refresh()
	book.show_page("Frostbolt")
	await SuiteRoom.frames(self, 5)
	assert_int(_marks_of(book, "Frostbolt").size()) \
		.override_failure_message("control: a Water spell with a Water familiar should show the arrow (the book shows no mark at all)").is_equal(1)
	wizard.ledger.set_familiar("Fire")
	book.refresh()
	book.show_page("Frostbolt")
	await SuiteRoom.frames(self, 5)
	assert_int(_marks_of(book, "Frostbolt").size()) \
		.override_failure_message("a Water spell with a Fire familiar should show no arrow at one copy").is_equal(0)


func _book() -> Node:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 30)
	var arena: Arena = host.current
	arena.player.ledger = Ledger.of([])
	return arena.spellbook


func _player() -> Wizard:
	return (get_tree().get_first_node_in_group(&"player") as Wizard)


## The level marks on the book that belong to this spell.
func _marks_of(book: Node, spell_name: String) -> Array:
	var found := []
	for node in get_tree().get_nodes_in_group(&"page_level_marks"):
		if book.is_ancestor_of(node) and node.get_meta(&"spell") == spell_name:
			found.append(node)
	return found


func _number_of(mark: Node) -> String:
	for child: Node in mark.get_children():
		if child is Label:
			return (child as Label).text
	return ""
