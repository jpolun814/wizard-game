class_name MoveDo
extends RefCounted

## An AI wizard getting somewhere by a way it has worked out (MovePlan): it walks the legs on foot,
## stands where a spell is to be cast, draws the stroke, leans when it should, and
## sees whether it came down where it meant to. When it did not, it thinks again from where it is.
## Nothing here knows one spell from another: a stroke is made from the spell's own
## picture and how it is aimed (docs/handoff/23_movement_planning.md, section 2D).

# the most one wizard may think in a physics tick (MovePlan.work); what it gets is its share of the
# match's PlanBudget
const THOUGHT := 60
const ON_THE_SPOT := 5.0       # pixels
const STILL_FOR := 0.12
# a stroke meant to carry it as far as it can is drawn a little longer than it need be
const FULL_STROKE := 1.12
const EDGE := 14.0
# pixels: the foot of a face is rounded, and a body against it may stand no nearer to the middle of
# the tile than this
const AT_A_FACE := 28.0
const OUT_EVERY := 20          # frames between two thoughts of a way out
const LEAST_LAID := 210.0
const HOP_ON := 0.45
const LAID_FOR := 0.4          # seconds it gives a floor to be there
const SCREEN_EDGE := 10.0
const GOES_BY := ["carry", "drive", "throw", "lift", "climb", "floor", "solid", "touch"]
const CHANT := "chant:"
# tiles off it supposes the ground goes on again, past what it has seen: the farthest it can reach
# is tried first
const SUPPOSE := [44, 36, 28, 20]
const SUPPOSE_ROOM := Vector2i(8, 22)  # tiles it pictures behind it, and over its head
# tiles round a way that are looked over for solid things standing there
const AROUND := Vector2i(10, 12)
# how much bigger than its picture it draws a vine, to grow it taller than a wall
const VINE_SCALE := 2.4
# pixels higher it climbs for each pixel its way up stands off from where it meant it to
const HIGHER_WHEN_SHORT := 3.0
const WAY_OUT := 24            # columns it looks for the edge of what harms it

## A chant that does something to the body, as the planning reads a spell: what it does is in its
## data, as a spell's is.


var brain: WizardBrain
var wizard: Wizard
var goal := WorldNav.NONE
var braving := false           # it goes through something that harms it, and has reckoned the price
var chasing := false           # it goes after a rival it is fighting
var fleeing := false           # it gets away from one
var desperate := false         # it is getting out of harm it is in already: nothing is too dear
var last_miss := ""            # why it last thought again, for the logs
var told := false              # it says what it does, for a person looking into it
# casts that took it somewhere other than it reckoned (PlanWays.cast_key): remembered for as long as
# it lives, and past a fall
var failed := {}
# how near the end of the leg in hand it has come, and when in it (see _stalled)
var _nearest := INF
var _neared := 0.0
# the longest it went on in the stage in hand without coming nearer and then did (for the record)
var _stall := 0.0
var _plan: MovePlan           # the way in hand: one found, or one into what it has not seen
# tile -> {"plan", "from"}: ways asked for and not yet taken up, so one asked of elsewhere does not
# throw another away
var _plans := {}
var _plan_to := WorldNav.NONE
# tile -> [where it stood, its stamina] when it found no way there: it is not thought about again
# from there with no more
var _no_way := {}
var _legs: Array[PlanLeg] = []
var _at := 0
var _from := WorldNav.NONE     # the tile the leg in hand began on
var _stage := ""               # "", "walk", "settle", "cast", "go"
# seconds into the leg's flight (since its spell went off, where it begins with one)
var _t := 0.0
var _waited := 0.0
var _still := 0.0
var _casts := 0                # how many of the leg's casts are done
var _made := 0                 # the wizard's count of casts when the stroke in hand was begun
var _left := false             # it has left the ground in this leg
var _from_y := 0.0
var _climbed := false
var _hops := 0
var _next_out := 0
# where a way out came to nothing: it is not tried again from there
var _out_failed_at := WorldNav.NONE
# the way out being thought of, a little each frame (see get_out), and where it starts and is for
var _out_plan: MovePlan = null
var _out_from := WorldNav.NONE
var _out_to := WorldNav.NONE
var _hopped := false
var _hung := 0.0
var _climb_y := 0.0
var _laid_to := 0.0            # how far the floor it is laying goes so far
var _bears := 0.0              # below this much maximum stamina it gives up what it is braving
var _missed := false
# tile a leg goes to -> {step -> times it has given that step of it up}
var _given_up := {}
var _stage_for := 0.0           # seconds the stage of the leg it is on has lasted
# the thought of a way into what it has not seen: {"from", "dir", "next" (of SUPPOSE)}
var _over := {}
var _no_over := {}              # [from, dir] -> its stamina when it found no such way
# the side (-1 or 1) the way it is on goes into what it had not seen, or 0
var _leaping := 0
# strokes of its ways since it last stood where it meant to: {"key" (PlanWays.cast_key)}
var _tried: Array[Dictionary] = []


var _plan_from := WorldNav.NONE


