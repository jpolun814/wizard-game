extends GdUnitTestSuite
## Layer: scene (a real wizard on the test stage, run frame by frame). Stamina is what a cast costs and what a wizard has left to cast with.
## Here: spending takes stamina down by what was asked, refuses what is not there (and then changes nothing), never goes past the maximum, and
## comes back over time when nothing is spent. Rules, not numbers: the test reads the stamina the wizard has, never a regeneration figure.
## The stage starts with no unlimited stamina, but `infinite_time` is still set to zero, so the test states that it is judging a cost (a cost can only be seen with that taken away).

const SETTLE_FRAMES := 90


func _wizard() -> Wizard:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var wizard: Wizard = (host.current as Arena).player
	wizard.infinite_time = 0.0
	wizard.stamina = wizard.max_stamina
	return wizard


func test_spending_takes_that_much_stamina_and_says_yes() -> void:
	var wizard := await _wizard()
	var before := wizard.stamina
	var said := WizardBody.spend(wizard, 10.0)
	assert_bool(said).override_failure_message("spending 10 with %.1f in hand said no" % before).is_true()
	assert_float(wizard.stamina).override_failure_message("spending 10 left %.1f, not %.1f" % [wizard.stamina, before - 10.0]).is_equal_approx(before - 10.0, 0.01)


func test_spending_more_than_there_is_says_no_and_changes_nothing() -> void:
	var wizard := await _wizard()
	wizard.stamina = 5.0
	var said := WizardBody.spend(wizard, 50.0)
	assert_bool(said).override_failure_message("a cast of 50 with 5 in hand was let through").is_false()
	assert_float(wizard.stamina).override_failure_message("a refused cast changed stamina to %.1f" % wizard.stamina).is_equal_approx(5.0, 0.01)


func test_stamina_never_goes_above_the_maximum() -> void:
	var wizard := await _wizard()
	wizard.stamina = wizard.max_stamina
	await SuiteRoom.frames(self, 120)
	assert_float(wizard.stamina).override_failure_message("stamina rose to %.1f, above the maximum %.1f" % [wizard.stamina, wizard.max_stamina]).is_less_equal(wizard.max_stamina + 0.001)


func test_stamina_comes_back_over_time_when_nothing_is_spent() -> void:
	var wizard := await _wizard()
	wizard.stamina = 0.0
	await SuiteRoom.frames(self, 300)
	assert_float(wizard.stamina).override_failure_message("after 300 quiet frames stamina is still %.2f" % wizard.stamina).is_greater(0.0)
