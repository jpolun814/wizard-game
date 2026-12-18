extends GdUnitTestSuite
## Layer: unit (rules over data, no world). A match's four worlds get narrower and the last one has no time limit (`MatchState.STAGES`).
## Moved from tests/scene/match_rules_test.gd: it reads the table and opens nothing.


func test_the_match_worlds_shrink_and_the_last_has_no_time_limit() -> void:
	var problems := PackedStringArray()
	var stages := MatchState.STAGES
	for index in range(1, stages.size()):
		if stages[index]["width"] >= stages[index - 1]["width"]:
			problems.append("world %d is %s wide, not narrower than world %d (%s)" % [index + 1, stages[index]["width"], index, stages[index - 1]["width"]])
	var last: Dictionary = stages[stages.size() - 1]
	if last["seconds"] != 0.0:
		problems.append("the last world has a time limit of %s, not none (0.0)" % str(last["seconds"]))
	assert_array(problems).override_failure_message("the match's worlds are wrong:\n  %s" % "\n  ".join(problems)).is_empty()
