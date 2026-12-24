extends CreatureStage

## What a wizard's body can do and what a blow does to it, in each state it can be in: frozen, a
## bear, a golem, dead, just brought back.

const TICK := 1.0 / 60.0


func _step(wizard: Wizard, seconds: float, record := InputRecord.new()) -> void:
	for k in roundi(seconds / TICK):
		WizardStep.tick(wizard, record.duplicate(), TICK)
		wizard.status.advance(TICK)


func test_wizard_shattered_out_of_the_ice_can_walk() -> void:
	var wizard := _wizard(Vector2.ZERO)
	var walk := InputRecord.new()
	walk.walk = 1.0
	_step(wizard, 0.2)
	wizard.freeze(4.0)
	var stood_at := wizard.global_position.x
	_step(wizard, 0.2, walk)
	assert_almost_eq(wizard.global_position.x, stood_at, 0.1, "held in the ice")
	SpellTargets.hurt(wizard, 5, "Earth")
	assert_false(wizard.is_frozen())
	_step(wizard, 0.2, walk)
	assert_gt(wizard.global_position.x, stood_at + 10.0, "free at once")
	# what else holds it still does
	wizard.apply_debuff("root", 4.0)
	wizard.freeze(1.0)
	SpellTargets.hurt(wizard, 5, "Earth")
	assert_gt(wizard.root_time, 3.0, "a longer hold outlasts the ice")
	wizard.free()


func test_stomp_throws_a_frozen_wizard() -> void:
	var wizard := _wizard(Vector2(80.0, 0.0))
	var giant := _mob("giant")
	wizard.freeze(3.0)
	Blows.land(wizard, 1, giant, "", Vector2(600.0, -100.0), 2.0)
	assert_eq(wizard.stuck_time, 0.0, "one held fast is thrown")
	assert_gt(wizard.shove.x, 500.0)
	wizard.free()