var _lean_from := -1


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body
	# (its own death ends its way: it is connected here, so that `_fell` need not be public)
	body.died.connect(_fell)


# --- thinking
# --------------------------------------------------------------------------------------------------

## Whether there is a way to a tile by its spells: "found", "none", or "thinking" (ask again: it
## goes on thinking in `tick_thought`).
func ask(to: Vector2i) -> String:
	if ask_before(to) or not wizard.nav.has_ground():
		return "none"
	var here := MoveWorld.standing_on(self)
	if here == WorldNav.NONE:
		return "thinking"
	var kept: Dictionary = _plans.get(to, {})
	# (one thought from where it no longer stands is thought again: what was worked out is remembered,
	# so it is quick)
	if kept.is_empty() or kept["from"] != here:
		# one thing is thought of at a time: a thing asked while another is thought of is asked again
		if not thinking():
			_begin_thought(here, to)
		return "thinking"
	var plan: MovePlan = kept["plan"]
	if not plan.finished:
		return "thinking"
	if not plan.found:
		_remember_no_way(to)
		_plans.erase(to)
		return "none"
	_turn_to(to, kept)
	return "found"


## The way it has thought of to here becomes the one in hand (what `set_out` takes up, and what its
## seconds and price are asked of).
func _turn_to(to: Vector2i, kept: Dictionary) -> void:
	_over = {}
	_plan = kept["plan"]
	_plan_to = to
	_plan_from = kept["from"]


## Whether it can set out toward a side (-1 or 1) over what it cannot see the far side of: "found",
## "none", or "thinking". It supposes the ground goes on again
## somewhere past what it has seen (MoveMap.supposing), and looks for a way there by its spells, the
## farthest first, as a person throws themself as far as they can
## and looks for the landing on the way.
func ask_over(dir: int) -> String:
	if not wizard.nav.has_ground():
		return "none"
	var here := MoveWorld.standing_on(self)
	if here == WorldNav.NONE:
		return "thinking"
	if wizard.stamina <= float(_no_over.get([here, dir], -1.0)):
		return "none"
	if _over.is_empty() or _over["dir"] != dir or _over["from"] != here:
		_over = {"from": here, "dir": dir, "next": 0}
		_plan = null
	if _plan == null:
		var seen: Callable = MoveWorld.kit(self)["knows"]
		while _plan == null and int(_over["next"]) < SUPPOSE.size():
			var there := Vector2i(here.x + dir * (int(SUPPOSE[_over["next"]]) + 2), here.y)
			_over["next"] = int(_over["next"]) + 1
			if not seen.call(there):
				_begin_over(here, there, dir, seen)
		if _plan == null:
			_over = {}
			_no_over[[here, dir]] = wizard.stamina
			return "none"
	if not _plan.finished or not _plan.found:
		if _plan.finished:
			_plan = null  # it found no way: the plan is dropped, and the thinking starts again
		return "thinking"
	return "found"


func _begin_over(from: Vector2i, to: Vector2i, dir: int, seen: Callable) -> void:
	var ground := wizard.nav.ground()
	var back := from.x - dir * SUPPOSE_ROOM.x
	var on := to.x + dir * SUPPOSE_ROOM.x
	var top := from.y - SUPPOSE_ROOM.y
	var box := Rect2i(mini(back, on), top, absi(on - back) + 1, ground.origin.y + ground.height - top)
	var with := MoveWorld.kit(self)
	with.erase("knows")  # (all of what it supposes is there to be thought about)
	_plan_to = to
	_plan_from = from
	_plan = MovePlan.new(ground.supposing(box, seen, dir, to.x - dir * 2, from.y), from, to, with)


## It has fallen: what it drew on its way lately had a part in it, and is not trusted again.
func _fell() -> void:
	_distrust_lately()
	_plan = null
	_plans.clear()
	_over = {}
	stop()


func _distrust_lately() -> void:
	# every stroke since it last stood where it meant to had a part in it
	for one: Dictionary in _tried:
		failed[one["key"]] = true
	_tried.clear()


## Something new stands in the world: what was thought without it is thought again when next asked.
func forget_thoughts() -> void:
	_plans.clear()




func thinking() -> bool:
	return _thought() != null


## The way it is still working out, if any.
func _thought() -> MovePlan:
	if _plan != null and not _plan.finished:
		return _plan
	for kept: Dictionary in _plans.values():
		if not (kept["plan"] as MovePlan).finished:
			return kept["plan"]
	return null


## It has thought of going there lately, and there is no way.
func ask_before(to: Vector2i) -> bool:
	if not _no_way.has(to):
		return false
	var was: Array = _no_way[to]
	# (a ring that has faded may have been what shut it)
	return (was[0] == MoveWorld.standing_on(self) and wizard.stamina <= float(was[1])
			and was[2] == brain.notice.known(&"silences").size())


func _remember_no_way(to: Vector2i) -> void:
	_no_way[to] = [MoveWorld.standing_on(self), wizard.stamina, brain.notice.known(&"silences").size()]


