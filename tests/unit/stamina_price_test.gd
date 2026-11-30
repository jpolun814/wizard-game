extends GdUnitTestSuite
## What the AI infers about a rival for the price of stamina (`StaminaPrice`): what they may hold, and how soon they can pay for it.


func test_a_page_it_holds_itself_is_not_one_the_rival_may_have() -> void:
	var theirs := StaminaPrice.possible(["Spark"], {})
	assert_bool(theirs.has("Spark")).is_false()
	assert_bool(theirs.has("Frostbolt")).is_true()


func test_what_it_is_seen_to_cast_outweighs_what_it_only_might() -> void:
	var theirs := StaminaPrice.possible([], {"Spark": {"n": 3}})
	assert_float(theirs["Spark"]).is_greater(0.7)
	var total := 0.0
	for spell_name: String in theirs:
		total += theirs[spell_name]
	assert_float(total).is_equal_approx(1.0, 0.001)


func test_one_seen_to_strike_from_above_makes_turning_shots_worth_less() -> void:
	var before := StaminaPrice.share_thrown(StaminaPrice.possible([], {}))
	var after := StaminaPrice.share_thrown(StaminaPrice.possible([], {"Spark": {"n": 3}}))
	assert_float(after).is_less(before)


func test_a_rival_with_too_little_cannot_attack_until_they_have_it_back() -> void:
	assert_float(StaminaPrice.wait_for(50.0, 20.0)).is_equal(0.0)
	assert_float(StaminaPrice.wait_for(10.0, 30.0)).is_equal_approx(Wizard.REGEN_DELAY + 20.0 / Wizard.STAMINA_REGEN, 0.001)
