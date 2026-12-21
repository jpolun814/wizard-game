class_name MovePlanner
extends RefCounted

## The thinking half of an AI wizard's way (MoveDo does the going): which way it has worked
## out to a tile, the ways asked for and not yet taken up, the tiles it found no way to, and the
## thoughts of a way into what it has not seen. It asks the ground and its spells and never walks.
## It reads the wizard and the brain through `_go`, the MoveDo it serves.
## Split out of MoveDo as a pure move (issue #37): same state, same functions.

## tiles off it supposes the ground goes on again, past what it has seen: the farthest it can reach
## is tried first
const SUPPOSE := [44, 36, 28, 20]
const SUPPOSE_ROOM := Vector2i(8, 22)  # tiles it pictures behind it, and over its head
## Cap concurrent background searches so workers don't starve the main thread/physics.
const MAX_WORKERS := 2

static var _active_workers := 0

## the way in hand: one found, or one into what it has not seen
var in_hand: MovePlan
## tile -> {"plan", "from", "book"}: ways asked for and not yet taken up
var plans := {}
var plan_to := WorldNav.NONE
var plan_from := WorldNav.NONE
## the thought of a way into what it has not seen: {"from", "dir", "next"}
var over := {}
## [from, dir] -> its stamina when it found no such way
var no_over := {}
## tile -> [where it stood, its stamina, silences known] when no way was found
var no_way := {}

var _go: MoveDo
var _task_id := -1
var _task_plan: MovePlan
var _retired_tasks: Array[int] = []


func _init(owner: MoveDo) -> void:
	_go = owner


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_wait_all_tasks()


## Blocks only on teardown so the main thread never stalls mid-match waiting on a worker.
func _wait_all_tasks() -> void:
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
		_task_plan = null
		_active_workers = maxi(0, _active_workers - 1)
	for id: int in _retired_tasks:
		WorkerThreadPool.wait_for_task_completion(id)
		_active_workers = maxi(0, _active_workers - 1)
	_retired_tasks.clear()


## Marks any running plan cancelled and moves its task id aside without blocking the main thread.
func _cancel_task() -> void:
	if _task_id >= 0:
		if _task_plan != null:
			_task_plan.cancelled = true
		_retired_tasks.append(_task_id)
		_task_id = -1
		_task_plan = null


## Reaps completed retired tasks and polls the current task; returns true while current runs.
func _poll_task() -> bool:
	var kept_retired: Array[int] = []
	for id: int in _retired_tasks:
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_active_workers = maxi(0, _active_workers - 1)
		else:
			kept_retired.append(id)
	_retired_tasks = kept_retired
	if _task_id < 0:
		return false
	if WorkerThreadPool.is_task_completed(_task_id):
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
		_task_plan = null
		_active_workers = maxi(0, _active_workers - 1)
		return false
	return true


func _is_busy(plan: MovePlan) -> bool:
	if plan == null:
		return false
	if _task_plan == plan and _poll_task():
		return true
	return not plan.finished


## It has fallen: its thoughts go, and what it was thinking of is no longer wanted.
func fell() -> void:
	_cancel_task()
	in_hand = null
	plans.clear()
	over = {}


## The ground has changed: what had no way may have one.
func forget_failures() -> void:
	_cancel_task()
	plans.clear()
	no_way.clear()
	no_over.clear()


## Whether there is a way to a tile by its spells: "found", "none", or "thinking" (ask again: it
## goes on thinking in `tick_thought`).
func ask(to: Vector2i) -> String:
	if ask_before(to) or not _go.wizard.nav.has_ground():
		return "none"
	var here := MoveWorld.standing_on(_go)
	if here == WorldNav.NONE:
		return "thinking"
	var kept: Dictionary = plans.get(to, {})
	# (one thought from where it no longer stands is thought again: what was worked out is remembered,
	# so it is quick)
	if kept.is_empty() or kept["from"] != here:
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
	over = {}
	in_hand = kept["plan"]
	plan_to = to
	plan_from = kept["from"]