## The ground has changed: what had no way may have one.
func forget_failures() -> void:
	_plans.clear()
	_no_way.clear()
	_no_over.clear()
	_given_up.clear()
	_out_failed_at = WorldNav.NONE
	_out_plan = null


func _begin_thought(from: Vector2i, to: Vector2i) -> void:
	_over = {}
	_plan_to = to
	_plan_from = from
	var there := MoveWorld.toward(self, to, from)
	PerfTimer.begin(&"planner_ground")
	var seen := MoveWorld.ground_seen(self, from, there)
	PerfTimer.end(&"planner_ground")
	_plan = MovePlan.new(seen, from, there, MoveWorld.kit(self))
	_plans[to] = {"plan": _plan, "from": from, "book": wizard.ledger.version}


## A frame's thinking, and the forgetting.
func tick_thought(_delta: float) -> void:
	var plan := _thought()
	if plan != null and not active():
		# (its share of what the match may think about in this tick)
		var grant := brain.plan_budget.take(brain, THOUGHT)
		if grant > 0.0:
			PerfTimer.begin(&"planner")
			plan.work(grant)
			PerfTimer.end(&"planner")


## The legs of the way it is on, for the sums of what the way costs (see MoveQueries).
## The legs of the way it has yet to walk, from the one it is on (see MoveQueries.crossed_by).
func way_ahead() -> Array[PlanLeg]:
	return _legs.slice(_at)


func way_legs() -> Array[PlanLeg]:
	return _legs if _plan == null else _plan.legs()





## Stood still, it types the words.
func _say_it(leg: PlanLeg) -> float:
	var id := (leg.casts[0]["spell"] as Spell).spell_name.trim_prefix(CHANT)
	if brain.chant.type_then_say(id):
		return _done(leg)
	if not brain.chant.is_typing() and _over_wait("cast", 0.0, _waited):
		return _miss("the words did not come")
	return 0.0




## It is in what harms it: it thinks of the quickest way out of it, whatever that costs, and takes
## it. True when it has set out, or is still thinking of
## the way (the search goes on over the frames that follow, a little each frame, like any other
## thought: one frame never holds the whole of it).
func get_out() -> bool:
	if _out_plan == null:
		var here := MoveWorld.standing_on(self)
		if (here == WorldNav.NONE or Engine.get_physics_frames() < _next_out or here == _out_failed_at
				or not MoveQueries.harms(brain, here)):
			return false
		_next_out = Engine.get_physics_frames() + OUT_EVERY
		var best := WorldNav.NONE
		for side: int in [-1, 1]:
			var there := MoveWorld.safe_beside(self, here, side, WAY_OUT)
			if (there != WorldNav.NONE
					and (best == WorldNav.NONE or absi(there.x - here.x) < absi(best.x - here.x))):
				best = there
		if best == WorldNav.NONE:
			return false
		_no_way.erase(best)
		desperate = true
		_out_plan = MovePlan.new(MoveWorld.ground_seen(self, here, best), here, best,
			MoveWorld.kit(self))  # (over the ground it has seen, as every way is)
		desperate = false
		_out_from = here
		_out_to = best
	elif MoveWorld.standing_on(self) != _out_from or not MoveQueries.harms(brain, _out_from):
		# it is out of what harms it, or has moved on: the way out it was thinking of is no longer wanted
		_out_plan = null
		return false
	desperate = true
	# (a way out is thought of from the same shared budget as the rest)
	var grant := brain.plan_budget.take(brain, THOUGHT)
	if grant > 0.0:
		PerfTimer.begin(&"planner")
		_out_plan.work(grant)
		PerfTimer.end(&"planner")
	desperate = false
	if not _out_plan.finished:
		return true
	var plan := _out_plan
	var here := _out_from
	var best := _out_to
	_out_plan = null
	if not plan.found:
		return false
	_plan_from = here
	_plan_to = best
	goal = best
	_plan = plan
	desperate = true
	_take_up(plan)
	desperate = active()
	return active()


## Whether the way it has found casts anything before it comes to a stair (else it is the way it is
## on already).
func by_spells() -> bool:
	if _plan == null:
		return false
	var from := _plan_from
	for leg in _plan.legs():
		if not leg.casts.is_empty():
			return true
		if leg.kind != "fly" and wizard.nav.ground().climbs(from, leg.to):
			return false
		from = leg.to
	return false


# --- going
# --------------------------------------------------------------------------------------------------

func active() -> bool:
	return _at < _legs.size()


## It is in the middle of a leg that cannot be dropped: in the air, or drawing.
func committed() -> bool:
	return active() and (_stage in ["cast", "go", "mount"] or _hanging_on())


## Between two legs, in the air from the one before: the way goes on with the next, and the feet are
## not for anything else.
func _hanging_on() -> bool:
	return _stage == "" and _at > 0 and _at < _legs.size() and _legs[_at - 1].hangs


## The tile the leg in hand ends on.
func landing() -> Vector2i:
	return _legs[_at].to if active() else WorldNav.NONE


## How many legs of the way it is on are left.
func legs_left() -> float:
	return float(_legs.size() - _at)


