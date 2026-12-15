extends GdUnitTestSuite
## Layer: scene (rules, with one wizard on the test stage). CLAUDE.md rule 11: healing is always maximum stamina (`Wizard.heal`, through
## `Mending` in scripts/wizard/mending.gd). Here: a heal raises the maximum, never above the cap, and never lowers it. Rules, not numbers: the
## test reads the cap (`Wizard.MAX_STAMINA`) and never writes a heal figure of the game's own.

const SETTLE_FRAMES := 30


func _wizard() -> Wizard:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var wizard: Wizard = (host.current as Arena).player
	wizard.infinite_time = 0.0
	return wizard


func test_a_heal_raises_the_maximum_stamina() -> void:
	var wizard := await _wizard()
	wizard.max_stamina = Wizard.MAX_STAMINA * 0.5
	wizard.stamina = 1.0
	var before := wizard.max_stamina
	wizard.heal(5.0)
	assert_float(wizard.max_stamina) \
		.override_failure_message("a heal of 5 left the maximum stamina at %.1f (it was %.1f): healing is maximum stamina" % [wizard.max_stamina, before]) \
		.is_greater(before)


func test_a_heal_never_takes_the_maximum_above_the_cap() -> void:
	var wizard := await _wizard()
	wizard.max_stamina = Wizard.MAX_STAMINA - 1.0
	wizard.heal(10000.0)
	assert_float(wizard.max_stamina) \
		.override_failure_message("a huge heal took the maximum to %.1f, above the cap %.1f" % [wizard.max_stamina, Wizard.MAX_STAMINA]) \
		.is_less_equal(Wizard.MAX_STAMINA)


func test_a_heal_never_lowers_the_maximum_stamina() -> void:
	var wizard := await _wizard()
	wizard.max_stamina = Wizard.MAX_STAMINA * 0.7
	var before := wizard.max_stamina
	wizard.heal(0.0)
	assert_float(wizard.max_stamina) \
		.override_failure_message("a heal of nothing moved the maximum from %.1f to %.1f" % [before, wizard.max_stamina]) \
		.is_equal_approx(before, 0.001)


func test_a_heal_never_leaves_stamina_above_the_maximum() -> void:
	var wizard := await _wizard()
	wizard.max_stamina = Wizard.MAX_STAMINA * 0.5
	wizard.stamina = wizard.max_stamina
	wizard.heal(25.0)
	assert_float(wizard.stamina) \
		.override_failure_message("stamina %.1f is above the maximum %.1f after a heal" % [wizard.stamina, wizard.max_stamina]) \
		.is_less_equal(wizard.max_stamina + 0.001)
