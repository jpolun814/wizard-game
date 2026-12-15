extends GdUnitTestSuite
## Layer: scene. The F1 panel's spell levels row (docs/handoff/32b_levels_build.md step 9). Set Blizzard to 30 from the panel
## and cast it on the test stage: it freezes at the floor of a quarter second (5 s less a quarter second for each level from 2 on, and
## never under 0.25 s). The panel's "Set mine" needs a spell the person knows; a spell they do not know shows "Not known" and
## gives no level. "Set AI" sets the level on every AI wizard that knows the spell.


func _stage() -> Arena:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 60)
	return host.current


func test_blizzard_at_level_thirty_from_the_panel_freezes_at_once() -> void:
	var arena := await _stage()
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of(["Blizzard"])
	arena.debug_panel.set_level("Blizzard", 30, true)
	assert_int(wizard.ledger.level("Blizzard")).override_failure_message(
		"the panel did not set Blizzard to 30 (it reads %d)" % wizard.ledger.level("Blizzard")).is_equal(30)
	var spell: Spell = SpellData.spells["Blizzard"]
	var origin := wizard.center() + Vector2(60.0, 0.0)
	var stroke := PackedVector2Array([origin + Vector2(-40.0, 0.0), origin + Vector2(40.0, 0.0)])
	arena.spawn_spell("Blizzard", spell.targeting, origin, 0.0, {"line": stroke}, wizard)
	var made: Array = wizard.made.get("Blizzard", [])
	if made.is_empty():
		assert_bool(false).override_failure_message("Blizzard was not cast").is_true()
		return
	var chill: Variant = made[0].get("chill_to_freeze")
	assert_float(float(chill)).override_failure_message(
		"Blizzard at level 30 freezes after %s s, not 0.25" % chill).is_equal_approx(0.25, 0.001)


func test_a_spell_the_person_does_not_know_gets_no_level_from_the_panel() -> void:
	var arena := await _stage()
	var wizard: Wizard = arena.player
	wizard.ledger = Ledger.of(["Spark"])
	arena.debug_panel.set_level("Blizzard", 30, true)
	assert_int(wizard.ledger.level("Blizzard")).override_failure_message(
		"an unknown spell was given a level (it reads %d, not 0)" % wizard.ledger.level("Blizzard")).is_equal(0)
	assert_bool(wizard.ledger.knows("Blizzard")).is_false()


func test_set_ai_sets_the_level_on_every_ai_wizard_that_knows_the_spell() -> void:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.rivals = 2  # (two AI wizards with brains, as a match gives them)
	var host := await SuiteRoom.open_node(self, stage)
	await SuiteRoom.frames(self, 60)
	var arena := host.current as Arena
	var others: Array = []
	for wizard: Wizard in SpellTargets.wizards(get_tree()):
		if wizard != arena.player:
			others.append(wizard)
	assert_bool(others.size() >= 2).override_failure_message("the match has fewer than two AI wizards").is_true()
	if others.size() < 2:
		return
	var knower: Wizard = others[0]
	var stranger: Wizard = others[1]
	knower.ledger = Ledger.of(["Blizzard"])
	stranger.ledger = Ledger.of(["Spark"])
	arena.debug_panel.set_level("Blizzard", 12, false)
	assert_int(knower.ledger.level("Blizzard")).override_failure_message(
		"Set AI did not reach an AI wizard that knows Blizzard").is_equal(12)
	assert_bool(stranger.ledger.knows("Blizzard")).override_failure_message(
		"Set AI taught Blizzard to a wizard that did not know it").is_false()
