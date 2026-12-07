class_name SuiteTape
extends RefCounted
## Makes the input a test hands to a wizard's body. A wizard reads one `InputRecord` a physics tick; `wizard.tape_in` is the game's own way to give it
## a row of them in place of keys or thinking (the body takes them in order, one a tick). Keys and mouse events do not work headless, so every test that
## moves a body or draws a stroke does it through a tape. No game script is changed for this.


## `ticks` records, each asking for the same walk (-1 left, 1 right, 0 stand).
static func walk(direction: float, ticks: int) -> Array[InputRecord]:
	var tape: Array[InputRecord] = []
	for i in ticks:
		var record := InputRecord.new()
		record.walk = direction
		tape.append(record)
	return tape


## `ticks` records of standing still, with the jump key going down on the first one.
static func jump(ticks: int) -> Array[InputRecord]:
	var tape := walk(0.0, ticks)
	tape[0].jump = true
	return tape


## Hands the body this tape. It plays from the next physics tick; when it runs out the body goes back to its own keys (a person's, none are pressed headless).
static func give(wizard: Wizard, tape: Array[InputRecord]) -> void:
	wizard.tape_in = tape


## Types `words` into the chant box and says them, as a person does: Enter opens the box (what is typed in the same tick goes in after), a second Enter
## says what is in it. Two records, one tick each. `wizard.chant_box.took` says afterward whether the chant worked.
static func say(words: String) -> Array[InputRecord]:
	var open := InputRecord.new()
	open.enter = true
	open.typed = words
	var finish := InputRecord.new()
	finish.enter = true
	return [open, finish]
