class_name Minds
extends Node

## Every AI wizard of an arena takes its turn to think here, all of them before anything
## else moves in the physics tick (the process priority is lower than any wizard's or
## spell's). A brain used to think inside its own wizard's `_physics_process`, so the one
## earlier in the scene tree had already moved and cast when the next one looked: two
## brains in one tick saw two different worlds, by the accident of who stands first in the
## tree. Now each does its first half (its record taken, a stroke it let go of cast), then
## each decides, so every brain reads the same world whatever order they run in; the
## decision is written to its own `pad` and `pen` only, and the body acts on it afterwards
## (docs/handoff/28_server_bot_audit.md, C6; the same as a person's seat, whose records
## the server takes before it steps any body).

## The physics priority: before the default 0 of every wizard and spell.
const PRIORITY := -10
## At most this many AI wizards run _think_slowly / places.choose per physics tick (round-robin).
## At 16 AIs each thinks every ~266 ms (3.8 Hz), matching human choice-reaction speed while keeping
## per-tick AI cost O(1).
const SLOW_PER_TICK := 1

var _cursor := 0


func _init() -> void:
	process_physics_priority = PRIORITY


func _physics_process(delta: float) -> void:
	var turn := _thinkers()
	var granted := {}
	for wizard in _next_turns(turn):
		granted[wizard.get_instance_id()] = true
	if not turn.is_empty():
		_cursor = (_cursor + mini(SLOW_PER_TICK, turn.size())) % turn.size()
	for wizard in turn:
		wizard.eyes.follow(delta)
		WizardHand.mind_first(wizard, delta)
	for wizard in turn:
		wizard.brain.allow_slow = granted.has(wizard.get_instance_id())
		WizardHand.mind_then(wizard, delta)
		wizard.minded = true
	# every pen has moved: whose turn comes next begins now what it will ask for then, so that a
	# worker has the rest of the tick for it
	for wizard in _next_turns(_thinkers()):
		var brain := wizard.brain as WizardBrain  # (an AI tool may seat another kind)
		if brain != null:
			brain.trails.look_ahead(delta)


## The AI wizards of this arena who take turns to think, in the order of their turns.
func _thinkers() -> Array[Wizard]:
	var out: Array[Wizard] = []
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if (wizard.brain == null or wizard.get_parent() != get_parent() or wizard.is_likeness()
				or (Net.online() and not Net.is_host() and WizardNet.is_mine(wizard))):
			continue
		out.append(wizard)
	return out


## Who has the slow turn of the coming tick.
func _next_turns(turn: Array[Wizard]) -> Array[Wizard]:
	var out: Array[Wizard] = []
	for i in mini(SLOW_PER_TICK, turn.size()):
		out.append(turn[(_cursor + i) % turn.size()])
	return out
