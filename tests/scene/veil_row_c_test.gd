extends GdUnitTestSuite
## Layer: scene. The tutorial's third veil row, Row C (docs/handoff/33b_familiars_build.md step 7). Seven turret bolts,
## one blow each, all landing within a second. A level 4 Crimson Veil (the Row B stack) stops five, so without the
## corpse candle's bond a wizard dies at the sixth bolt. With the candle (Blood, Necromancy in the game's words) the
## +3 levels make the veil level 7, which stops eight. Header limit: this proves the rule of blows and the bond, not
## how the bolts look or feel. The real strike-down rule stays on.

var _deaths := 0


func test_without_the_candle_row_c_kills_a_level_4_veil() -> void:
	var arena: Arena = await _open()
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of(["Crimson Veil"])
	wizard.ledger.set_test_level("Crimson Veil", 4)
	await _start(arena, wizard, Tutorial.ROW_C_START)
	await _cast_veil(arena, wizard, 5)
	await _walk(arena, wizard, Tutorial.ROW_C_ZONE.y + 2)
	assert_int(_deaths) \
		.override_failure_message("Row C should kill a level 4 veil with no familiar: it stops 5 of 7 bolts") \
		.is_equal(1)


func test_with_the_candle_row_c_is_passed() -> void:
	var arena: Arena = await _open()
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of(["Crimson Veil"])
	wizard.ledger.pages["Crimson Veil"] = 4  # four copies: level 4, as the Row B stack gives (a test level would skip the bond)
	assert_int(wizard.ledger.level("Crimson Veil")).override_failure_message("before the bond the veil should be level 4").is_equal(4)
	var bottle := arena.get_node("TutorialBottle%d" % Tutorial.ROW_C_BOTTLE) as FamiliarBottle
	assert_object(bottle) \
		.override_failure_message("the tutorial has no familiar bottle before Row C: the candle cannot be bonded") \
		.is_not_null()
	await _start(arena, wizard, Tutorial.ROW_C_BOTTLE)
	arena.read_page(bottle, wizard)
	await SuiteRoom.frames(self, 3)
	assert_str(wizard.ledger.familiar).is_equal("Blood")
	assert_int(wizard.ledger.level("Crimson Veil")) \
		.override_failure_message("the candle's three levels should make the veil level 7, not %d" % wizard.ledger.level("Crimson Veil")) \
		.is_equal(7)
	await _start(arena, wizard, Tutorial.ROW_C_START)
	await _cast_veil(arena, wizard, 8)
	await _walk(arena, wizard, Tutorial.ROW_C_ZONE.y + 2)
	assert_int(_deaths).override_failure_message("a level 7 veil with the candle should pass Row C").is_equal(0)


func test_the_candle_bottle_lies_before_row_c_and_after_row_b() -> void:
	assert_int(Tutorial.ROW_C_BOTTLE).is_greater(Tutorial.ROW_B_ZONE.y)
	assert_int(Tutorial.ROW_C_BOTTLE).is_less(Tutorial.ROW_C_ZONE.x)
	assert_int(Tutorial.ROW_C_TURRETS.size()).override_failure_message("Row C should have seven turrets").is_equal(7)
	for col: int in Tutorial.ROW_C_TURRETS:
		assert_bool(col >= Tutorial.ROW_C_ZONE.x and col <= Tutorial.ROW_C_ZONE.y) \
			.override_failure_message("turret column %d lies outside Row C's zone" % col).is_true()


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
