extends "res://tests/support/brain_test.gd"

## What the AI's picture knows of how a body moves and of where a spell lands (#393).

# a state -> the field of a wizard that has it on
const FIELD := {"slowed": "slow_time", "mired": "sink_time", "tangled": "tangle_time",
	"hasted": "haste_time", "sturdy": "obsidian_time"}


func _put_on(wizard: Wizard, state: String) -> void:
	match state:
		"bleeding":
			var wound := Hemorrhage.new()
			wound.target = wizard
			_lab.add_child(wound)
			wound.set_physics_process(false)
		"bear":
			wizard.bear.on = true
		"golem":
			wizard.golem.on = true
		_:
			assert_has(FIELD, state, "the test does not know how to put '%s' on" % state)
			wizard.set(FIELD[state], 30.0)


func _take_off(wizard: Wizard) -> void:
	for field: String in FIELD.values():
		wizard.set(field, 0.0)
	wizard.bear.on = false
	wizard.golem.on = false
	for wound: Node in _lab.get_tree().get_nodes_in_group("wounds"):
		wound.free()


func _agree(wizard: Wizard, what: String) -> void:
	var body := _brain.picture.body_of(wizard, wizard.global_position, true)
	assert_almost_eq(BrainPicture.pace_of(body), WizardMotion.walking_speed(wizard), 0.001, what)


func test_the_ai_walks_a_body_as_the_game_does_in_every_state_with_a_pace() -> void:
	var paced := BodyStates.TABLE.keys().filter(
		func(state: String) -> bool: return BodyStates.TABLE[state].has("pace"))
	for state: String in paced + ["bear", "golem"]:
		_put_on(_me, state)
		_agree(_me, state)
		_take_off(_me)
	_me.stamina = 0.0
	_agree(_me, "out of stamina")
	_put_on(_me, "mired")
	_put_on(_me, "bleeding")
	_agree(_me, "several at once")
	_take_off(_me)