## Whether it has thought out a way to this tile and found one.
func has_thought(to: Vector2i) -> bool:
	var kept: Dictionary = _plans.get(to, {})
	if (kept.is_empty() or not (kept["plan"] as MovePlan).finished
			or not (kept["plan"] as MovePlan).found):
		return false
	var spent := 0.0
	for leg in (kept["plan"] as MovePlan).legs():
		spent += leg.spent
	# thought with other pages, or with more stamina than it has now
	if kept["book"] != wizard.ledger.version or spent > wizard.stamina:
		_plans.erase(to)
		return false
	_turn_to(to, kept)
	return true


## Sets out on the way it has found (see ask).
func set_out() -> void:
	# thought from where it no longer is: it is thought again when next asked
	if _plan_from != WorldNav.NONE and not _can_settle_at(_plan_from):
		_plans.erase(_plan_to)
		return
	var into: int = _over.get("dir", 0)
	goal = _plan_to
	_take_up(_plan)
	_leaping = into
	_over = {}


func stop() -> void:
	_leaping = 0
	_legs.clear()
	_at = 0
	_stage = ""
	braving = false
	desperate = false
	chasing = false
	fleeing = false
	brain.travel.out_is(0.0)
	wizard.pad.climb = false
	wizard.pad.let_go = false


func _take_up(plan: MovePlan) -> void:
	_legs = plan.legs()
	_at = 0
	_from = _plan_from
	_stage = ""
	_plan = null
	_plans.clear()  # (what it was thought with has changed by the time it has been gone)
	if told:
		for leg in _legs:
			if leg.kind == "fly" or leg == _legs[-1]:
				print("      leg %s to %s%s %s %s" % [leg.kind, leg.to, " (hangs)" if leg.hangs else "",
					leg.casts.map(func(c: Dictionary) -> String:
					return "%s at %s when %.2f way %s far %.0f" % [c["spell"].spell_name, Vector2i(c["at"]),
					c["when"], c["way"], c["far"]]), leg.holds])


## Goes on with it, and notes how each stage of each leg came out (for tools/estimate_moves.py,
## which works out from the record how long to wait for each and how
## often each fails). The speed to go at.
func go(delta: float) -> float:
	var leg := _legs[_at]
	var at := _at
	var stage := _stage
	var legs := _legs.size()
	_missed = false
	var speed := _go_on(delta)
	if stage == "":
		_stage_for = 0.0
		return speed
	_stage_for += delta
	if _missed or _stage != stage or _at != at or _legs.size() != legs:
		_note_stage(leg, stage, not _missed)
		_stage_for = 0.0
	return speed


func _note_stage(leg: PlanLeg, stage: String, ok: bool) -> void:
	var spell := "" if leg.casts.is_empty() else (leg.casts[0]["spell"] as Spell).spell_name
	var how := ("leap" if MoveWorld.leaps(leg) else "climb" if not leg.holds.is_empty()
		and leg.holds[0].has("climb") else "")
	MatchRecorder.event(wizard, "move",
		{"id": wizard.get_instance_id(), "kind": leg.kind, "stage": stage, "how": how, "spell": spell,
		"chancy": leg.chancy,
		"out": desperate, "lasted": snappedf(_stage_for, 0.01), "reckoned": snappedf(leg.seconds, 0.01),
			"ok": ok,
		"stall": snappedf(_stall if ok else maxf(_stall, _t - _neared), 0.01)})
	_stall = 0.0


func _go_on(delta: float) -> float:
	var leg := _legs[_at]
	_waited += delta
	if _stage == "":
		_begin_leg(leg)
	match _stage:
		"walk":
			return _walk(delta)
		"settle":
			return _settle(leg, delta)
		"cast":
			return _wait_for_cast(leg)
		"mount":
			return _mount(leg, delta)
	if leg.kind == "ride":
		return _ride(leg, delta)
	return _fly(leg, delta)


## Up onto what it has just made, to the end of it, and a leap from there.
func _mount(leg: PlanLeg, delta: float) -> float:
	_t += delta
	var cast: Dictionary = leg.casts[0]
	if _t < float(cast["after"]):
		return 0.0
	if _t > float(cast["after"]) and _over_wait("mount", leg.seconds, _t - float(cast["after"])):
		return _miss("it did not get up onto it")
	var tip: Vector2 = (cast["at"] as Vector2) + (cast["tip"] as Vector2)
	var dir: float = leg.holds[0]["dir"]
	var off := tip.x - wizard.global_position.x
	var up := absf(wizard.global_position.y - tip.y) < 16.0
	if wizard.is_on_floor() and up and (off * dir < 10.0 if cast.has("long") else absf(off) < 22.0):
		wizard.pad.jump()
		_stage = "go"
		_t = 0.0
		_left = false
		return dir * WizardBrain.WALK_SPEED
	if not cast.has("long") and wizard.is_on_floor() and not up and absf(off) < 30.0:
		wizard.pad.jump()  # up through the branch
	if cast.has("long") and wizard.is_on_floor() and wizard.is_on_wall() and absf(off) > 60.0:
		wizard.pad.jump(0.3)  # over the foot of the slab
	if not cast.has("long") and absf(off) < 8.0:
		return 0.0
	return signf(off) * minf(WizardBrain.WALK_SPEED, absf(off) * 8.0 + 60.0)


