extends "res://tests/support/brain_test.gd"

## For the tests of what an AI wizard makes of a bear and a golem: taking a form, and picturing a
## rival.


func _take(wizard: Wizard, form: String) -> void:
	if form == "bear":
		wizard.bear.begin()
		return
	wizard.golem.begin()
	for k in 600:
		if wizard.golem.risen():
			return
		wizard.golem.tick(1.0 / 60.0)
	fail_test("the golem did not rise")


## A rival it sees `off` to a side, pictured.
func _sees_rival(off := 200.0) -> Dictionary:
	_rival = _wizard_at(_me.global_position + Vector2(off, 0.0))
	await wait_physics_frames(3)
	return _looks()


func _looks() -> Dictionary:
	_me.eyes.snap()
	_brain.sight.look_about(0.5)
	_brain.picture.refresh()
	return _brain.picture.foes[0]
