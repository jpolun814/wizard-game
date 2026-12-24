extends "res://tests/support/brain_test.gd"

## Darkvision is sight, not a light: whoever said the chant sees by it, and nobody else does (#282).

const APART := 250.0  # past what an eclipse leaves in sight, and within the reach of the sight

var _eclipse: Eclipse
var _spikes: SpikeBed


func before_each() -> void:
	await super()
	_rival = _wizard_at(_me.global_position + Vector2(APART, 0.0))


func after_each() -> void:
	for flare: Node in _lab.get_tree().get_nodes_in_group("flares"):
		flare.free()
	if is_instance_valid(_eclipse):
		_eclipse.free()
	if is_instance_valid(_spikes):
		_spikes.free()
	super()


func test_only_the_one_who_said_it_sees_out_of_an_eclipse() -> void:
	await _darken()
	assert_true(_hidden_from(_me), "it is dark")
	_lab.rituals.give_sight(_rival)
	assert_true(_hidden_from(_me), "a rival's sight shows it nothing")
	# (a third wizard in the light of someone else's sight, close by them)
	_rival.global_position = _me.global_position + Vector2(10.0, 0.0)
	assert_true(SpellTargets.sight_blocked(_lab.get_tree(), _me.center(),
		_me.center() + Vector2(APART, 0.0), _me), "nor from beside them")
	_lab.rituals.give_sight(_me)
	assert_false(SpellTargets.sight_blocked(_lab.get_tree(), _me.center(),
		_me.center() + Vector2(APART, 0.0), _me), "by its own it sees")
	assert_true(SpellTargets.sight_blocked(_lab.get_tree(), _me.center(),
		_me.center() + Vector2(Flare.LIGHT_RADIUS + 50.0, 0.0), _me), "as far as its screen shows it")


func test_a_creature_sees_nothing_by_a_wizards_sight() -> void:
	await _darken()
	_lab.rituals.give_sight(_me)
	assert_true(SpellTargets.sight_blocked(_lab.get_tree(), _me.center(), _rival.center(), null))


func test_a_flare_still_lights_the_one_beside_it() -> void:
	await _darken()
	var flare := Flare.new()
	flare.caster = _rival
	_lab.add_child(flare)
	flare.global_position = _me.center()
	assert_false(_hidden_from(_me))


func test_spikes_show_by_the_sight_of_whoever_is_watching_alone() -> void:
	_lab.player.set_physics_process(false)
	_me.global_position = TestStage.floor_spot(_lab, -20)  # (well away from the room's own fire)
	var col := roundi(_me.global_position.x / ArenaGen.TILE)
	_spikes = SpikeBed.new()
	_spikes.strips = [{"x": col, "width": 2,
		"floors": PackedInt32Array([roundi(_me.global_position.y / ArenaGen.TILE),
			roundi(_me.global_position.y / ArenaGen.TILE)])}]
	_lab.add_child(_spikes)
	_spikes.set_physics_process(false)
	_spikes._physics_process(0.1)
	assert_false(_spikes.shown(), "they stand in the dark")
	_lab.rituals.give_sight(_me)
	_spikes._physics_process(0.1)
	assert_false(_spikes.shown(), "an AI wizard's sight shows them to nobody else")
	_lab.player.global_position = _me.global_position
	_lab.rituals.give_sight(_lab.player)
	_spikes._physics_process(0.1)
	assert_true(_spikes.shown(), "the person's own does")


func _darken() -> void:
	_eclipse = Eclipse.new()
	_eclipse.global_position = _me.center()
	_lab.add_child(_eclipse)
	_eclipse._age = Eclipse.DEEPEN  # (the dark has settled in full)
	await wait_physics_frames(1)


func _hidden_from(looker: Wizard) -> bool:
	return SpellTargets.sight_blocked(_lab.get_tree(), looker.center(), _rival.center(), looker)