## Along the top of water, the way the leg goes, to the bank.
func _ride(leg: PlanLeg, delta: float) -> float:
	_t += delta
	var dir: float = leg.holds[0]["dir"]
	if leg.casts[0].has("span") and _t < LAID_FOR + float(leg.casts[0]["after"]):
		return 0.0
	var left := (MoveMap.feet(leg.to).x - wizard.global_position.x) * dir
	if wizard.is_on_floor() and left < 16.0 and wizard.surf_time <= 0.0:
		return _done(leg)
	# the end of what is laid: the next stretch
	if (leg.casts[0].has("span") and (_laid_to - wizard.global_position.x) * dir < 34.0
			+ float(leg.casts[0]["wide"]) and left > 90.0):
		_still = _still + delta if absf(wizard.velocity.x) < 4.0 else 0.0
		if (_still > STILL_FOR and not wizard.pen.active()
				and wizard.stamina >= MoveWorld.dear(leg.casts[0])
				and _draw(leg.casts[0])):
			_stage = "cast"
			_waited = 0.0
			_still = 0.0
		return _miss("it could not lay more") if _over_wait("ride", leg.seconds, _t) else 0.0
	if float(leg.casts[0].get("wide",
		0.0)) > 0.0 and not _hopped and wizard.is_on_floor() and absf(wizard.velocity.x) > 100.0:
		_hopped = true  # a floor in pieces begins a step out from the edge: it hops onto it
		wizard.pad.jump(HOP_ON)
	if wizard.is_on_wall() and wizard.is_on_floor() or (left < 80.0 and wizard.is_on_wall()):
		wizard.pad.jump()  # up onto the bank
	if _t > leg.seconds and _over_wait("ride stall", leg.seconds, _stalled(leg)):
		return _miss("the ride did not end")
	if (MoveMap.feet(leg.to).x - wizard.global_position.x) * dir < -40.0 and wizard.surf_time > 0.0:
		return 0.0  # (the wave carries it on a little)
	return dir * WizardBrain.WALK_SPEED


## Seconds into the leg since it last came any nearer its end: a move that is still getting there is
## not one that has failed.
func _stalled(leg: PlanLeg) -> float:
	var off := wizard.global_position.distance_to(MoveMap.feet(leg.to))
	if off < _nearest - 1.0:
		_stall = maxf(_stall, _t - _neared) if _nearest != INF else 0.0
		_nearest = off
		_neared = _t
	return _t - _neared


func _begin_leg(leg: PlanLeg) -> void:
	_nearest = INF
	_neared = 0.0
	_waited = 0.0
	_still = 0.0
	_t = 0.0
	_casts = 0
	_left = false
	_climbed = false
	_hops = 0
	if leg.kind == "undo" or leg.kind == "ride":
		_stage = "settle"
	elif leg.kind != "fly":
		braving = false
		var reckoned := 0.0
		var tiles: Array[Vector2i] = [_from]
		var k := _at
		while k < _legs.size() and _legs[k].kind in ["walk", "jump"]:
			tiles.append(_legs[k].to)
			braving = braving or _legs[k].hurt > 0.0
			reckoned += _legs[k].hurt
			k += 1
		braving = braving or desperate
		# the most this way may take: what getting there is worth, or what it reckoned if that is more
		_bears = 0.0 if desperate else wizard.max_stamina - maxf(reckoned,
			float(MoveWorld.kit(self)["worth"]) * wizard.max_stamina)
		brain.route.set_path(tiles)
		_stage = "walk"
	elif _at > 0 and _legs[_at - 1].hangs:
		_stage = "go"  # it hangs in the air from the one before
		_from_y = wizard.global_position.y
		_left = true
	else:
		_stage = "settle"


func _walk(delta: float) -> float:
	# it is not getting out this way: the reflex has it
	if (desperate and MoveQueries.harms(brain, MoveWorld.standing_on(self))
			and _over_wait("out", _legs[_at].seconds, _waited)):
		_out_failed_at = MoveWorld.standing_on(self)
		stop()
		return 0.0
	if braving and wizard.max_stamina < _bears:  # it hurts more than the way is worth: it gives it up
		_remember_no_way(goal)
		brain.goal = ""
		stop()
		return 0.0
	var steer := brain.route.steer(wizard, delta)
	brain.travel.note_leap(steer)
	if steer["replan"]:
		return _miss("walk: " + brain.route.status())
	if brain.route.done():
		braving = false
		while active() and _legs[_at].kind in ["walk", "jump"]:
			_from = _legs[_at].to
			_at += 1
		_stage = ""
		return 0.0
	if steer["drop"]:
		wizard.pad.drop_through()
	if steer["jump"] and wizard.is_on_floor():
		wizard.pad.jump()
	wizard.pad.climb = steer["climb"]
	wizard.pad.let_go = steer["let_go"]
	return steer["dir"] * steer["speed"]


