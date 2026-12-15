extends GdUnitTestSuite
## Layer: spells (every ritual, a chant typed into the chant box, is said in a real scene).
## Here: each chant, typed out exactly as its data gives it, is said through the wizard's own chant box and takes (`chant_box.took`). The words go in as the
## tick's input (`SuiteTape.say`, through `wizard.tape_in`), the way a person's keys would. A failing line names the chant.
## Rules, not numbers: nothing pins how long a ritual lasts or what it grants.

const SETTLE_FRAMES := 90
const AFTER_SAYING_FRAMES := 10  # two ticks to open the box and say the words, and a few for what the chant does


func _chants_to_try() -> Array[String]:
	var ids: Array[String] = []
	for id: String in RitualInput.RITUALS:
		ids.append(id)
	ids.sort()
	return ids


## Says one chant in a room of its own and returns {"took": bool, "spoken": how many chants the box says it has said}.
func _say(id: String) -> Dictionary:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	var arena: Arena = host.current
	var wizard: Wizard = arena.player
	ArenaDebug.learn_every_page(arena)  # (every chant is known)
	SuiteTape.give(wizard, SuiteTape.say(RitualInput.RITUALS[id]["text"]))
	await SuiteRoom.frames(self, AFTER_SAYING_FRAMES)
	var result := {"took": wizard.chant_box.took, "spoken": wizard.chant_box.spoken}
	host.queue_free()
	await SuiteRoom.frames(self, 1)
	return result


func test_every_chant_said_as_written_takes() -> void:
	var problems := PackedStringArray()
	for id in _chants_to_try():
		print("PROGRESS saying %s" % id)  # (the runner kills a job whose log is silent for five minutes: a long loop must say where it is)
		var result: Dictionary = await _say(id)
		if result["spoken"] != 1:
			problems.append("%s: the box says %d chants were said, not one (the words '%s' were not taken as a chant)" % [id, result["spoken"], RitualInput.RITUALS[id]["text"]])
		elif not result["took"]:
			problems.append("%s: said as written ('%s'), it did not take" % [id, RitualInput.RITUALS[id]["text"]])
	assert_array(problems) \
		.override_failure_message("%d of %d chants did not take:\n  %s" % [problems.size(), RitualInput.RITUALS.size(), "\n  ".join(problems)]) \
		.is_empty()
