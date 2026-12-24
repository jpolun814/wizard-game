extends "res://tests/support/brain_test.gd"

## A stroke an AI wizard stops to draw is drawn later than it was chosen, and is still its own
## (#321).


## Running, it picks this spell for this end, stops, and draws it.
func _picks_on_the_run(option: Dictionary) -> void:
	for _k in 5:  # (its feet find the floor)
		_me.velocity = Vector2(0.0, 60.0)
		_me.move_and_slide()
	assert_true(_me.is_on_floor())
	_me.eyes.snap()
	_me.velocity = Vector2(300.0, 0.0)
	assert_false(_brain.hands._do(option), "%s can be drawn at a run" % option["name"])
	assert_false(_brain.hand.pending.is_empty(), "it is not waiting to draw it")
	_me.velocity.x = 0.0
	for _k in 30:
		_brain.hand.tick(1.0 / 60.0)
		if _me.pen.active():
			return


func test_a_false_page_laid_after_stopping_is_counted() -> void:
	_me.ledger = Ledger.of(["Mirage"])
	_picks_on_the_run({"kind": "self", "name": "Mirage", "time": 0.5})
	assert_true(_me.pen.active(), "it never drew it")
	assert_eq(_brain.hands.chose, "Mirage")
	assert_eq(_brain.baits.standing(_brain.clock), 1)


func test_an_attack_drawn_after_stopping_is_noted_and_held_still_for() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(200.0, 0.0))
	await wait_physics_frames(2)
	_me.ledger = Ledger.of(["Pebble", "Ice Prison"])
	_brain._sense(0.1)
	_brain._sense(0.1)
	_brain.hands.chose = "Pebble"
	_picks_on_the_run({"kind": "attack", "name": "Ice Prison", "time": 0.8, "chance": 0.5,
		"foe": _brain.picture.foes[0]})
	assert_true(_me.pen.active(), "it never drew it")
	assert_almost_eq(float(_brain.belief.record(_rival)["expected"]), 0.5, 0.001, "not noted")
	# walking would drag this stroke out of shape, though not a Pebble's: the feet are held
	_me.velocity.x = 150.0
	_brain.places.choice = {"kind": "walk", "x": _me.global_position.x + 300.0}
	assert_eq(_brain.places._carry_out(1.0 / 60.0), 0.0, "its feet walk while it draws")
