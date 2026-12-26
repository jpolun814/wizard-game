extends CreatureStage

## What a client sends beside its input records is checked too: a number that is not real gets
## past every "farther than" test, since NAN compares false with everything.


func test_insight_tells_nothing_for_a_pointer_that_is_nowhere() -> void:
	var asker := _wizard(Vector2(0.0, 0.0))
	var rival := _wizard(Vector2(200.0, 0.0))
	asker.ledger.settle("insight")
	await wait_physics_frames(2)
	var told := func(pointer: Vector2) -> Dictionary:
		return RevealNet.facts_for(_lab, 2, asker, String(rival.name), pointer)
	assert_false((told.call(rival.center()) as Dictionary).is_empty(), "by the rival")
	for pointer: Vector2 in [Vector2(NAN, NAN), Vector2(INF, 0.0), Vector2(NAN, rival.center().y)]:
		assert_true((told.call(pointer) as Dictionary).is_empty(), "nowhere: %s" % pointer)
	asker.free()
	rival.free()


func test_a_rating_that_is_no_number_does_not_set_the_level() -> void:
	var roster := Net.roster.duplicate()
	Net.roster.assign([1, 99])  # (someone has yet to touch the book, so no match begins here)
	_lab._stepped_in(NAN)
	assert_eq(_lab._ratings.values(), [], "nothing is kept of it")
	_lab._touched.clear()
	_lab._ratings.clear()
	Net.roster.assign(roster)
