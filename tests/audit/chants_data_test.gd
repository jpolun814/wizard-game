extends GdUnitTestSuite
## Layer: audit (a loop over every item of a kind: every chant in RitualInput.RITUALS, so one added later is covered the day it is added).
## Here: every chant's data is complete and says what a chant must say. Rules, not numbers: nothing pins a chant's length or what it grants.
## A failing line names the chant and says what is missing.


func test_there_are_chants() -> void:
	assert_int(RitualInput.RITUALS.size()).override_failure_message("RitualInput.RITUALS is empty").is_greater(0)


func test_every_chant_is_a_ritual_or_a_toggle() -> void:
	var problems := PackedStringArray()
	for id: String in RitualInput.RITUALS:
		var kind = RitualInput.RITUALS[id].get("kind", "")
		if kind != "ritual" and kind != "toggle":
			problems.append("%s: its kind is '%s', not 'ritual' or 'toggle'" % [id, kind])
	assert_array(problems).override_failure_message("%d chants have the wrong kind:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_chant_has_a_name() -> void:
	var problems := PackedStringArray()
	for id: String in RitualInput.RITUALS:
		var name_text: String = str(RitualInput.RITUALS[id].get("name", "")).strip_edges()
		if name_text == "":
			problems.append("%s: it has no name for the book" % id)
	assert_array(problems).override_failure_message("%d chants have no name:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_chant_is_written_in_lowercase_letters_and_spaces() -> void:
	# A chant is said as the words are typed: lowercase letters and single spaces, so the box can match it letter for letter.
	var problems := PackedStringArray()
	for id: String in RitualInput.RITUALS:
		var text: String = str(RitualInput.RITUALS[id].get("text", ""))
		if text.strip_edges() == "":
			problems.append("%s: its words are empty" % id)
			continue
		var regex := RegEx.new()
		regex.compile("^[a-z]+( [a-z]+)*$")
		if regex.search(text) == null:
			problems.append("%s: its words '%s' are not lowercase letters and spaces" % [id, text])
	assert_array(problems).override_failure_message("%d chants have words that cannot be typed as written:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_no_two_chants_share_their_words() -> void:
	# Two chants with the same words would be one chant: the box could not tell them apart.
	var seen := {}
	var problems := PackedStringArray()
	for id: String in RitualInput.RITUALS:
		var text: String = RitualInput.RITUALS[id].get("text", "")
		if seen.has(text):
			problems.append("%s and %s are both '%s'" % [seen[text], id, text])
		else:
			seen[text] = id
	assert_array(problems).override_failure_message("chants share their words:\n  %s" % "\n  ".join(problems)).is_empty()


func test_every_ritual_with_parts_lists_what_each_part_does() -> void:
	var problems := PackedStringArray()
	for id: String in RitualInput.RITUALS:
		var data: Dictionary = RitualInput.RITUALS[id]
		if not data.has("parts"):
			continue
		var parts = data["parts"]
		if not parts is Array or (parts as Array).is_empty():
			problems.append("%s: its 'parts' is not a list of parts" % id)
			continue
		for index in (parts as Array).size():
			var part = parts[index]
			if not part is Dictionary:
				problems.append("%s: part %d is not a dictionary" % [id, index])
			elif not (part as Dictionary).has("where") or not (part as Dictionary).has("does"):
				problems.append("%s: part %d has no 'where' or no 'does'" % [id, index])
	assert_array(problems).override_failure_message("%d chant parts are incomplete:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()