## Whether it can set out toward a side (-1 or 1) over what it cannot see the far side of: "found",
## "none", or "thinking". It supposes the ground goes on again
## somewhere past what it has seen (MoveMap.supposing), and looks for a way there by its spells, the
## farthest first, as a person throws themself as far as they can
## and looks for the landing on the way.
func ask_over(dir: int) -> String:
	if not _go.wizard.nav.has_ground():
		return "none"
	var here := MoveWorld.standing_on(_go)
	if here == WorldNav.NONE:
		return "thinking"
	if _go.wizard.stamina <= float(no_over.get([here, dir], -1.0)):
		return "none"
	if over.is_empty() or over["dir"] != dir or over["from"] != here:
		_cancel_task()
		over = {"from": here, "dir": dir, "next": 0}
		in_hand = null
	if in_hand == null:
		var kit := MoveWorld.kit(_go)
		var view: Rect2 = kit["knows_view"]
		var seen_map: Dictionary = kit["knows_seen"]
		var seen := func(tile: Vector2i) -> bool:
			var ft := MoveMap.feet(tile)
			var sq := Vector2i((ft / (Vector2(BrainExplore.SQUARE) * float(MoveMap.TILE))).floor())
			return view.has_point(ft) or seen_map.has(sq)
		while in_hand == null and int(over["next"]) < SUPPOSE.size():
			var there := Vector2i(here.x + dir * (int(SUPPOSE[over["next"]]) + 2), here.y)
			over["next"] = int(over["next"]) + 1
			if not seen.call(there):
				_begin_over(here, there, dir, seen)
		if in_hand == null:
			over = {}
			no_over[[here, dir]] = _go.wizard.stamina
			return "none"
	if _is_busy(in_hand) or not in_hand.found:
		if not _is_busy(in_hand):
			in_hand = null  # it found no way: the plan is dropped, and the thinking starts again
		return "thinking"
	return "found"


func _begin_over(from: Vector2i, to: Vector2i, dir: int, seen: Callable) -> void:
	_cancel_task()
	var ground := _go.wizard.nav.ground()
	var back := from.x - dir * SUPPOSE_ROOM.x
	var on := to.x + dir * SUPPOSE_ROOM.x
	var top := from.y - SUPPOSE_ROOM.y
	var box := Rect2i(mini(back, on), top, absi(on - back) + 1, ground.origin.y + ground.height - top)
	var with := MoveWorld.kit(_go)
	with.erase("knows_view")  # (all of what it supposes is there to be thought about)
	with.erase("knows_seen")
	plan_to = to
	plan_from = from
	in_hand = MovePlan.new(ground.supposing(box, seen, dir, to.x - dir * 2, from.y), from, to, with)


## Something new stands in the world: what was thought without it is thought again when next asked.
func forget_thoughts() -> void:
	_cancel_task()
	plans.clear()


func thinking() -> bool:
	return _thought() != null


## The way it is still working out, if any.
func _thought() -> MovePlan:
	if _poll_task():
		return _task_plan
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
			and was[2] == _go.brain.notice.known(&"silences").size())


func remember_no_way(to: Vector2i) -> void:
	var silences := _go.brain.notice.known(&"silences").size()
	no_way[to] = [MoveWorld.standing_on(_go), _go.wizard.stamina, silences]


func _begin_thought(from: Vector2i, to: Vector2i) -> void:
	_cancel_task()
	over = {}
	plan_to = to
	plan_from = from
	var there := MoveWorld.toward(_go, to, from)
	PerfTimer.begin(&"planner_ground")
	var seen := MoveWorld.ground_seen(_go, from, there)
	PerfTimer.end(&"planner_ground")
	in_hand = MovePlan.new(seen, from, there, MoveWorld.kit(_go))
	plans[to] = {"plan": in_hand, "from": from, "book": _go.wizard.ledger.version}


## A frame's thinking, and the forgetting.
func tick_thought(_delta: float) -> void:
	if _poll_task():
		return
	if not _go.brain.allow_slow or _active_workers >= MAX_WORKERS:
		return
	var plan := _thought()
	if plan != null and not _go.active():
		_active_workers += 1
		_task_plan = plan
		_task_id = WorkerThreadPool.add_task(plan.work.bind(1 << 40))


## Whether it has thought out a way to this tile and found one.
func has_thought(to: Vector2i) -> bool:
	var kept: Dictionary = plans.get(to, {})
	if kept.is_empty():
		return false
	var plan: MovePlan = kept["plan"]
	if _is_busy(plan) or not plan.found:
		return false
	var spent := 0.0
	for leg in plan.legs():
		spent += leg.spent
	# thought with other pages, or with more stamina than it has now
	if kept["book"] != _go.wizard.ledger.version or spent > _go.wizard.stamina:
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
