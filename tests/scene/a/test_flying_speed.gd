extends CreatureStage

## In the sky a wizard steers both ways: whatever slows or quickens them sideways does the same up
## and down.

const TICK := 1.0 / 60.0

const STATES := {
	"slowed": ["slow_time", 30.0],
	"mired": ["sink_time", 30.0],
	"tangled": ["tangle_time", 30.0],
	"hasted": ["haste_time", 30.0],
	"sturdy": ["obsidian_time", 30.0],
	"out of stamina": ["stamina", 0.0],
}


## The speed a wizard flying with a key held comes to, up the sky.
func _climb_speed(wizard: Wizard) -> float:
	var up := InputRecord.new()
	up.fly = -1.0
	wizard.global_position = _spot + Vector2(0.0, -2000.0)
	wizard.flying = true
	for k in 120:
		wizard.pad.take(up.duplicate())
		WizardMotion.fly(wizard, TICK)
		wizard.pad.end_tick()
	return -wizard.velocity.y


func test_each_state_slows_up_and_down_by_the_same_share_as_sideways() -> void:
	var names: Array = STATES.keys()
	names.append_array(["bear", "golem", "bleeding"])
	for state: String in names:
		var wizard := _wizard(Vector2.ZERO)
		var wound: Hemorrhage = null
		match state:
			"bear":
				wizard.bear.begin()
			"golem":
				wizard.golem.begin()
				wizard.root_time = 0.0
			"bleeding":
				wound = Hemorrhage.new()
				wound.target = wizard
				_lab.add_child(wound)
				wound.set_physics_process(false)
			_:
				wizard.set(STATES[state][0], STATES[state][1])
		var share := WizardMotion.walking_speed(wizard) / Wizard.SPEED
		assert_ne(share, 1.0, "%s changes the pace" % state)
		assert_almost_eq(_climb_speed(wizard), Wizard.FLY_SPEED * share, 0.5, state)
		if wound != null:
			wound.free()
		wizard.free()


func test_a_wizard_in_no_state_flies_as_fast_as_ever() -> void:
	var wizard := _wizard(Vector2.ZERO)
	assert_almost_eq(_climb_speed(wizard), Wizard.FLY_SPEED, 0.5)
	wizard.free()
