extends CreatureStage

## A wizard who drops out of the bottom of the world: a brain's is lost, unless a second chance
## brings them back, and a person's is put back where they last stood.

const TICK := 1.0 / 60.0
const BELOW := Wizard.FALL_LIMIT + 200.0


func _step(wizard: Wizard, seconds: float) -> void:
	for k in roundi(seconds / TICK):
		WizardStep.tick(wizard, InputRecord.new(), TICK)


func _standing() -> Wizard:
	var wizard := _wizard(Vector2.ZERO)
	_step(wizard, 1.0)
	return wizard


func _drop(wizard: Wizard) -> void:
	wizard.global_position.y = BELOW
	_step(wizard, TICK)


func test_a_person_is_put_back_where_they_stood() -> void:
	var wizard := _standing()
	var stood := wizard.global_position
	_drop(wizard)
	assert_false(wizard.dead)
	assert_almost_eq(wizard.global_position.distance_to(stood), 0.0, 4.0)
	wizard.free()


func test_a_brains_wizard_is_lost() -> void:
	var wizard := _standing()
	wizard.brain = RefCounted.new()
	_drop(wizard)
	assert_true(wizard.dead)
	wizard.free()


func test_a_shape_saved_by_a_second_chance_is_a_wizard_again() -> void:
	for shape in ["bear", "golem"]:
		var wizard := _standing()
		wizard.brain = RefCounted.new()
		SecondChance.arm(wizard)
		var body: RefCounted = wizard.get(shape)
		body.call("follow", true)
		_drop(wizard)
		assert_false(wizard.dead, shape)
		assert_false(body.get("on"), shape)
		assert_eq(wizard.art, "", "%s: dressed as a wizard" % shape)
		assert_lt(wizard.global_position.y, Wizard.FALL_LIMIT, shape)
		wizard.free()
