extends GdUnitTestSuite
## Layer: spells (what a chant DOES: said well it grants what its data says; said badly it backfires on the speaker and grants nothing).
## Here, for the three chants that grant a thing a person can check: "haste" (the wizard is hasted, shown on its bubbles, and haste_time rises),
## "boundless" (infinite_time rises), "double_jump" (air_jump_time rises). Each is said as written, through the wizard's own chant box.
## Then each is said garbled (every other letter changed): the grade must fall under RitualInput.BACKFIRE_BELOW (checked first, so the test cannot
## pass by accident), the speaker's maximum stamina must drop (a backfire is 15 damage, Rituals.said), and the grant must not happen.
## The chapter's example of "one letter wrong" is NOT used for the bad case: one wrong letter grades above the backfire line and still takes.
## A failing line names the chant.

const SETTLE_FRAMES := 90
const AFTER_SAYING_FRAMES := 10
const GRANTS := ["haste", "boundless", "double_jump"]


## Every other letter changed, so the words are plainly wrong and grade under the backfire line.
func _garbled(text: String) -> String:
	var out := ""
	var letter := 0
	for i in text.length():
		var ch := text[i]
		if ch.to_lower() >= "a" and ch.to_lower() <= "z":
			if letter % 2 == 1:
				ch = "z"
			letter += 1
		out += ch
	return out


## Says the words in a room of its own and returns what the wizard shows afterwards.
func _say(id: String, words: String) -> Dictionary:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	var wizard: Wizard = arena.player
	ArenaDebug.learn_every_page(arena)
	wizard.infinite_time = 0.0
	wizard.stamina = wizard.max_stamina
	var max_before := wizard.max_stamina
	SuiteTape.give(wizard, SuiteTape.say(words))
	await SuiteRoom.frames(self, AFTER_SAYING_FRAMES)
	var result := {
		"took": wizard.chant_box.took,
		"hasted": wizard.bubbles.states().has("hasted"),
		"haste_time": wizard.haste_time,
		"infinite_time": wizard.infinite_time,
		"air_jump_time": wizard.air_jump_time,
		"max_lost": max_before - wizard.max_stamina,
	}
	host.queue_free()
	await SuiteRoom.frames(self, 1)
	return result


func test_a_chant_said_well_grants_what_it_says_and_said_badly_backfires() -> void:
	var problems := PackedStringArray()
	for id in GRANTS:
		print("PROGRESS chant %s" % id)  # (the runner kills a silent job after five minutes)
		var text: String = RitualInput.RITUALS[id]["text"]
		var garbled := _garbled(text)
		if RitualInput.accuracy(garbled, text) >= RitualInput.BACKFIRE_BELOW:
			problems.append("%s: the garbled words grade at %.2f, not under the backfire line %.2f, so a bad chant cannot be judged" % [id, RitualInput.accuracy(garbled, text), RitualInput.BACKFIRE_BELOW])
			continue
		var good: Dictionary = await _say(id, text)
		if not good["took"]:
			problems.append("%s: said as written ('%s'), it did not take" % [id, text])
		elif id == "haste" and (not good["hasted"] or good["haste_time"] <= 0.0):
			problems.append("haste: said as written, the wizard is not hasted (haste_time %.1f, the bubbles show no 'hasted')" % good["haste_time"])
		elif id == "boundless" and good["infinite_time"] <= 0.0:
			problems.append("boundless: said as written, infinite_time did not rise (%.1f)" % good["infinite_time"])
		elif id == "double_jump" and good["air_jump_time"] <= 0.0:
			problems.append("double_jump: said as written, air_jump_time did not rise (%.1f)" % good["air_jump_time"])
		var bad: Dictionary = await _say(id, garbled)
		if bad["max_lost"] <= 0:
			problems.append("%s: said garbled ('%s'), it did not backfire (maximum stamina did not drop)" % [id, garbled])
		if bad["haste_time"] > 0.0 or bad["infinite_time"] > 0.0 or bad["air_jump_time"] > 0.0 or bad["hasted"]:
			problems.append("%s: said garbled, it still granted what it grants when said well" % id)
	assert_array(problems) \
		.override_failure_message("%d chants did not do what they should:\n  %s" % [problems.size(), "\n  ".join(problems)]) \
		.is_empty()
