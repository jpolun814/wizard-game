class_name InputRecord
extends RefCounted

## Everything one wizard is asked to do in one physics tick, whoever asks. A person's keys and mouse
## make one of these each tick (`PersonInput`); a brain fills the
## same one (`WizardBrain.think`); a server will receive them from the people at the other end. The
## wizard's body (`Pad`, the `Caster`, the chant box, the punch, the
## reading of a page) reads only this and never the keys, so one wizard plays the same from either
## hand, and a run of records played back plays the same match.
## Held things (`walk`, `climb`...) stay as they are until they are changed; edges (`jump`, `punch`,
## `read`, `enter`...) are true for the one tick they were pressed.

const BACKSPACE := "\b"  # in `typed`: the Backspace key, among the letters

var tick := 0                       # the physics frame this record is for
# set by the server that had no time left to walk it (NetInput.Queue): only the hand's part of it is
# done. These two are the server's own notes and are not sent.
var late := false
# a late record that no real time is left for (more came than time has passed): a button held in it
# counts nothing toward a charge
var beyond_time := false
# -1 to 1: how much of the wizard's walking pace it is asked for, left (negative) or right
var walk := 0.0
var fly := 0.0                      # -1 to 1 in a world of flight: -1 is up, 1 is down
var jump := false                   # the jump key went down this tick (an edge)
# how much of a full jump is wanted: a person's is all of it, a brain may hop
var jump_strength := 1.0
# the jump key came up this tick (an edge): a jump let go of early is a short one
var jump_released := false
var down := false                   # S is held (it takes a vine down)
var drop := false                   # S is held on the ground, to go down through a wooden platform
var dive := false                   # S is held in deep water
var climb := false                  # W is held: take hold of a vine and go up it
var let_go := false                 # hop off the vine
var punch := false                  # the punch key went down this tick (an edge)
# Tab went down this tick (an edge): read the page under the wizard
var read := false
# the mouse buttons held at the end of the tick, as SpellData bits (left, right, middle); the wild
# shapes' claw, slam and smash are these too
var buttons := 0
# the hands were taken down (see `hands_down`): no button on this record is one that was let go, and
# a stroke being drawn is put out, not read
var hands_taken := false
# every cursor position since the last tick at which a button was down, in the world, in the order
# they were sampled (the last of a stroke is in the tick its buttons are let go)
var cursor := PackedVector2Array()
# the keys typed into the chant box this tick, in order (BACKSPACE among them)
var typed := ""
# Enter went down this tick (an edge): opens the chant box, or says what is in it
var enter := false
# Esc went down this tick (an edge): shuts the chant box and its words are lost
var escape := false
var watch_next := false             # a wizard that has fallen asks to watch the next one (an edge)
# where a double click landed this tick: a Stone Wall there comes down, a flare goes out
var tapped := PackedVector2Array()
var decoy := 0.0                    # -1 to 1: the way a shadow cast by this wizard is walked


## Nothing of the body's or the hand's is asked of this tick: the keys that were held while a typing
## box or the pause menu had the person's attention are not sent as a walk the server would take and
## this machine would not.
func hands_down() -> void:
	hands_taken = true
	walk = 0.0
	fly = 0.0
	climb = false
	jump = false
	jump_released = false
	down = false
	drop = false
	dive = false
	let_go = false
	punch = false
	read = false
	buttons = 0
	cursor = PackedVector2Array()
	tapped = PackedVector2Array()


## The same record, copied.
func duplicate() -> InputRecord:
	var copy := InputRecord.new()
	copy.tick = tick
	copy.walk = walk
	copy.fly = fly
	copy.jump = jump
	copy.jump_strength = jump_strength
	copy.jump_released = jump_released
	copy.down = down
	copy.drop = drop
	copy.dive = dive
	copy.climb = climb
	copy.let_go = let_go
	copy.punch = punch
	copy.read = read
	copy.buttons = buttons
	copy.hands_taken = hands_taken
	copy.cursor = cursor.duplicate()
	copy.typed = typed
	copy.enter = enter
	copy.escape = escape
	copy.watch_next = watch_next
	copy.tapped = tapped
	copy.decoy = decoy
	return copy


## What a tick has used up: the edges, the clicks, what was typed and what was drawn are gone, the
## held keys stay (a hand that goes on holding what it held asks for it again).
func clear_edges() -> void:
	jump = false
	jump_released = false
	jump_strength = 1.0
	drop = false
	punch = false
	read = false
	buttons = 0
	hands_taken = false
	enter = false
	escape = false
	watch_next = false
	tapped = PackedVector2Array()
	typed = ""
	cursor = PackedVector2Array()


## The record as plain data, for a log or a message (and `from_data` is the way back).
func to_data() -> Dictionary:
	return {"tick": tick, "walk": walk, "fly": fly, "jump": jump, "jump_strength": jump_strength,
		"jump_released": jump_released, "down": down, "drop": drop,
		"dive": dive, "climb": climb, "let_go": let_go, "punch": punch, "read": read, "buttons": buttons,
		"hands_taken": hands_taken,
			"cursor": cursor, "typed": typed, "enter": enter,
		"escape": escape, "watch_next": watch_next, "tapped": tapped, "decoy": decoy}


static func from_data(data: Dictionary) -> InputRecord:
	var rec := InputRecord.new()
	rec.tick = int(data.get("tick", 0))
	rec.walk = float(data.get("walk", 0.0))
	rec.fly = float(data.get("fly", 0.0))
	rec.jump = bool(data.get("jump", false))
	rec.jump_strength = float(data.get("jump_strength", 1.0))
	rec.jump_released = bool(data.get("jump_released", false))
	rec.down = bool(data.get("down", false))
	rec.drop = bool(data.get("drop", false))
	rec.dive = bool(data.get("dive", false))
	rec.climb = bool(data.get("climb", false))
	rec.let_go = bool(data.get("let_go", false))
	rec.punch = bool(data.get("punch", false))
	rec.read = bool(data.get("read", false))
	rec.buttons = int(data.get("buttons", 0))
	rec.hands_taken = bool(data.get("hands_taken", false))
	rec.cursor = data.get("cursor", PackedVector2Array())
	rec.typed = String(data.get("typed", ""))
	rec.enter = bool(data.get("enter", false))
	rec.escape = bool(data.get("escape", false))
	rec.watch_next = bool(data.get("watch_next", false))
	rec.tapped = data.get("tapped", PackedVector2Array())
	rec.decoy = float(data.get("decoy", 0.0))
	return rec


## Whether two records ask for the same thing in the same tick.
func same_as(other: InputRecord) -> bool:
	return to_data() == other.to_data()


## A short word for what is asked, for a report of where two runs parted.
func describe() -> String:
	var words := PackedStringArray()
	for key: String in to_data():
		var value: Variant = to_data()[key]
		if key != "tick" and key != "jump_strength" and value != type_convert(0,
			typeof(value)) and not (value is PackedVector2Array
			and value.is_empty()) and not (value is String and value == ""):
			words.append("%s=%s" % [key, value])
	return "tick %d: %s" % [tick, " ".join(words) if not words.is_empty() else "nothing"]
