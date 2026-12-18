extends GdUnitTestSuite
## Layer: unit (rules, no world). Which spells the server passes to a person and how far each carries (Interest.passes, Interest.carries).
## A spell that is a shot and does not last is passed on; anything that lasts is not. A shot carries as far as its farthest reach, from its
## strike or from any of its parts, and never less than its strike's own reach in tiles. The spells here are built from their own numbers,
## so no figure of the game's is written in this file. Says nothing about how far a spell looks to travel on screen.


func _spell(strikes: Dictionary, lasts: float = 0.0, parts: Array[Dictionary] = [], strike_reach: int = 0) -> Spell:
	var spell := Spell.new()
	spell.strikes = strikes
	spell.lasts = lasts
	spell.parts = parts
	spell.strike_reach = strike_reach
	return spell


func test_a_shot_that_does_not_last_is_passed_on() -> void:
	assert_bool(Interest.passes(_spell({"by": "shot"}))) \
		.override_failure_message("a shot that does not last is not passed on").is_true()


func test_a_spell_that_lasts_is_not_passed_on_even_when_it_is_a_shot() -> void:
	assert_bool(Interest.passes(_spell({"by": "shot"}, 4.0))) \
		.override_failure_message("a shot that lasts was passed on").is_false()


func test_a_spell_that_is_not_a_shot_is_not_passed_on() -> void:
	assert_bool(Interest.passes(_spell({"by": "roll"}))) \
		.override_failure_message("a spell that rolls was passed on as a shot").is_false()


func test_a_shot_carries_as_far_as_its_farthest_reach() -> void:
	var spell := _spell({"by": "shot", "reach": 300.0}, 0.0, [{"reach": 1200.0}], 0)
	assert_float(Interest.carries(spell)) \
		.override_failure_message("a part reaching 1200 and a strike reaching 300 carries %s" % Interest.carries(spell)).is_equal(1200.0)


func test_a_strike_reach_in_tiles_is_the_least_a_shot_carries() -> void:
	var spell := _spell({"by": "shot", "reach": 100.0}, 0.0, [], 4)
	assert_float(Interest.carries(spell)) \
		.override_failure_message("4 tiles and a strike of 100 px carries %s" % Interest.carries(spell)) \
		.is_equal(4.0 * float(ArenaGen.TILE))
