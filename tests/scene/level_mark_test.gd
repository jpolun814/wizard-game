extends GdUnitTestSuite
## Layer: scene. The level mark of a spell (a small up arrow) shows at level 2 and not at level 1, and says the level
## (docs/handoff/32b_levels_build.md step 7). The mark sits beside the foot lines, which this test does not check.
## A spell's page is drawn only when its spread is shown, so the test opens the page before it counts marks.


func test_level_mark_shows_at_level_two_and_not_at_level_one() -> void:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 30)
	var arena: Arena = host.current
	var book := arena.spellbook
	arena.player.ledger.learn("Frostbolt")
	arena.player.ledger.set_test_level("Frostbolt", 1)
	book.refresh()
	book.show_page("Frostbolt")
	await SuiteRoom.frames(self, 5)
	assert_int(_marks_of(book, "Frostbolt").size()).is_equal(0)
	arena.player.ledger.set_test_level("Frostbolt", 2)
	book.refresh()
	book.show_page("Frostbolt")
	await SuiteRoom.frames(self, 5)
	var marks := _marks_of(book, "Frostbolt")
	assert_int(marks.size()).is_equal(1)
	if marks.size() == 1:
		var number: Label = null
		for child: Node in marks[0].get_children():
			if child is Label:
				number = child
		assert_str(number.text if number != null else "").is_equal("2")
		assert_str(marks[0].tooltip_text).starts_with("Level 2")


## The level marks on the book that belong to this spell.
func _marks_of(book: Node, spell_name: String) -> Array:
	var found := []
	for node in get_tree().get_nodes_in_group(&"page_level_marks"):
		if book.is_ancestor_of(node) and node.get_meta(&"spell") == spell_name:
			found.append(node)
	return found


## The page's foot lines change with the level: the cost line the page shows at level 4 is the one the spell
## gives at level 4, and not the one it showed at level 1.
func test_the_foot_lines_change_with_the_level() -> void:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 30)
	var arena: Arena = host.current
	var book := arena.spellbook
	var s: Spell = SpellData.spells["Frostbolt"]
	arena.player.ledger.learn("Frostbolt")
	arena.player.ledger.set_test_level("Frostbolt", 1)
	book.refresh()
	book.show_page("Frostbolt")
	await SuiteRoom.frames(self, 5)
	assert_int(_labels_saying(book, s.cost_line(1)).size()).is_greater(0)
	arena.player.ledger.set_test_level("Frostbolt", 4)
	book.refresh()
	book.show_page("Frostbolt")
	await SuiteRoom.frames(self, 5)
	assert_int(_labels_saying(book, s.cost_line(4)).size()).is_greater(0)
	assert_str(s.cost_line(4)).is_not_equal(s.cost_line(1))


## The labels on the book whose text is this line.
func _labels_saying(book: Node, text: String) -> Array:
	var found := []
	for node in book.find_children("*", "Label", true, false):
		if node.text == text:
			found.append(node)
	return found


## Every spell's page, at level 2 and at level 10 (two digits), keeps its level mark and its school's mouse
## on the page: a level number or a row of states must not push either off the edge. Found by eye in Bathe's
## page (its eight states left no room for the mouse). Nothing here checks the layout beyond these two
## rectangles.
func test_every_spell_page_keeps_its_mark_and_mouse_on_the_page_at_high_levels() -> void:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 30)
	var arena: Arena = host.current
	var book := arena.spellbook
	var pushed := []
	for spell_name: String in SpellData.spells:
		for level: int in [2, 10]:
			arena.player.ledger.learn(spell_name)
			arena.player.ledger.set_test_level(spell_name, level)
			book.refresh()
			book.show_page(spell_name)
			await SuiteRoom.frames(self, 2)
			var marks := _marks_of(book, spell_name)
			var mice := _mice_of(book, spell_name)
			if marks.is_empty() or mice.is_empty():
				pushed.append("%s at %d: no mark or mouse drawn" % [spell_name, level])
				continue
			var page := _page_of_node(marks[0])
			for node: Control in [marks[0], mice[0]]:
				if not page.get_global_rect().encloses(node.get_global_rect()):
					pushed.append("%s at %d: %s is off the page" % [spell_name, level, node.name])
	assert_array(pushed).is_empty()


## The school mouse icons on the book that belong to this spell's page.
func _mice_of(book: Node, spell_name: String) -> Array:
	var found := []
	for node: Node in book.find_children("*", "", true, false):
		if node is MouseIcon and node.get_meta(&"spell", "") == spell_name:
			found.append(node)
	return found


## The page column a node sits in: its nearest VBoxContainer ancestor.
func _page_of_node(node: Node) -> Control:
	var at := node.get_parent()
	while at != null and not at is VBoxContainer:
		at = at.get_parent()
	return at as Control