## To the middle of the tile, and still.
## Whether it is near enough a tile to walk onto it and stand still there.
func _can_settle_at(tile: Vector2i) -> bool:
	return (absf(MoveWorld.spot(self, tile) - wizard.global_position.x) <= 160.0
			and absf(wizard.global_position.y - MoveMap.feet(tile).y) <= 60.0)


func _settle(leg: PlanLeg, delta: float) -> float:
	var off := MoveWorld.spot(self, _from) - wizard.global_position.x
	if not _can_settle_at(_from) or _over_wait("settle", leg.seconds, _waited):
		return _miss("settle: %.0f px off" % off)
	if not wizard.is_on_floor():
		_still = 0.0
		return 0.0
	var pressed := absf(off) < AT_A_FACE and (wizard.is_on_wall() or _hops > 0)
	if wizard.is_on_wall() and wizard.velocity.y >= 0.0:
		_hops += 1  # (it keeps from walking at it, which would set it hopping)
	if absf(off) > ON_THE_SPOT and not pressed:
		_still = 0.0
		return (
			clampf(off * 8.0, -WizardBrain.WALK_SPEED, WizardBrain.WALK_SPEED)
			if absf(off) > 24.0
			else signf(off) * 50.0 if absf(off) > ON_THE_SPOT else 0.0
		)
	_still += delta
	if _still < STILL_FOR or wizard.pen.active():
		return 0.0
	_from_y = wizard.global_position.y
	return _settle_cast(leg)


## Once it stands right: the casts of this leg, from inside a ring of silence, by a leap, or on
## the ground.
func _settle_cast(leg: PlanLeg) -> float:
	if not leg.casts.is_empty() and wizard.silenced():
		if (brain.notice.known(&"silences").any(func(ring: Sighting) -> bool:
				return Silence.mutes_from(ring.global_position, wizard.center()))):
			# (it thinks again: a way is not planned to cast from inside a ring it knows of)
			return _miss("nothing can be cast here")
		_waited = 0.0  # (a daze passes)
		return 0.0
	if MoveWorld.leaps(leg):  # it goes with a leap, and casts in the air if at all
		if wizard.stamina < Wizard.JUMP_COST or wizard.tangle_time > 0.0 or wizard.sink_time > 0.0:
			_waited = 0.0
			return 0.0
		wizard.pad.jump()
		_stage = "go"
		return float(leg.holds[0]["dir"]) * WizardBrain.WALK_SPEED if not leg.holds.is_empty() else 0.0
	return _settle_strike(leg)


## On the ground, a cast: a chant is said, a stroke is drawn once there is the strength for it.
func _settle_strike(leg: PlanLeg) -> float:
	if (leg.casts[0]["spell"] as Spell).spell_name.begins_with(CHANT):
		return _say_it(leg)
	if MoveWorld.dear(leg.casts[0]) > wizard.max_stamina:
		return _miss("it has not the strength to hold for that stroke any more")
	if wizard.stamina < MoveWorld.dear(leg.casts[0]):
		_waited = 0.0  # it waits till it has the strength
		return 0.0
	if _draw(leg.casts[0]):  # (one it cannot draw is tried again until the settling is given up)
		_stage = "cast"
		_waited = 0.0
	return 0.0


func _draw(cast: Dictionary) -> bool:
	var spell: Spell = cast["spell"]
	_made = wizard.casts_made
	_tried.append({"key": PlanWays.cast_key(cast)})
	var begun := brain.hand.begin_cast(spell.spell_name, _stroke_of(cast),
		MoveQueries.draw_time(brain, spell) - MoveQueries.chord(spell))
	if not begun:
		brain.hand.pending = {}
	_tell("stroke %s%s" % [spell.spell_name, "" if begun else " REFUSED"])
	return begun


