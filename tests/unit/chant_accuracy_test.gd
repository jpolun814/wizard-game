extends GdUnitTestSuite
## Layer: unit (rules, no world). RitualInput.grade (scripts/arena/ritual_input.gd) says which chant a typed line was, how well it was said,
## and whether it was only the start of one. Rules, not numbers: the test never writes a threshold of the game's own; it reads
## `RitualInput.BACKFIRE_BELOW` where it must compare.


func test_a_chant_said_exactly_as_written_grades_as_itself_at_full_accuracy() -> void:
	var grade := RitualInput.grade("teneo")
	assert_str(grade["id"]).override_failure_message("'teneo' graded as '%s', not the chant teneo" % grade["id"]).is_equal("deep_breath")
	assert_float(grade["accuracy"]).override_failure_message("the exact words had accuracy %.2f, not 1.0" % grade["accuracy"]).is_equal_approx(1.0, 0.001)
	assert_bool(grade["unfinished"]).override_failure_message("the exact words were called unfinished").is_false()


func test_a_chant_with_one_wrong_letter_still_grades_as_that_chant_but_less_than_full() -> void:
	# "vires fluant" with one letter wrong: still the same chant, said a little less well.
	var grade := RitualInput.grade("vires fluent")
	assert_str(grade["id"]).override_failure_message("a chant with one wrong letter graded as '%s'" % grade["id"]).is_equal("boundless")
	assert_float(grade["accuracy"]).override_failure_message("one wrong letter left the accuracy at %.2f, which is not under 1.0" % grade["accuracy"]).is_less(1.0)


func test_the_first_half_of_a_chant_grades_as_unfinished() -> void:
	var words: String = RitualInput.RITUALS["boundless"]["text"]
	var half := words.substr(0, words.length() / 2)
	var grade := RitualInput.grade(half)
	assert_bool(grade["unfinished"]) \
		.override_failure_message("the first half of '%s' ('%s') was not called unfinished (grade: %s)" % [words, half, str(grade)]) \
		.is_true()


func test_gibberish_grades_below_the_backfire_line() -> void:
	var grade := RitualInput.grade("qzxw jkvb")
	assert_float(grade["accuracy"]) \
		.override_failure_message("gibberish had accuracy %.2f, not under the backfire line %.2f" % [grade["accuracy"], RitualInput.BACKFIRE_BELOW]) \
		.is_less(RitualInput.BACKFIRE_BELOW)


func test_every_chant_grades_as_itself() -> void:
	var problems := PackedStringArray()
	for id: String in RitualInput.RITUALS:
		var words: String = RitualInput.RITUALS[id]["text"]
		var grade := RitualInput.grade(words)
		if grade["id"] != id:
			problems.append("%s ('%s') graded as '%s'" % [id, words, grade["id"]])
		elif grade["accuracy"] < 1.0 - 0.001:
			problems.append("%s said as written had accuracy %.2f" % [id, grade["accuracy"]])
	assert_array(problems).override_failure_message("%d of %d chants do not grade as themselves:\n  %s" % [problems.size(), RitualInput.RITUALS.size(), "\n  ".join(problems)]).is_empty()
