extends GdUnitTestSuite
## Layer: scene, on the stage with one bottle (SuiteStage.bottles). A familiar follows its wizard (docs/handoff/33b_familiars_build.md step 3). Header limit: this proves where
## the body goes, not how the walk looks. The familiar is a body made from the wizard's ledger (Familiar.keep), so the
## bond is made through the real Arena.bond, not by hand.

func test_a_bonded_wizard_has_a_familiar_that_follows_it() -> void:
	var arena := await _bonded_arena()
	var wizard: Wizard = arena.player
	var familiar := _familiar_of(wizard)
	assert_object(familiar).override_failure_message("a bonded wizard has no familiar body").is_not_null()
	await _walk_right(arena, wizard, 40)
	await SuiteRoom.frames(self, 60)
	var gap := absf(familiar.global_position.x - wizard.global_position.x)
	assert_float(gap).override_failure_message("the familiar is %.0f px behind its wizard after walking" % gap) \
		.is_less(Familiar.TELEPORT_FAR)


func test_a_familiar_teleports_when_its_wizard_gets_far_ahead() -> void:
	var arena := await _bonded_arena()
	var wizard: Wizard = arena.player
	var familiar := _familiar_of(wizard)
	wizard.global_position.x += 600.0  # a jump far past its reach, as a rocket or a fall would
	await SuiteRoom.frames(self, 4)
	var gap := absf(familiar.global_position.x - wizard.global_position.x)
	assert_float(gap).override_failure_message("a familiar %.0f px behind did not catch up" % gap) \
		.is_less(Familiar.TELEPORT_FAR)


func test_a_bonded_wizard_is_the_only_owner_of_its_familiar() -> void:
	var arena := await _bonded_arena()
	var wizard: Wizard = arena.player
	var mine := 0
	for body in arena.get_tree().get_nodes_in_group("familiars"):
		if (body as Familiar).wizard == wizard:
			mine += 1
	assert_int(mine).override_failure_message("the wizard has %d familiars, not one" % mine).is_equal(1)


func _bonded_arena() -> Arena:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.bottles = PackedStringArray(["Fire"])
	var host := await SuiteRoom.open_node(self, stage)
	await SuiteRoom.frames(self, 60)
	var arena: Arena = host.current
	arena.player.infinite_time = 1.0e9
	arena.player.ledger = Ledger.of([])
	var bottle := arena.get_tree().get_nodes_in_group("bottles")[0] as FamiliarBottle
	arena.player.global_position = arena.ground_below(Vector2(bottle.global_position.x, 0.0))
	await SuiteRoom.frames(self, 5)
	arena.read_page(bottle, arena.player)
	await SuiteRoom.frames(self, 10)
	return arena


func _familiar_of(wizard: Wizard) -> Familiar:
	for body in get_tree().get_nodes_in_group("familiars"):
		if (body as Familiar).wizard == wizard:
			return body as Familiar
	return null


## Holds the move key until the wizard has gone `frames` physics frames.
func _walk_right(arena: Arena, wizard: Wizard, frames: int) -> void:
	for _i in frames:
		wizard.stamina = wizard.max_stamina
		Input.action_press("move_right")
		await get_tree().physics_frame
	Input.action_release("move_right")
