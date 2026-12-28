class_name BodyStates
extends RefCounted

## What each state does to the body that is in it, said once, whatever put it there
## (docs/handoff/24_spell_terms.md). So far how it moves:
##   pace   the share of its walking speed it keeps (more than 1 is faster)
##   fall   the fastest it falls, in pixels a second
##   jump   false where it cannot jump
##   air_jump  the share of a jump it has once more in the air, before it lands
## proof the kind of harm that does nothing to it (what lies in the way says its kind: see Perils)
##   cast_lost  the share of what it could cast that is taken from it (1: it casts nothing)
## move_lost the share of its getting about that is taken from it, and so of its getting out of the
## way (less than 0: it is the quicker for it)
##   takes      how many times the harm it takes
##   shape      another body, whose pace is the figure of the spell that gives it (see `pace`)

const TABLE := {
	"slowed": {"pace": 0.5, "move_lost": 0.5},
	"mired": {"pace": 0.4, "jump": false, "move_lost": 0.75},
	"tangled": {"pace": 0.3, "jump": false, "move_lost": 0.85},
	"hasted": {"pace": 1.6, "move_lost": -0.6},
	"frozen": {"cast_lost": 1.0, "move_lost": 1.0},
	"unconscious": {"cast_lost": 1.0, "move_lost": 1.0},
	"dazed": {"cast_lost": 1.0, "move_lost": 0.5},
	"silenced": {"cast_lost": 1.0},
	"confused": {"cast_lost": 0.7, "move_lost": 0.3},
	"fleeing": {"cast_lost": 0.3, "move_lost": 0.3},
	"hexed": {"takes": 1.5},
	"wet": {},
	"doll": {},
	"oiled": {},
	"sturdy": {"pace": 0.75, "proof": "heat"},
	"bear": {"shape": true},
	"golem": {"shape": true},
	"bleeding": {"pace": 0.7, "cast_lost": 0.2, "move_lost": 0.3},
	"featherlight": {"fall": 70.0},
	"extra_jump": {"air_jump": 0.9},
}


# what changes the pace of a walk, in the table's order, which is the order it is multiplied in: a
# walk is replayed on a person's own machine (WizardPredict), and another order can differ in the
# last bit
static var _paced := TABLE.keys().filter(
	func(state: String) -> bool: return TABLE[state].has("pace") or TABLE[state].has("shape"))


## How fast a body walks, by one rule for the game and for what an AI reckons: `is_on` says whether
## the body is in a state of the table. With no stamina it is half as fast, unless it is a bear.
static func walking(has_stamina: bool, is_on: Callable) -> float:
	var speed := Wizard.SPEED if has_stamina or is_on.call("bear") else Wizard.SPEED * 0.5
	for state: String in _paced:
		if is_on.call(state):
			speed *= pace(state)
	return speed


## How much of its pace a body in this state keeps.
static func pace(state: String) -> float:
	match state:
		"bear":
			return WildShape.speed
		"golem":
			return GolemForm.speed
	return TABLE[state].get("pace", 1.0)


## Whether a body in this state can jump.
static func jumps(state: String) -> bool:
	return TABLE[state].get("jump", true)


## The fastest a body in this state falls (as fast as it likes, when the state says nothing of it).
static func fall(state: String) -> float:
	return TABLE[state].get("fall", INF)
