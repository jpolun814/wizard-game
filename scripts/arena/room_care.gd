class_name RoomCare
extends Node

## What the waiting room does for one wizard in it, on the machine that drives that wizard: its
## spells cost no stamina, and its wounds close by themselves a few seconds after a hit. It is a
## child of the wizard, so it goes when the wizard does.

const HEAL_PER_SECOND := 40.0
# seconds without a hit before health starts coming back, so damage can be seen
const HEAL_AFTER := 4.0

var _room: Lab
var _wizard: Wizard
var _since_hurt := HEAL_AFTER
var _owed := 0.0  # healing not yet a whole point


static func give(room: Lab, wizard: Wizard) -> void:
	var care := RoomCare.new()
	care._room = room
	care._wizard = wizard
	wizard.add_child(care)


func _ready() -> void:
	WizardStatus.grant_unlimited(_wizard, 1.0e9)
	_wizard.damaged.connect(func(_amount: int) -> void: _since_hurt = 0.0)


func _process(delta: float) -> void:
	_since_hurt += delta
	if not _room.heals_wounds or _since_hurt < HEAL_AFTER:
		return
	_owed += HEAL_PER_SECOND * delta
	if _owed >= 1.0 and not _wizard.dead:
		_wizard.heal(int(_owed))
		_owed -= int(_owed)