## The stroke of a spell, from its picture and how it is aimed.
func _stroke_of(cast: Dictionary) -> PackedVector2Array:
	var spell: Spell = cast["spell"]
	if _legs[_at].kind == "undo":
		return MoveWorld.stroke_at(self, spell, _legs[_at].point)
	if cast.has("span"):
		var whole: Rect2 = cast["span"]
		var dir: float = cast["way"].x
		var far := whole.end.x if dir > 0.0 else whole.position.x
		var near := whole.position.x if dir > 0.0 else whole.end.x
		if (wizard.global_position.x - near) * dir > 0.0:
			near = wizard.global_position.x + dir * 8.0
		if (far - near) * dir > MovePlan.LAID_AT_ONCE:
			far = near + dir * MovePlan.LAID_AT_ONCE
		if (far - near) * dir < LEAST_LAID:  # (a stroke too short to be read goes back over what is laid)
			near = far - dir * LEAST_LAID
		var screen: Rect2 = wizard.eyes.rect().grow(-SCREEN_EDGE)
		var drawn := GestureTemplates.bounds(brain.hand.bridge_stroke(spell.spell_name,
			Rect2(minf(near, far), whole.position.y, absf(far - near), whole.size.y)))
		if dir > 0.0:
			# (no more of it than there is room on the screen to draw)
			far -= clampf(drawn.end.x - screen.end.x, 0.0, maxf(absf(far - near) - LEAST_LAID, 0.0))
		else:
			far += clampf(screen.position.x - drawn.position.x, 0.0,
				maxf(absf(far - near) - LEAST_LAID, 0.0))
		_laid_to = far
		_hopped = false
		# (it may be drawn over the water: what it makes lies on what is below)
		return brain.hand.fitted(brain.hand.bridge_stroke(spell.spell_name,
			Rect2(minf(near, far), whole.position.y, absf(far - near), whole.size.y)))
	if cast.has("long"):
		var foot: Vector2 = (cast["at"] as Vector2) + (cast["foot"] as Vector2)
		return BrainStrokes.line(foot, foot + (cast["way"] as Vector2) * float(cast["long"]))
	if cast.has("tip"):
		return BrainStrokes.offset(GestureTemplates.preview_points(spell.gesture),
			wizard.global_position + Vector2(0.0,
			-GestureTemplates.bounds(GestureTemplates.preview_points(spell.gesture)).size.y * 0.5), 1.0)
	if _legs[_at].kind == "ride":
		return MoveWorld.stroke_at(self, spell, wizard.center() + (cast["way"] as Vector2) * 200.0)
	return MoveWorld.gesture_stroke(self, spell, cast, wizard.center(), wizard.global_position)


## It has cast at what is in the way, and waits to see it go.
func _see_it_end(leg: PlanLeg) -> float:
	if not is_instance_valid(leg.undoes) or leg.undoes.peril_at(leg.point).is_empty():
		return _done(leg)
	if _over_wait("undo", leg.seconds, _waited):
		return _miss("it did not end")
	return 0.0


func _wait_for_cast(leg: PlanLeg) -> float:
	if wizard.casts_made > _made and leg.kind == "undo":
		return _see_it_end(leg)
	if wizard.casts_made > _made:
		_casts = 1
		_tell("cast")
		_t = 0.0
		_nearest = INF
		_neared = 0.0
		_stage = "mount" if leg.casts[0].has("tip") else "go"
		_waited = 0.0
		if leg.hangs and leg.casts.size() == 1:
			return _done(leg)
		if leg.holds.is_empty() and not _moves(leg):
			return _done(leg)  # it has put something on itself: that is the leg
		return 0.0
	if wizard.casts_made == _made and not wizard.pen.active() and _over_wait("cast",
		MoveQueries.draw_time(brain, leg.casts[0]["spell"]), _waited):
		return _miss("the stroke did not go off")
	return 0.0


func _moves(leg: PlanLeg) -> bool:
	return leg.to != _from


## In the air, or about to be.
func _fly(leg: PlanLeg, delta: float) -> float:
	_t += delta
	var grounded := wizard.is_on_floor()
	if not grounded:
		_left = true
	if _t > leg.seconds and _over_wait("fly stall", leg.seconds, _stalled(leg)):
		if _leaping != 0:
			_distrust_lately()
		return _miss("the flight did not end")
	var hold: Dictionary = leg.holds[0] if not leg.holds.is_empty() else {}
	if (
		hold.get("double", false) and _left and not grounded and wizard.air_jump_ready
		and wizard.velocity.y > -MovePlan.AT_THE_TOP
	):
		wizard.pad.jump()
	if hold.has("climb") and not _climbed:
		return _climb_hold(leg, hold, delta)
	var stroke_done = _air_cast(leg)
	if stroke_done != null:
		return stroke_done
	# (one still going up has only brushed a ledge)
	if (not leg.hangs and _left and grounded and _t > 0.1 and not _rising(leg)
			and wizard.velocity.y >= 0.0):
		return _down(leg)
	if hold.is_empty() or (hold.has("rise") and not _leans(hold)):
		return 0.0
	var dir: float = hold["dir"]
	# coming down: it makes for the middle of where it means to land
	if not leg.hangs and wizard.velocity.y > 0.0:
		# (in from a drop: an edge is rounded off, and what comes down on it slides back)
		var off := MoveWorld.spot(self, leg.to) - wizard.global_position.x
		if off * dir < 0.0:
			dir = signf(off) if absf(off) > 8.0 else 0.0
	return dir * WizardBrain.WALK_SPEED


## The climb up a rope ladder in the air: it lets go at the top, or when it goes up no further.
func _climb_hold(leg: PlanLeg, hold: Dictionary, delta: float) -> float:
	wizard.pad.climb = true
	_hung = (_hung + delta if wizard.vine.hanging()
		and absf(wizard.global_position.y - _climb_y) < 0.5 and _t > 0.5 else 0.0)
	_climb_y = wizard.global_position.y
	var short: float = (absf((leg.casts[0]["at"] as Vector2).x - wizard.global_position.x)
		if not leg.casts.is_empty() else 0.0)
	# (its vine stands off from where it was thought of, so there is farther to drift: it climbs
	# higher before it lets go)
	var over := short * HIGHER_WHEN_SHORT if short > ON_THE_SPOT else 0.0
	# (or it goes up no further)
	if (_from_y - wizard.global_position.y >= float(hold["climb"]) + over - 4.0
			or _hung > brain.reaction_time()):
		wizard.pad.climb = false
		_climbed = true
		_tell("lets go")
		return float(hold["dir"]) * WizardBrain.WALK_SPEED
	if told and int(_t * 60.0) % 20 == 0:
		_tell("climbing (%s)" % wizard.vine.hanging())
	return 0.0


