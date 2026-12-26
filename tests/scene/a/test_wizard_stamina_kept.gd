extends CreatureStage

## What is kept of a wizard's stamina: the wounds a Recovery can bring back, and what one who has
## fainted gets up with.

const TICK := 1.0 / 60.0


func test_wounds_older_than_a_recovery_looks_back_are_forgotten() -> void:
	var wizard := _wizard(Vector2.ZERO)
	for k in 20:
		wizard.mending.lost(1.0)
		wizard.mending.tick(1.0)
	wizard.mending.lost(1.0)
	var kept: Array = wizard.mending.timers()["losses"]
	assert_eq(kept.size(), 11, "the last ten seconds of them")
	assert_eq(wizard.mending.recent_loss(), 11.0)
	wizard.free()


func test_a_wizard_who_faints_gets_up_with_no_more_than_the_most_they_have() -> void:
	var wizard := _wizard(Vector2.ZERO)
	wizard.max_stamina = 4.0
	wizard.stamina = 4.0
	wizard.faint()
	for k in roundi((wizard.faint_left + 0.1) / TICK):
		WizardStep.tick(wizard, InputRecord.new(), TICK)
	assert_false(wizard.fainted)
	assert_eq(wizard.stamina, 4.0)
	wizard.free()
