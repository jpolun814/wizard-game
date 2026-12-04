extends GdUnitTestSuite
## What the AI works out about a rival's next cast (`BrainBelief.chances`): what recorded play casts, corrected by what it has seen them cast.


func test_a_page_it_holds_itself_is_not_one_the_rival_may_have() -> void:
	var theirs := BrainBelief.chances(["Spark"], {}, 0)
	assert_bool(theirs.has("Spark")).is_false()
	assert_bool(theirs.has("Frostbolt")).is_true()


func test_what_it_is_seen_to_cast_outweighs_what_it_only_might() -> void:
	var theirs := BrainBelief.chances([], {"Spark": 20}, 20)
	var total := 0.0
	for spell_name: String in theirs:
		total += theirs[spell_name]
		if spell_name != "Spark":
			assert_float(theirs["Spark"]).is_greater(float(theirs[spell_name]))
	assert_float(total).is_less_equal(1.001)  # (the rest of the chance is casts that are not attacks)


func test_each_time_it_is_seen_it_counts_for_more() -> void:
	var before: float = BrainBelief.chances([], {}, 0).get("Spark", 0.0)
	var once: float = BrainBelief.chances([], {"Spark": 1}, 1)["Spark"]
	var often: float = BrainBelief.chances([], {"Spark": 3}, 3)["Spark"]
	assert_float(once).is_greater(before)
	assert_float(often).is_greater(once)
