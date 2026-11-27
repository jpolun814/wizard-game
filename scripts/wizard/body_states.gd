class_name BodyStates
extends RefCounted

## What each state does to the body that is in it, said once, whatever put it there (docs/handoff/24_spell_terms.md). So far how it moves:
##   pace   the share of its walking speed it keeps (more than 1 is faster)
##   fall   the fastest it falls, in pixels a second
##   jump   false where it cannot jump
##   air_jump  the share of a jump it has once more in the air, before it lands
##   proof  the kind of harm that does nothing to it (what lies in the way says its kind: see Perils)

const TABLE := {
	"slowed": {"pace": 0.5},
	"mired": {"pace": 0.4, "jump": false},
	"tangled": {"pace": 0.3, "jump": false},
	"hasted": {"pace": 1.6},
	"heavy": {"pace": 0.75, "proof": "heat"},
	"breathless": {"proof": "breath"},
	"drained": {"pace": 0.7},
	"featherlight": {"fall": 70.0},
	"skystep": {"air_jump": 0.9},
}


## How much of its pace a body in this state keeps.
static func pace(state: String) -> float:
	return TABLE[state].get("pace", 1.0)


## Whether a body in this state can jump.
static func jumps(state: String) -> bool:
	return TABLE[state].get("jump", true)


## The fastest a body in this state falls (as fast as it likes, when the state says nothing of it).
static func fall(state: String) -> float:
	return TABLE[state].get("fall", INF)
