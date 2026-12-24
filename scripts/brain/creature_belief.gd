class_name CreatureBelief
extends RefCounted

## How tough an AI wizard thinks a creature is, from what a person sees of it: the number
## that floats up over it at each blow and the health bar that shrinks (the bar shows only
## once it is hurt). A blow that took `dealt` and moved the bar by a share of its length says
## the creature holds about `dealt / share` in all, however hurt it was before; that is kept
## for the kind, for the next of the kind it meets. Before it has seen any creature of a kind
## hurt, it takes it to be as tough as creatures usually are in recorded play (`creature_hp` in
## `BrainPriors`, from `tools/estimate_priors.py`). Nothing is read from `Mob.hp` beyond the
## bar's fullness (docs/handoff/28_server_bot_audit.md, R24 and R66).

var _brain: WizardBrain
var _wizard: Wizard
var _watched := {}   # creature instance id -> true when its blows are being counted
# creature instance id -> how full its bar was when last seen, if no blow has gone unseen since
var _bar := {}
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
			_bar.clear()
			_watched[id] = true
	_bar[id] = _bar_of(mob)


func _saw_hurt(dealt: int, mob: Mob) -> void:
	if not is_instance_valid(mob) or not is_instance_valid(_wizard):
		return
	var id := mob.get_instance_id()
	if not _wizard.eyes.sees_node(mob):
		_bar.erase(id)  # (what the bar lost out of its sight is no part of the next blow it sees)
		return
	var bar := _bar_of(mob)
	var moved: float = float(_bar.get(id, bar)) - bar
	_bar[id] = bar
	if bar > 0.0 and moved > 0.0:  # (a last blow may have taken more than there was)
		_kind_hp[mob.kind] = float(dealt) / moved
