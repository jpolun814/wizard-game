class_name ChantBox
extends RefCounted

## The box a wizard types a chant into, whoever types: a person (their keys come through
## `PersonInput` as the record's `typed`, `enter` and `escape`) or a brain (it
## types the words a letter at a time, as a person does, and presses Enter). It is the one place a
## chant is opened, heard, graded and said, so a chant said by an AI is
## the one a person says: it can come out well, garbled, or stopped short, and a record played back
## says the same words. The screen's box (`RitualInput`) only shows
## this one, for the person at this machine. Reached as `wizard.chant_box`.

var wizard: Wizard
# the box is open: keys type letters into it, and the body does not walk, jump or draw
var open := false
var text := ""     # what has been typed so far
# how many chants have been said (a brain looks at this to learn that the one it typed has been)
var spoken := 0
# whether the last chant said took (it was a chant the wizard knows, said well enough, and could be
# spoken)
var took := false


func _init(owner_wizard: Wizard) -> void:
	wizard = owner_wizard


## Whether the box can be opened now: not in a block of ice, not with the voice gone, not with the
## breath held.
func can_open() -> bool:
	return (not (wizard.dead or wizard.fainted or wizard.is_frozen() or WizardStatus.is_muted(wizard)
			or wizard.lungs.holding()))


## What a tick's record does to the box. The keys typed go in first when the box is open; Esc shuts
## it and the words are lost; Enter says what is in it, or on an empty
## box shuts it. With the box shut, Enter opens it (and what is typed in the same tick goes in
## after).
func apply(record: InputRecord) -> void:
	if open and not can_open():
		cancel()  # (a faint, a block of ice, a lost voice: the words are lost)
	if open:
		_type(record.typed)
		if record.escape:
			cancel()
		elif record.enter:
			_say()
	elif record.enter and can_open():
		open = true
		text = ""
		_type(record.typed)


## The words are lost and the box is shut.
func cancel() -> void:
	open = false
	text = ""


func _type(keys: String) -> void:
	for letter in keys:
		if letter == InputRecord.BACKSPACE:
			text = text.substr(0, text.length() - 1)
		else:
			text += letter


## Enter on the words: they are graded against the chants as a person's are, and whoever said them
## is given what they said.
func _say() -> void:
	var words := text
	cancel()
	if words.strip_edges().is_empty():
		return  # Enter on an empty box just closes it
	if Net.server_drives and not Net.is_host():
		return  # the server says this chant, from the same record (see WizardPredict)
	var arena := wizard.get_parent() as Arena
	assert(arena != null, "a chant is said in an arena")
	var graded := RitualInput.grade(words)
	took = arena.rituals.said(wizard, graded["id"], graded["accuracy"], graded["unfinished"])
	spoken += 1
