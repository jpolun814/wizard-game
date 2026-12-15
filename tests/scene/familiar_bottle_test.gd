extends GdUnitTestSuite
## Layer: scene. A familiar bottle is bonded with Tab (docs/handoff/33b_familiars_build.md step 4). Header limit: this proves
## which Tab does what and what the bond writes to the book; it cannot show the bottle's glow or sway.


func test_tab_on_a_bottle_bonds_its_familiar() -> void:
	var arena := await _arena()
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of([])
	var bottle := arena.get_node("TutorialBottle%d" % Tutorial.ROW_C_BOTTLE) as FamiliarBottle
	wizard.global_position = arena.ground_below(Vector2(bottle.global_position.x, 0.0))
	await SuiteRoom.frames(self, 5)
	WizardHand.read_underfoot(wizard)
	await SuiteRoom.frames(self, 3)
	assert_str(wizard.ledger.familiar) \
		.override_failure_message("Tab on a bottle with no page under it should bond the bottle's school, not '%s'" % wizard.ledger.familiar) \
		.is_equal(bottle.school)


func test_tab_reads_a_page_before_it_bonds_a_bottle() -> void:
	var arena := await _arena()
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of([])
	var bottle := arena.get_node("TutorialBottle%d" % Tutorial.ROW_C_BOTTLE) as FamiliarBottle
	var page := PagePickup.new()
	page.page = "Ignite"
	page.position = bottle.global_position
	arena.add_child(page)
	wizard.global_position = arena.ground_below(Vector2(bottle.global_position.x, 0.0))
	await SuiteRoom.frames(self, 5)
	WizardHand.read_underfoot(wizard)
	await SuiteRoom.frames(self, 3)
	assert_bool(wizard.ledger.knows_spell("Ignite")) \
		.override_failure_message("Tab over a page and a bottle should read the page first").is_true()
	assert_str(wizard.ledger.familiar) \
		.override_failure_message("the bottle should not have bonded on the same Tab: it got '%s'" % wizard.ledger.familiar) \
		.is_equal("")


func test_a_bottle_is_not_a_page_for_the_brain_or_the_pages_group() -> void:
	var arena := await _arena()
	var bottle := arena.get_node("TutorialBottle%d" % Tutorial.ROW_C_BOTTLE) as FamiliarBottle
	assert_bool(bottle.is_in_group("pages")).override_failure_message("a bottle joined the pages group").is_false()
	assert_bool(bottle.is_in_group("bottles")).override_failure_message("a bottle is not in the bottles group the brain reads").is_true()


func _arena() -> Arena:
	var host := await SuiteRoom.open(self, "res://scenes/tutorial.tscn")
	await SuiteRoom.frames(self, 60)
	var arena: Arena = host.current
	arena.player.infinite_time = 1.0e9
	return arena


## The real Tab press, through the spellbook's own input handler (the direct read_underfoot calls above
## skip it). With a bottle underfoot and no page, Tab must bond it, not open the book.
func test_a_real_tab_press_over_a_bottle_bonds_it_and_does_not_open_the_book() -> void:
	var arena := await _arena()
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of([])
	var bottle := arena.get_node("TutorialBottle%d" % Tutorial.ROW_C_BOTTLE) as FamiliarBottle
	wizard.global_position = arena.ground_below(Vector2(bottle.global_position.x, 0.0))
	await SuiteRoom.frames(self, 5)
	var press := InputEventAction.new()
	press.action = "book"
	press.pressed = true
	Input.parse_input_event(press)
	await SuiteRoom.frames(self, 3)
	assert_bool(arena.spellbook.visible) \
		.override_failure_message("Tab over a bottle opened the spellbook instead of bonding the bottle").is_false()
	assert_str(wizard.ledger.familiar) \
		.override_failure_message("Tab over a bottle did not bond it: familiar is '%s'" % wizard.ledger.familiar) \
		.is_equal(bottle.school)
