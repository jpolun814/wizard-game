class_name MovePlanner
extends RefCounted

## The thinking half of an AI wizard's way (MoveDo does the going): which way it has worked
## out to a tile, the ways asked for and not yet taken up, and the tiles it found no way to.
## It asks the ground and its spells and never walks.
## It reads the wizard and the brain through `_go`, the MoveDo it serves.
## Split out of MoveDo as a pure move (issue #37): same state, same functions.

## the way in hand
var in_hand: MovePlan
## tile -> {"plan", "from", "book", "pace"}: ways asked for and not yet taken up
var plans := {}
var plan_to := WorldNav.NONE
var plan_from := WorldNav.NONE
## tile -> [where it stood, its stamina, silences known, its walking pace] when no way was found
var no_way := {}

var _go: MoveDo


func _init(owner: MoveDo) -> void:
	_go = owner


func _is_busy(plan: MovePlan) -> bool:
	return plan != null and not plan.finished


## It has fallen: its thoughts go, and what it was thinking of is no longer wanted.
func fell() -> void:
	in_hand = null
	plans.clear()


## The ground has changed: what had no way may have one.
func forget_failures() -> void:
	plans.clear()
	no_way.clear()


## Whether there is a way to a tile by its spells: "found", "none", or "thinking" (ask again: it
## goes on thinking in `tick_thought`).
func ask(to: Vector2i) -> String:
	# (nothing is drawn by a bear or a golem; that is no fault of the way, so it is not remembered)
	if (ask_before(to) or not _go.wizard.nav.has_ground() or WizardShow.shifted(_go.wizard)):
		return "none"
	var here := MoveWorld.standing_on(_go)
	if here == WorldNav.NONE:
		return "thinking"
	var kept: Dictionary = plans.get(to, {})
	# (one thought from where it no longer stands is thought again: what was worked out is remembered,
	# so it is quick)
	if kept.is_empty() or kept["from"] != here or _outpaced(kept):
		# one thing is thought of at a time: a thing asked while another is thought of is asked again
		if not thinking():
			_begin_thought(here, to)
		return "thinking"
	var plan: MovePlan = kept["plan"]
	if _is_busy(plan):
		return "thinking"
	if not plan.found:
		remember_no_way(to)
		plans.erase(to)
		return "none"
	_turn_to(to, kept)
	return "found"


## The way it has thought of to here becomes the one in hand (what `set_out` takes up, and what its
## seconds and price are asked of).
func _turn_to(to: Vector2i, kept: Dictionary) -> void:
	in_hand = kept["plan"]
	plan_to = to
	plan_from = kept["from"]


## Something new stands in the world: what was thought without it is thought again when next asked.
func forget_thoughts() -> void:
	plans.clear()


func thinking() -> bool:
	return _thought() != null


## The way it is still working out, if any.
func _thought() -> MovePlan:
	if in_hand != null and not in_hand.finished:
		return in_hand
	for kept: Dictionary in plans.values():
		if not (kept["plan"] as MovePlan).finished:
			return kept["plan"]
	return null


## It has thought of going there lately, and there is no way.
func ask_before(to: Vector2i) -> bool:
	if not no_way.has(to):
		return false
	var was: Array = no_way[to]
	# (a ring that has faded may have been what shut it)
	return (was[0] == MoveWorld.standing_on(_go) and _go.wizard.stamina <= float(was[1])
			and was[2] == _go.brain.notice.known(&"silences").size()
			and _go.brain.flat_out() <= float(was[3]) + 0.5)


func remember_no_way(to: Vector2i) -> void:
	var silences := _go.brain.notice.known(&"silences").size()
	no_way[to] = [MoveWorld.standing_on(_go), _go.wizard.stamina, silences, _go.brain.flat_out()]


func _begin_thought(from: Vector2i, to: Vector2i) -> void:
	plan_to = to
	plan_from = from
	var there := MoveWorld.toward(_go, to, from)
	PerfTimer.begin(&"planner_ground")
	var seen := MoveWorld.ground_seen(_go, from, there)
	PerfTimer.end(&"planner_ground")
	var kit := MoveWorld.kit(_go)
	in_hand = MovePlan.new(seen, from, there, kit)
	plans[to] = {"plan": in_hand, "from": from, "book": _go.wizard.ledger.version,
		"pace": kit["pace"]}


## Whether a way thought to its end was thought at a walk its body has lost since. (One still being
## thought of is left to finish, or a pace that comes and goes would never let it.)
func _outpaced(kept: Dictionary) -> bool:
	return (not _is_busy(kept["plan"]) and _go.wizard.stamina > 0.0
		and float(kept.get("pace", 0.0)) > _go.brain.flat_out() + 0.5)


## A frame's thinking, and the forgetting.
func tick_thought(_delta: float) -> void:
	if not _go.brain.allow_slow:
		return
	var plan := _thought()
	if plan != null and not _go.active():
		# (its share of what the match may think about in this tick)
		var grant := _go.brain.plan_budget.take(_go.brain, MoveDo.THOUGHT)
		if grant > 0.0:
			PerfTimer.begin(&"planner")
			plan.work(grant)
			PerfTimer.end(&"planner")


## Whether it has thought out a way to this tile and found one.
func has_thought(to: Vector2i) -> bool:
	var kept: Dictionary = plans.get(to, {})
	if kept.is_empty():
		return false
	var plan: MovePlan = kept["plan"]
	if _is_busy(plan) or not plan.found:
		return false
	# thought with other pages, or with more stamina than it has now where it could not wait for it
	if (kept["book"] != _go.wizard.ledger.version or _outpaced(kept)
			or not plan.can_be_paid(_go.wizard.stamina, _go.wizard.max_stamina)):
		plans.erase(to)
		return false
	_turn_to(to, kept)
	return true


## Whether the way it has found casts anything before it comes to a stair (else it is the way it is
## on already).
func by_spells() -> bool:
	if in_hand == null:
		return false
	var from := plan_from
	for leg in in_hand.legs():
		if not leg.casts.is_empty():
			return true
		if leg.kind != "fly" and _go.wizard.nav.ground().climbs(from, leg.to):
			return false
		from = leg.to
	return false
