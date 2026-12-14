extends GdUnitTestSuite
## Layer: scene. The tutorial's two Crimson Veil rows, with the real rules on (docs/handoff/32b_levels_build.md step 8).
## Row A: one page before it; its two turrets each land one blow, and the veil at level 1 stops two. Row B: a stack of three
## pages before it; its four turrets land four blows, which a level 1 veil cannot stop but a level 4 veil (1 page + 3) can.
## The real strike-down rule stays on: a real hit in a guarded stretch is a death. A fallen wizard is put back on
## their feet at a start, so deaths are counted from the died signal, not from the wizard's dead flag.

var _deaths := 0


func test_one_page_passes_row_a_and_row_b_kills() -> void:
	var arena: Arena = await _open()
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of(["Crimson Veil"])
	wizard.ledger.set_test_level("Crimson Veil", 1)
	await _start(arena, wizard, Tutorial.ROW_A_START)
	await _cast_veil(arena, wizard, 2)
	await _walk(arena, wizard, Tutorial.ROW_A_ZONE.y + 2)
	assert_int(_deaths).override_failure_message("a level 1 veil should pass Row A").is_equal(0)
	_free_pages_near(Tutorial.ROW_B_PAGE)  # the stack is not this case's
	await _start(arena, wizard, Tutorial.ROW_B_START)
	await _cast_veil(arena, wizard, 2)  # a fresh level 1 veil for Row B
	await _walk(arena, wizard, Tutorial.ROW_B_ZONE.y + 2)
	assert_int(_deaths).override_failure_message("Row B should kill a level 1 veil").is_equal(1)


func test_one_page_and_the_stack_pass_row_b() -> void:
	var arena: Arena = await _open()
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of([])
	await _start(arena, wizard, Tutorial.ROW_A_START)
	await _walk(arena, wizard, Tutorial.ROW_A_PAGE + 1)
	_read_near(wizard, Tutorial.ROW_A_PAGE)  # the one page: level 1
	assert_int(wizard.ledger.level("Crimson Veil")).is_equal(1)
	await _cast_veil(arena, wizard, 2)
	await _walk(arena, wizard, Tutorial.ROW_A_ZONE.y + 2)
	assert_int(_deaths).is_equal(0)
	await _walk(arena, wizard, Tutorial.ROW_B_PAGE + 2)
	_read_near(wizard, Tutorial.ROW_B_PAGE)  # the stack: three more copies, so level 4
	assert_int(wizard.ledger.level("Crimson Veil")).is_equal(4)
	await _cast_veil(arena, wizard, 5)  # level 4 stops five
	await _walk(arena, wizard, Tutorial.ROW_B_ZONE.y + 2)
	assert_int(_deaths).override_failure_message("a level 4 veil should pass Row B").is_equal(0)


func test_without_a_page_row_a_kills() -> void:
	var arena: Arena = await _open()
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of([])
	await _start(arena, wizard, Tutorial.ROW_A_START)
	await _walk(arena, wizard, Tutorial.ROW_A_ZONE.y + 2)
	assert_int(_deaths).override_failure_message("Row A should kill with no veil").is_equal(1)


func _open() -> Arena:
	var host := await SuiteRoom.open(self, "res://scenes/tutorial.tscn")
	await SuiteRoom.frames(self, 60)
	var arena: Arena = host.current
	arena.player.infinite_time = 1.0e9
	arena.player.died.connect(func() -> void: _deaths += 1)
	_deaths = 0
	return arena


## Stands the wizard on the ground at a column, the way a fall puts them back on their feet.
func _start(arena: Arena, wizard: Wizard, column: int) -> void:
	wizard.global_position = arena.ground_below(Vector2(ArenaGen.column_x(column), 0.0))
	await SuiteRoom.frames(self, 5)


## Casts Crimson Veil at the wizard's level and checks how many blows it now stops.
func _cast_veil(arena: Arena, wizard: Wizard, blows: int) -> void:
	var spell: Spell = SpellData.spells["Crimson Veil"]
	arena.spawn_spell("Crimson Veil", spell.targeting, wizard.center(), 0.0, {}, wizard)
	await SuiteRoom.frames(self, 2)
	assert_int(wizard.veil).override_failure_message("the veil stops %d, not %d" % [wizard.veil, blows]).is_equal(blows)


## Walks right at normal speed, holding the move key, until the column or until the wizard dies.
func _walk(arena: Arena, wizard: Wizard, column: int) -> void:
	var end_x := float(ArenaGen.column_x(column))
	var frames := 0
	var deaths := _deaths
	while wizard.global_position.x < end_x and _deaths == deaths and frames < 3000:
		wizard.stamina = wizard.max_stamina
		Input.action_press("move_right")
		await get_tree().physics_frame
		frames += 1
	Input.action_release("move_right")


## Reads the pages lying near a column into the wizard's ledger, as the player's read does.
func _read_near(wizard: Wizard, column: int) -> void:
	for node in get_tree().get_nodes_in_group(&"pages"):
		if absf(node.global_position.x - ArenaGen.column_x(column)) < 3.0 * ArenaGen.TILE:
			node.take(wizard.ledger)


func _free_pages_near(column: int) -> void:
	for node in get_tree().get_nodes_in_group(&"pages"):
		if absf(node.global_position.x - ArenaGen.column_x(column)) < 3.0 * ArenaGen.TILE:
			node.free()
