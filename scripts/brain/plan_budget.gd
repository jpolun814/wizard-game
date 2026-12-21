class_name PlanBudget
extends RefCounted

## How much thinking about ways (MovePlan.work) the AI wizards of one match may do in one physics
## tick, all of them together. Each wizard used to have its
## own allowance, so a crowd of thinkers in a busy world (the jungle, with eight wizards) planned at
## once, and a slow tick was followed by catch-up ticks
## that planned again (docs/handoff/30_jungle_lag.md). One shared allowance caps a tick, and the
## wizards share it fairly: each asks for a share of what
## is left, and the share is the total split between the wizards who asked in the tick before, so no
## one is starved for long. Counted, not timed, so
## a match plays the same on a quick machine and a slow one. This is a cap on compute, not a weight
## on any decision: a plan is only ever slower.
## The method is a shared per-update iteration budget for the path queue of a crowd (Recast/Detour's
## dtPathQueue::update, see docs/handoff/30_jungle_lag.md).

# the whole match's thinking in one physics tick: half a single thinker's worth
# (MoveDo.THOUGHT = 60). One full wizard's worth (60) still let planner + goals_pages spike past
# 16 ms in a busy jungle (docs/handoff/30_jungle_lag.md); 30 caps a tick to at most one path
# search or half a plan.
const MATCH_TICK := 0.5 * MoveDo.THOUGHT

var _per_tick: float          # the total this budget gives in one physics tick
var _frame := -1              # the physics tick the figures below are for
var _asked: Dictionary = {}   # the wizards (by instance id) that asked this tick
var _asked_before := 1        # how many asked in the tick before: the divisor of a share (never 0)
var _left := 0.0              # what is still unspent this tick


## A budget of `per_tick` a physics tick. A wizard with no match (an AI tool, a single brain) has
## its
## own, of one wizard's worth.
func _init(per_tick: float = MoveDo.THOUGHT) -> void:
	_per_tick = per_tick


## What `who` may think about this physics tick, at most `want`: its share, or what is left if less.
## The caller spends that much and no more.
func take(who: Object, want: float) -> float:
	var tick := Engine.get_physics_frames()
	if tick != _frame:
		_frame = tick
		_asked_before = maxi(1, _asked.size())
		_asked.clear()
		_left = _per_tick
	_asked[who.get_instance_id()] = true
	var share := _per_tick / float(_asked_before)
	var granted := minf(want, minf(share, _left))
	_left -= granted
	return maxf(granted, 0.0)