## A cast made in the air, or a stroke that is about to be: null when the flight goes on as it is.
func _air_cast(leg: PlanLeg) -> Variant:
	if _casts < leg.casts.size() and not wizard.pen.active():  # a stroke in the air
		var cast := leg.casts[_casts]
		if wizard.casts_made > _made and _waited < 0.0:
			_casts += 1
			_tell("cast in the air")
			_waited = 0.0
			if _casts == leg.casts.size() and leg.hangs:
				return _done(leg)
		elif _t >= float(cast["when"]) - MoveWorld.lead(leg):
			if _t > float(cast["when"]) - MoveWorld.lead(leg) + brain.reaction_time():
				return _miss("no stroke in the air")
			if wizard.stamina < MoveWorld.dear(cast):
				return _miss("no strength for a stroke in the air")
			if _draw(cast):
				_waited = -INF  # (a stroke is in hand: the next time the pen is down it has gone off, or not)
	elif _casts < leg.casts.size() and _waited < 0.0 and wizard.casts_made > _made:
		_casts += 1
		_tell("cast in the air")
		_waited = 0.0
		if _casts == leg.casts.size() and leg.hangs:
			return _done(leg)
	return null




## Whether the height at which it was to lean over has been reached, or the top of the flight.
func _leans(hold: Dictionary) -> bool:
	if hold.get("leaning", false):
		return true
	var up := _from_y - wizard.global_position.y
	if up >= float(hold["rise"]) - 4.0 or (_left and wizard.velocity.y >= 0.0 and up > 24.0):
		_lean_from = _at
	return _lean_from == _at


func _rising(leg: PlanLeg) -> bool:
	return wizard.rocket_time > 0.0 and leg.casts.size() > 0 and _t < 0.4


## It has come down.
func _down(leg: PlanLeg) -> float:
	var here := MoveWorld.standing_on(self)
	if here == WorldNav.NONE:
		return _miss("it came down nowhere it knows")
	if _leaping != 0 and (here.x - _from.x) * _leaping > 1 and not MoveQueries.harms(brain, here):
		# it did not know where it would come down, and it has come down safe and farther on: it looks
		# again from here
		stop()
		return 0.0
	if absi(here.x - leg.to.x) > 1 or absi(here.y - leg.to.y) > 1:
		_distrust(leg)
		if _leaping != 0:  # the whole attempt came to nothing
			_distrust_lately()
		return _miss("it came down at %s and meant to at %s" % [here, leg.to])
	return _done(leg)


## The casts of a flight that went wrong are not trusted again.
func _distrust(leg: PlanLeg) -> void:
	for cast: Dictionary in leg.casts:
		failed[PlanWays.cast_key(cast)] = true


func _done(leg: PlanLeg) -> float:
	if wizard.is_on_floor():
		_tried.clear()
	_given_up.erase(leg.to)
	_from = leg.to
	_at += 1
	_stage = ""
	_lean_from = -1
	wizard.pad.climb = false
	if not active():
		stop()
	return 0.0


func _tell(what: String) -> void:
	if told:
		print("      %s at %s, %.2f s in, %s px/s" % [what, Vector2i(wizard.global_position), _t,
			Vector2i(wizard.velocity)])


## Whether a step has been waited on long enough (`BrainMoves.wait`). `expected` is how long it was
## thought to take, and it cannot see that it has failed
## sooner than it can answer anything. Each time it gives this step of this leg up is counted, for
## the sequence used where nothing is recorded.
func _over_wait(step: String, expected: float, waited: float) -> bool:
	var to: Vector2i = _legs[_at].to if active() else goal
	var counts: Dictionary = _given_up.get(to, {})
	if waited <= BrainMoves.wait(step, expected + brain.reaction_time(), int(counts.get(step, 0))):
		return false
	counts[step] = int(counts.get(step, 0)) + 1
	_given_up[to] = counts
	return true


## It did not go as it thought: it thinks again from where it is, and what the errand is thought to
## take grows with each time (`BrainGoals.failed`).
func _miss(why: String) -> float:
	_missed = true
	last_miss = why
	if told:
		print("      miss: %s" % why)
	MatchRecorder.event(wizard, "astray", {"id": wizard.get_instance_id(), "why": why})
	# (what failed is no longer trusted, in ways thought of before as much as in this one)
	_plans.clear()
	stop()
	var key: Variant = brain.goals.current_key()
	if key != null:
		brain.goals.failed(key)
	return 0.0


