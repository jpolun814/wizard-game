extends GdUnitTestSuite
## Layer: unit (rules, no world). CLAUDE.md rule 8: everything left to chance comes from the world's seed, through `Dice` (scripts/core/dice.gd).
## Here: the same seed gives the same numbers, a different seed gives different ones, and two different things in one world throw their own dice.
## No test throws a die of its own: every number comes from a `Dice` built from a seed. Nothing here is a game figure.


func _dice(world_seed: int) -> Dice:
	var dice := Dice.new()
	dice.begin(world_seed)
	return dice


func _numbers(dice: Dice, thing: Array, count: int) -> Array:
	var rng := dice.of(thing)
	var out := []
	for i in count:
		out.append(rng.randi())
	return out


func test_the_same_seed_throws_the_same_numbers_twice() -> void:
	var first := _numbers(_dice(12345), ["creature", "kind"], 8)
	var second := _numbers(_dice(12345), ["creature", "kind"], 8)
	assert_array(first).override_failure_message("the same seed threw %s, then %s" % [first, second]).is_equal(second)


func test_a_different_seed_throws_different_numbers() -> void:
	var first := _numbers(_dice(12345), ["creature", "kind"], 8)
	var other := _numbers(_dice(54321), ["creature", "kind"], 8)
	assert_array(first).override_failure_message("two different seeds threw the same numbers, so the seed does not decide anything").is_not_equal(other)


func test_two_different_things_in_one_world_throw_their_own_numbers() -> void:
	var dice := _dice(777)
	var one := _numbers(dice, ["a volcano"], 8)
	var two := _numbers(dice, ["a brain"], 8)
	assert_array(one).override_failure_message("two things in one world threw the same numbers: they hang on each other").is_not_equal(two)


func test_a_thing_gets_the_same_numbers_whatever_else_has_thrown() -> void:
	# The dice of one thing do not hang on another's (Dice's header): a spark more somewhere must not change who is hit.
	var quiet := _dice(777)
	var busy := _dice(777)
	var distraction := busy.of(["something else"])
	for i in 20:
		distraction.randi()
	assert_array(_numbers(busy, ["a volcano"], 8)) \
		.override_failure_message("a thing threw different numbers because another thing in its world had thrown first") \
		.is_equal(_numbers(quiet, ["a volcano"], 8))
