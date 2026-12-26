extends "res://tests/support/brain_test.gd"

## What a pull and a pit do to a body is time it cannot use for getting out of the way, worked out
## from the motion (#392).


## What one cast is worth at a rival this far off, with a blow of its own to follow it up.
func _worth(spell_name: String, dist: float) -> float:
	_me.ledger = Ledger.of([spell_name])
	_rival = _wizard_at(_me.global_position + Vector2(200.0, 0.0))
	await wait_physics_frames(3)
	_brain._sense(0.1)
	_brain._sense(0.1)
	_brain.picture.refresh()
	_brain.threat.my_rate = 5.0
	_brain.threat.refresh()
	var foe: Dictionary = _brain.picture.foes[0].duplicate()
	foe.merge({"dist": dist, "seen": true, "grounded": true,
		"center": _me.center() + Vector2(dist, 0.0), "feet": _me.global_position + Vector2(dist, 0.0),
		"vel": Vector2.ZERO}, true)
	return _brain.attack.value(spell_name, foe, 0.5, [])["value"]


func test_a_black_hole_is_worth_casting() -> void:
	assert_gt(await _worth("Black Hole", 900.0), 0.0)


func test_a_tornado_is_worth_casting() -> void:
	assert_gt(await _worth("Tornado", 200.0), 0.0)


func test_a_sinkhole_is_worth_casting() -> void:
	assert_gt(await _worth("Sinkhole", 200.0), 0.0)


## A hole holds its own caster too while they stand where it is still stronger than a walk.
func test_a_black_hole_close_by_costs_its_caster() -> void:
	var near := await _worth("Black Hole", 200.0)
	_rival.free()
	assert_lt(near, await _worth("Black Hole", 900.0))


func test_a_pull_takes_more_pace_the_nearer_it_is() -> void:
	var does: Dictionary = SpellData.spells["Black Hole"].strikes
	var lost := func(dist: float) -> float:
		return Motion.pace_lost(Motion.drawn_in(does["pull"], does["pull_reach"], dist), Wizard.SPEED,
			does["lasts"])
	assert_almost_eq(lost.call(80.0), float(does["lasts"]), 0.1, "beside it, nearly all of it")
	assert_lt(lost.call(900.0), 0.5, "where a shove dies away as fast as it is given, hardly any")
	assert_eq(lost.call(float(does["pull_reach"])), 0.0, "and none past its reach")


## Falling in and jumping out again: longer the deeper, and no end to it past a jump's height.
func test_a_deeper_pit_takes_longer_to_get_out_of() -> void:
	var gravity := float(ProjectSettings.get_setting("physics/2d/default_gravity"))
	var jump := Wizard.JUMP_VELOCITY * Wizard.JUMP_VELOCITY / (2.0 * gravity)
	assert_gt(Motion.pit_seconds(120.0, gravity), Motion.pit_seconds(56.0, gravity))
	assert_eq(Motion.pit_seconds(jump + 1.0, gravity), INF)


func test_a_flytrap_is_known_to_daze_whoever_it_swallows() -> void:
	var said: Dictionary = SpellData.spells["Flytrap"].strikes.get("states", {})
	assert_eq(float(said.get("dazed", 0.0)), Flytrap.HOLD_SECONDS)
