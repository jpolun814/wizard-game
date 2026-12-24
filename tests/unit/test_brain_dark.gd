extends "res://tests/support/brain_test.gd"

## The Charm of Darkvision lights the dark for whoever said it, a person or an AI wizard, and for
## nobody else (#156).

const FAR := 200.0  # inside the light, and well out of the reach of anything else in the room

var _dark: CanvasModulate


func before_each() -> void:
	await super()
	_dark = CanvasModulate.new()
	_dark.color = Color(0.02, 0.02, 0.02)
	_dark.add_to_group("darkness")
	_lab.add_child(_dark)
	_rival = _wizard_at(_me.global_position + Vector2(FAR, 0.0))
	await wait_physics_frames(2)
	assert_true(_me.eyes.on_screen(_rival.center()))
	assert_false(_me.eyes.sees_wizard(_rival), "it is dark")


func after_each() -> void:
	for flare: Node in _lab.get_tree().get_nodes_in_group("flares"):
		flare.free()
	_dark.free()
	super()


func test_the_chant_lights_the_dark_for_an_ai_wizard() -> void:
	_lab.rituals.give_sight(_me)
	_forget_lights()
	assert_true(_me.eyes.sees_wizard(_rival))
	_rival.global_position.x = _me.global_position.x + Flare.LIGHT_RADIUS + 20.0
	assert_false(_me.eyes.sees_wizard(_rival), "no farther than the light goes")
	_brain._sense(0.1)
	assert_eq(_brain.self_model.chant_value("darkvision"), 0.0, "and it need not be said again")


func test_a_person_s_darkvision_lights_nothing_for_an_ai_wizard() -> void:
	assert_null(_rival.brain, "as a person's wizard has none")
	_lab.rituals.give_sight(_rival)
	_forget_lights()
	assert_false(_me.eyes.sees_wizard(_rival), "nobody else sees the light")
	assert_false(_me.eyes.lit(_rival.center()))
	assert_true(_rival.eyes.sees_wizard(_me), "they see by it themselves")


func test_a_flare_is_seen_by_everyone() -> void:
	var flare := Flare.new()
	flare.caster = _rival
	_lab.add_child(flare)
	_forget_lights()
	assert_true(_me.eyes.sees_wizard(_rival))


func test_another_s_darkvision_does_not_make_a_light_of_its_own_worthless() -> void:
	_brain._sense(0.1)
	_brain.goals.rate = 1.0
	assert_gt(_brain.self_model.chant_value("darkvision"), 0.0, "a light is worth having here")
	_lab.rituals.give_sight(_rival)
	_forget_lights()
	assert_gt(_brain.self_model.chant_value("darkvision"), 0.0)


## The lights of the room are looked for only now and then: here, at once.
func _forget_lights() -> void:
	_lab._lights_frame = -1000
	_me.eyes._lights_frame = -1
	_rival.eyes._lights_frame = -1
