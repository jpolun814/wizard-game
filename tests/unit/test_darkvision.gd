extends "res://tests/support/brain_test.gd"

## Darkvision is sight, not a light: whoever said the chant sees by it, and nobody else does (#282).

const APART := 250.0  # past what an eclipse leaves in sight, and within the reach of the sight

var _eclipse: Eclipse


func before_each() -> void:
	await super()
	_rival = _wizard_at(_me.global_position + Vector2(APART, 0.0))


func after_each() -> void:
	for flare: Node in _lab.get_tree().get_nodes_in_group("flares"):
		flare.free()
	if is_instance_valid(_eclipse):
		_eclipse.free()
	super()


func test_only_the_one_who_said_it_sees_out_of_an_eclipse() -> void:
	await _darken()
	assert_true(_hidden_from(_me), "it is dark")
	_lab.rituals.give_sight(_rival)
	assert_true(_hidden_from(_me), "a rival's sight shows it nothing")
	# (a third wizard in the light of someone else's sight, close by them)
	_rival.global_position = _me.global_position + Vector2(10.0, 0.0)
	assert_true(Sight.blocked(_lab.get_tree(), _me.center(),
		_me.center() + Vector2(APART, 0.0), _me), "nor from beside them")
	_lab.rituals.give_sight(_me)
	assert_false(Sight.blocked(_lab.get_tree(), _me.center(),
		_me.center() + Vector2(APART, 0.0), _me), "by its own it sees")
	assert_true(Sight.blocked(_lab.get_tree(), _me.center(),
		_me.center() + Vector2(Flare.LIGHT_RADIUS + 50.0, 0.0), _me), "as far as its screen shows it")


func test_a_creature_sees_nothing_by_a_wizards_sight() -> void:
	await _darken()
	_lab.rituals.give_sight(_me)
	assert_true(Sight.blocked(_lab.get_tree(), _me.center(), _rival.center(), null))


func test_a_flare_still_lights_the_one_beside_it() -> void:
	await _darken()
	var flare := Flare.new()
	flare.caster = _rival
	_lab.add_child(flare)
	flare.global_position = _me.center()
	assert_false(_hidden_from(_me))


func _darken() -> void:
	_eclipse = Eclipse.new()
	_eclipse.global_position = _me.center()
	_lab.add_child(_eclipse)
	_eclipse._age = Eclipse.DEEPEN  # (the dark has settled in full)
	await wait_physics_frames(1)


func _hidden_from(looker: Wizard) -> bool:
	return Sight.blocked(_lab.get_tree(), looker.center(), _rival.center(), looker)
