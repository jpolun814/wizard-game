extends GdUnitTestSuite
## Layer: scene (a real wizard on the test stage, run frame by frame; the game's own record of the sounds it asks for, `Sfx.recording`).
## Here: a jump, a punch and a chant said each ask for a sound. Header limit: this proves a cue was asked for, not how it sounds.

const SETTLE_FRAMES := 90


func _room() -> Arena:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, SETTLE_FRAMES)
	return host.current as Arena


func _asked_during(arena: Arena, tape: Array[InputRecord], frames: int) -> Array[String]:
	Sfx.heard.clear()
	Sfx.recording = true
	SuiteTape.give(arena.player, tape)
	await SuiteRoom.frames(self, frames)
	Sfx.recording = false
	return Sfx.heard.duplicate()


func test_a_jump_asks_for_a_sound() -> void:
	var arena := await _room()
	var heard := await _asked_during(arena, SuiteTape.jump(10), 30)
	assert_int(heard.size()).override_failure_message("a jump asked for no sound").is_greater(0)


func test_a_punch_asks_for_a_sound() -> void:
	var arena := await _room()
	var punch := SuiteTape.walk(0.0, 10)
	punch[0].punch = true
	var heard := await _asked_during(arena, punch, 30)
	assert_int(heard.size()).override_failure_message("a punch asked for no sound").is_greater(0)


func test_a_chant_said_asks_for_a_sound() -> void:
	var arena := await _room()
	ArenaDebug.learn_every_page(arena)
	var heard := await _asked_during(arena, SuiteTape.say(RitualInput.RITUALS["deep_breath"]["text"]), 20)
	assert_int(heard.size()).override_failure_message("a chant said asked for no sound").is_greater(0)
