class_name BrainChant
extends RefCounted

## The hands of an AI wizard on its chant box (`ChantBox`, the same a person's keys fill): it stops,
## presses Enter to open the box, types the words a letter at a time
## as a person does, and presses Enter to say them. What it types is graded as a person's is. A
## person with the box open cannot walk, jump or draw (the keys type
## letters), so it does none of them; when something comes at it, it presses Esc, as a person would,
## and the words are lost.

# seconds to come to a stop before the first letter of a chant (a person stops walking, then reaches
# for the box)
const STOPPING := 0.35
# seconds a letter takes to type, from the quick end of the people recorded to the slow
const TYPING_FASTEST := 0.08
# (1,493 letters: tools/measure_human.py, data/ai/human_limits.json); a skilled wizard types at the
# quick end
const TYPING_SLOWEST := 0.15

var last := ""    # the chant last opened
var typing := ""  # the chant it is typing, and will say when the brain's settle has run out
var age := 0.0  # seconds since the chant box was opened
var total := 1.0  # how long the typing is to take, the stop before it included
# chant id -> whether it took, for a chant just typed and said, until whoever asked for it looks
# (see type_then_say)
var said := {}
var asked := ""  # the chant type_then_say opened, whose outcome it is waiting for
# chant id -> seconds before it is tried again, after it was typed and came to nothing
var said_failed := {}

var brain: WizardBrain
var wizard: Wizard


var _opened := false  # the key that opens the box was pressed
var _sent := 0  # how many letters of the chant have been typed
var _awaiting := false  # the words were said, and the outcome of them is not yet looked at
var _heard := 0  # how many chants the box had said when the last was asked
func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Once a frame: a chant that came to nothing may be tried again after a while.
func tick(delta: float) -> void:
	for id in said_failed.keys():
		said_failed[id] -= delta
		if said_failed[id] <= 0.0:
			said_failed.erase(id)


## How long a person takes to type a chant: it stands where it is while it does.
func typing_time(id: String) -> float:
	return float(RitualInput.RITUALS[id]["text"].length()) * letter_time()


## True while the chant box is open and it is typing.
func is_typing() -> bool:
	return typing != ""


## It opens the chant box: it stops, and types the words.
func open(id: String) -> void:
	if wizard.lungs.holding():
		return  # no one chants with the breath held, under water least of all
	asked = ""
	typing = id
	last = id
	_opened = false
	_sent = 0
	_awaiting = false
	age = 0.0
	total = typing_time(id) + STOPPING
	brain.settle = total


## It shuts the chant box before the words are done (Esc: the words are lost).
func close() -> void:
	if _opened:
		wizard.pad.record.escape = true
	typing = ""
	_opened = false
	brain.settle = 0.0


## The chant box open: the wizard stands. When something comes at it, it closes the box.
func while_typing() -> void:
	WizardMotion.walk(wizard, 0.0)
	# it goes on unless what is coming at it would take more than the words are worth
	if brain.threat.still_hit(wizard.global_position, 0.0) > maxf(brain.self_model.chant_value(typing),
		0.0):
		close()


## Every tick: the keys of the chant it is typing go on the record, and when it has said one, it
## looks at what came of it. After the stop to reach for the box it presses
## Enter; once the box is open, each letter comes at the typing speed; after the last Enter says the
## words.
func type_tick(delta: float) -> void:
	var box := wizard.chant_box
	if _awaiting:
		_awaiting = false
		if box.spoken != _heard and asked == last:
			said[last] = box.took  # (the box said it this tick, and graded it as it grades a person's)
		return
	if typing == "":
		return
	age += delta
	if age < STOPPING:
		return
	var record := wizard.pad.record
	if not _opened:
		_opened = true
		_heard = box.spoken
		record.enter = true  # the key that opens the box
		return
	# the box would not open (no voice, a block of ice, the breath held): the chant came to nothing
	if not box.open:
		if asked == typing:
			said[typing] = false
		typing = ""
		_opened = false
		brain.settle = 0.0
		return
	var text: String = RitualInput.RITUALS[typing]["text"]
	var letters := mini(int((age - STOPPING) / maxf(letter_time(), 0.001)) + 1, text.length())
	if letters > _sent:
		record.typed += text.substr(_sent, letters - _sent)
		_sent = letters
	if _sent >= text.length() and age >= total:
		record.enter = true  # the key that says the words
		typing = ""
		_opened = false
		_awaiting = true
		brain.settle = 0.0


## How long one letter takes to type.
func letter_time() -> float:
	return lerpf(TYPING_SLOWEST, TYPING_FASTEST, brain.skill) * minf(brain.slow, 1.0)


## A chant asked for where it is needed (a gate, a lost rival): it types it first. True once it has
## been said; false while it is being typed, or
## when the last try at it came to nothing.
func type_then_say(id: String) -> bool:
	if said.has(id):
		var done: bool = said[id]
		said.erase(id)
		if not done:
			said_failed[id] = brain.reaction_time()
		return done
	if said_failed.get(id, 0.0) > 0.0 or not RitualInput.RITUALS.has(id):
		return false
	if typing == "" and wizard.is_on_floor() and not wizard.pen.active():
		open(id)
		asked = id if typing == id else ""
	return false
