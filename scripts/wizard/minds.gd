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
## the server takes before it steps any body). `tests/scene/minds_test.gd` swaps two
## brains' places.

## The physics priority: before the default 0 of every wizard and spell.
const PRIORITY := -10


func _init() -> void:
	process_physics_priority = PRIORITY


func _physics_process(delta: float) -> void:
	var turn: Array[Wizard] = []
	for wizard: Wizard in get_tree().get_nodes_in_group("wizards"):
		if (wizard.brain == null or wizard.get_parent() != get_parent() or wizard.is_likeness()
				or (Net.server_drives and WizardNet.is_mine(wizard))):
			continue
		turn.append(wizard)
	for wizard in turn:
		wizard.eyes.follow(delta)
		WizardHand.mind_first(wizard, delta)
	for wizard in turn:
		WizardHand.mind_then(wizard, delta)
		wizard.minded = true
