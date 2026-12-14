class_name CreatureBelief
extends RefCounted

## How tough an AI wizard thinks a creature is, from what a person sees of it: the number
## that floats up over it at each blow and the health bar that shrinks (the bar shows only
## once it is hurt). A blow that took `dealt` and left the bar at `bar` says the creature
## holds about `dealt / (1 - bar)` in all; that is kept for the kind, for the next of the
## kind it meets. Before it has seen any creature of a kind hurt, it takes it to be as
## tough as creatures usually are in recorded play (`creature_hp` in `BrainPriors`, from
## `tools/estimate_priors.py`). Nothing is read from `Mob.hp` beyond the bar's fullness
## (docs/handoff/28_server_bot_audit.md, R24 and R66).

var _brain: WizardBrain
var _wizard: Wizard
var _watched := {}   # creature instance id -> true when its blows are being counted
var _taken := {}     # creature instance id -> the blows' worth it has seen it take
var _kind_hp := {}   # kind -> what it takes a creature of the kind to be worth


func _init(owner: WizardBrain, body: Wizard) -> void:
	_brain = owner
	_wizard = body


## What a creature in its sight is thought to have left, in the same points as a blow.
func hp_of(mob: Mob) -> float:
	_see(mob)
	var whole: float = _kind_hp.get(mob.kind, BrainPriors.num("creature_hp"))
	return maxf(whole * _bar_of(mob), 1.0)


## How full the health bar over a creature is: what is drawn, which is 1.0 (not drawn)
## until it is hurt.
func _bar_of(mob: Mob) -> float:
	return clampf(float(mob.hp) / float(mob.max_hp), 0.0, 1.0)


func _see(mob: Mob) -> void:
	var id := mob.get_instance_id()
	if not _watched.has(id):
		_watched[id] = true
		if not mob.hurt.is_connected(_saw_hurt):
			mob.hurt.connect(_saw_hurt.bind(mob))
		if _watched.size() > 128:
			_watched.clear()
			_taken.clear()
			_watched[id] = true
	var bar: float = _bar_of(mob)
	if bar < 1.0 and bar > 0.0 and _taken.get(id, 0.0) > 0.0:
		_kind_hp[mob.kind] = float(_taken[id]) / (1.0 - bar)


func _saw_hurt(dealt: int, mob: Mob) -> void:
	if is_instance_valid(mob) and is_instance_valid(_wizard) and _wizard.eyes.sees_node(mob):
		var id := mob.get_instance_id()
		_taken[id] = float(_taken.get(id, 0.0)) + float(dealt)
