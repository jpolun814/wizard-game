class_name BrainTravel
extends RefCounted

## How an AI wizard gets where it is going: choosing a page, a portal or a rival to go for,
## planning the way, walking it, swimming, and noticing it is getting nowhere.

# tiles: a move that is not to be made (the search has no other way of being told)
const NO_WAY := 1.0e7

var dash := 0.0               # seconds it runs on across lava, whatever it does to it
var last_feet := Vector2.INF
var goal_page: SeenPage  # the page it is after, as it last saw it
var goal_portal: Dictionary = {}  # {"id", "at", "lift"} (see BrainNotice.portals)
# it stands on something the map does not hold, over ground that it does
var off_map := false
var off_map_check := 0.0
var stroke_in := 0.0         # seconds to its next stroke in the water
var for_air := false         # it is on its way up for air

var brain: WizardBrain
var wizard: Wizard


# [from, to] of a leap it has fallen short of since it last landed it -> (how many times, seconds
# they took)
var fallen := {}


var _out_at := -1000
var _out := 0.0  # the side it is getting out of harm by: one, till it is out


var _stamp: Array = []   # what the remembered searches were made from (see _searched)
var _ways: Dictionary = {}
var _clear_dir := 0.0          # the way it last looked ahead along and found nothing to harm it
# until when that look is as good as a new one (the clock): it looks as often as it thinks, a tenth
# of a second
var _clear_until := -1.0
# what a tile of walking is worth during one search (set by _searched; -1 when no search is under
# way)
var _toll_rate := -1.0
var _heeds := true  # it knows of something that harms, or of a leap that fell short (the same)
var _worked := {}  # the notice's `worked` for the search under way (set by _searched)
var _paces: BrainPace  # how it walks, for the search under way (set by _searched)
var _leaping: BrainPace  # and how it leaps, waiting for its stamina first (the same)
func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Walks the way to what it is after, and reads a page when it stands under one. Returns the speed
## to walk at.
func travel(delta: float) -> float:
	_note_progress(delta)
	PerfTimer.begin(&"route_held")
	var holding := _held_up(delta)
	PerfTimer.end(&"route_held")
	if not is_nan(holding):
		return holding
	if brain.go.active():
		read_page_underfoot()
		# what it was going for is gone (what it has waded into it wades out of first)
		if (brain.goal == "" or goal_lost()) and not brain.go.braving:
			brain.go.stop()
		else:
			PerfTimer.begin(&"route_follow")
			var followed: float = brain.go.go(delta)
			PerfTimer.end(&"route_follow")
			return followed
	PerfTimer.begin(&"route_at_goal")
	var at_goal := _at_the_goal(delta)
	PerfTimer.end(&"route_at_goal")
	if not is_nan(at_goal):
		return at_goal
	if goal_lost():
		brain.goal = ""
		if brain.allow_slow:
			brain.goals.choose()
	if wizard.swim_time > 0.0:
		return swim(delta)
	# Standing on a wooden platform or a ridge that the map does not know, high over the ground it does
	# know: it steps down through it.
	off_map_check -= delta
	if off_map_check <= 0.0 and wizard.is_on_floor():
		off_map_check = 0.4
		var here := brain.tile_of(wizard.global_position)
		var known: Vector2i = wizard.nav.nearest(here)
		# (the ground it measures against is ground it has seen)
		off_map = (known != WorldNav.NONE and MoveQueries.knows(brain, MoveMap.feet(known))
			and known.y - here.y >= 3 and absi(known.x - here.x) <= 6)
	if off_map and wizard.is_on_floor():
		wizard.pad.drop_through()
	PerfTimer.begin(&"route_walk")
	var walked: float = _follow_route(delta)
	PerfTimer.end(&"route_walk")
	return walked


## What keeps it from going on with its journey this frame: a way by its spells that it is in the
## middle of, a creature at its heels, a chant to say, a stroke
## to draw, a place to wander or escape to, or a rest. The speed to walk at when there is one, and
## NAN when there is none.
func _held_up(delta: float) -> float:
	if brain.go.committed():
		return brain.go.go(delta)
	if brain.settle > 0.0 or wizard.pen.active():
		return 0.0
	if wizard.nav == null:
		return 0.0
	return NAN


## Tells the errands how much of the way is left, in seconds, so that time that brings it no nearer
## counts against it: of a way by its spells, of its route, or as far off as the thing itself is.
func _note_progress(delta: float) -> void:
	if brain.goal == "" or (brain.goal == "foe" and brain.route.done() and not brain.go.active()):
		return  # (come up with its rival, it is fighting, not held up)
	var left := INF
	var to := WorldNav.NONE
	if brain.go.active():
		left = brain.go.seconds_left()
		to = brain.go.goal
	elif not brain.route.done():
		left = brain.route.seconds_left()
		to = brain.route.goal()
	elif brain.goal == "page" and _page_believed():
		left = wizard.global_position.distance_to(goal_page.global_position) / Wizard.SPEED
		to = brain.tile_of(goal_page.global_position)
	brain.goals.progress.note_progress(delta, left, to)


## What it does on coming to its goal (a portal to leap for, a page to walk the last steps to).
## The speed to walk at when it does one of them, and NAN when it has not come to anything.
func _at_the_goal(_delta: float) -> float:
	if brain.allow_slow:
		read_page_underfoot()
	# a portal has carried it off: the way it was going is no use
	if last_feet.distance_to(wizard.global_position) > 250.0 and last_feet != Vector2.INF:
		brain.goal = ""
	last_feet = wizard.global_position
	if brain.goal == "portal" and brain.route.done():
		if not goal_lost():  # (one seen to be gone is nothing to give up on)
			if goal_portal["lift"] > 0.0:
				return _jump_for_portal()  # it stands under a portal hung in the air and leaps for it
			# it has come to the portal and nothing came of it
			brain.goals.progress.failed(goal_portal["id"])
		brain.goal = ""
	if (brain.goal == "page" and brain.route.done() and not goal_lost()
		and _page_believed()):
		if goal_page.is_under(wizard):
			return 0.0  # it touches it: the Tab that reads it is on its way
		var short: float = goal_page.middle().x - wizard.global_position.x
		# (walked until it touches it: with less than one step left, it is as near as it gets)
		if (absf(short) > Wizard.SPEED / Engine.physics_ticks_per_second
				and wizard.eyes.on_screen(goal_page.global_position)):
			# the way ends a little short of it (the ground it lies on is not on the map): the last
			# steps are walked
			return signf(short) * brain.flat_out()
		if wizard.eyes.on_screen(goal_page.global_position):
			# it has come to the place, and the page is not to be had from there
			brain.goals.progress.failed(goal_page.node_id)
			brain.goal = ""
		else:
			brain.goal = ""
			if brain.allow_slow:
				brain.goals.choose()  # its way stopped at the edge of what it knew: look again on its turn
	return NAN


## Remembers how a leap of its route came out (`WizardRoute.steer`'s "fell" or "landed"), for every
## way thought of afterwards.
func note_leap(steer: Dictionary) -> void:
	if steer.has("fell"):  # [from, to, seconds the try took]
		var key := [steer["fell"][0], steer["fell"][1]]
		fallen[key] = (fallen.get(key, Vector2.ZERO) as Vector2) + Vector2(1.0, float(steer["fell"][2]))
		_stamp = []
	elif steer.has("landed") and fallen.erase(steer["landed"]):
		_stamp = []


## Seconds more that a leap it has fallen short of is expected to cost: after n falls and no
## landing, n + 2 tries are expected, each as long
## as the ones that fell. `falls` is `fallen`.
static func leap_again(falls: Dictionary, from: Vector2i, to: Vector2i) -> float:
	if not falls.has([from, to]):
		return 0.0
	var had: Vector2 = falls[[from, to]]
	return (had.x + 1.0) * had.y / had.x


## One step along its route: the way the route points, and the lava that may lie on it, which it
## waits out, runs over or turns from.
func _follow_route(delta: float) -> float:
	var on_the_way := not brain.route.done()
	var steer := brain.route.steer(wizard, delta)
	if on_the_way and brain.route.done():
		brain.goals.progress.way_ended(brain.route.goal())
	note_leap(steer)
	if steer["replan"]:
		brain.stuck_at.append("%s %s" % [str(brain.tile_of(wizard.global_position)),
			brain.route.status()])
		_stuck_on_goal()
	if brain.route.waiting_for_stair and _take_another_way():
		return 0.0
	var stopped = _explore_stop()
	if stopped != null:
		return stopped
	if brain.allow_slow:
		var backed = _out_of_harm_step()
		if backed != null:
			return backed
	return _dash_or_steer(steer)


## While it looks at a spot it has seen to be no place to be: null when the walk goes on.
func _explore_stop() -> Variant:
	if brain.goal == "explore" and not brain.route.done():
		var last := brain.route.goal()
		# what it was going to look at is seen now, and is no place to be
		if (last != WorldNav.NONE and MoveQueries.knows(brain, MoveMap.feet(last))
				and MoveQueries.harms(brain, last)):
			if not _take_another_way():
				if brain.go.thinking():
					brain.route.wait()
					return 0.0
				brain.explore.explored[brain.explore.square_of(MoveMap.feet(last))] = true
				brain.goal = ""
				brain.route.clear()
			return 0.0
	return null


## Backing out of harm that it has walked into, or going on through what harms only whoever moves:
## null when neither applies.
func _out_of_harm_step() -> Variant:
	var within := wizard.is_on_floor() and dash <= 0.0 and _harmed_here()
	# in what harms only whoever moves: it keeps quiet while it thinks of a way by its spells, and else
	# goes on or back,
	if within and not _harmed_here(true):
		_out = 0.0  # as its way says, which was found with that harm counted
		if _take_another_way():
			return 0.0
		if brain.go.thinking():
			brain.route.wait()
			return 0.0
		within = false
	# going on takes less than backing out and giving the way up
	if (within and _harm_to_go() < wizard.max_stamina and _harm_to_go() < _harm_back()
			+ brain.goals.lost_by_giving_up()):
		_out = 0.0
		within = false
	if within:
		# it has got into something that harms it without having meant to: it backs out, and thinks again
		brain.route.wait()
		# (the planner's leaps are a wizard's: a golem walks out)
		if _out == 0.0 and not wizard.golem.on and brain.go.get_out():
			return 0.0
		if _out == 0.0:
			_out = _out_of_harm()
		if _out != 0.0:
			_out_at = Engine.get_physics_frames()
			if wizard.is_on_wall() and wizard.is_on_floor():
				wizard.pad.jump()
			return _out * brain.flat_out()
	elif wizard.is_on_floor() and _out != 0.0:
		# (a body's width off it)
		if not harms_at(brain.ground.over_ground(
				-_out * 2.0 * AttackModel.HALF_BODY)):
			_out = 0.0
		else:  # it goes on till it is well clear, or it would only step back into it
			if wizard.is_on_wall():
				wizard.pad.jump()
			return _out * brain.flat_out()
	return null


## Starting or keeping a dash over harm that lies ahead, and applying the steering controls.
func _dash_or_steer(steer: Dictionary) -> float:
	var override := _dash_for_harm(steer)
	if not is_nan(override):
		return override
	return _apply_steer(steer)


func _dash_for_harm(steer: Dictionary) -> float:
	var ahead := signf(steer["dir"])
	if ahead == 0.0 or not wizard.is_on_floor() or dash > 0.0:
		return NAN
	# how far it goes before it can answer what it sees
	var stop := brain.picture.paces().covered(brain.reaction_time())
	# a body's width: what a bear or a golem reaches past that, `harms_at` asks for
	var wide := 2.0 * AttackModel.HALF_BODY
	var into: bool = steer["jump"] and _lands_in_harm()  # the leap it is about to make
	var clear := ahead == _clear_dir and brain.clock < _clear_until and not into
	var near := not clear and (_harm_ahead(ahead * stop * 0.5) or _harm_ahead(ahead * stop))
	if not clear and (near or into or _harm_ahead(ahead * (stop + wide))):
		# harm lies on the way. One sum for all of it: it goes on when what that would take is less than
		# what not going on would cost
		var harm := _harm_to_go()
		var at := ahead * (stop + wide)
		for off: float in [ahead * stop * 0.5, ahead * stop]:
			if _harm_ahead(off):
				at = off
				break
		if harm < wizard.max_stamina and harm < _cost_of_stopping(at, into):
			dash = brain.picture.paces().seconds(stop + wide)
			return NAN
		brain.route.hold_leap()
		brain.route.wait()
		if _take_another_way():
			return 0.0
		return -ahead * brain.flat_out() * 0.8 if near else 0.0
	if not clear and not into:
		_clear_dir = ahead
		_clear_until = (brain.clock + float(WizardBrain.THINK_EVERY)
			/ float(Engine.physics_ticks_per_second))
	return NAN


func _apply_steer(steer: Dictionary) -> float:
	if steer["drop"]:
		wizard.pad.drop_through()
	if steer["jump"] and wizard.is_on_floor():
		wizard.pad.jump()
	wizard.pad.climb = steer["climb"]  # at the foot of a rope ladder, the way up it
	# and the hop off it at the top, or wherever its way no longer goes up it
	wizard.pad.let_go = steer["let_go"] or (wizard.vine.hanging() and not steer["climb"])
	return steer["dir"] * steer["speed"]


func out_is(side: float) -> void:
	_out = side


## The harm of one stroke of what it stands in.
func _harm_here() -> float:
	var point := wizard.global_position + Vector2(0.0, -10.0)
	var harm := 0.0
	for does: Dictionary in brain.notice.perils_on_me(point):
		harm = maxf(harm, float(does.get("harm", 0.0)))
	return harm


## The points walking the rest of its way would take from it.
func _harm_to_go() -> float:
	var way: Array[Vector2i] = []
	for k in brain.route.remaining() + 1:
		var tile := brain.route.ahead(k)
		if tile != WorldNav.NONE:
			way.append(tile)
	# (never less than what a moment's walking takes)
	return maxf(brain.threat.walk_harm(way), _harm_here() * brain.reaction_time())


## It stands in what harms it (the same measure, whether it is stepping in or stepping out): in what
## harms whoever is there, or only whoever moves in it.
func _harmed_here(still := false) -> bool:
	for up: float in [-6.0, -10.0]:
		if harms_at(wizard.global_position + Vector2(0.0, up), still):
			return true
	return false


## The points backing out the nearer way would take.
func _harm_back() -> float:
	var side := _out_of_harm()
	var far := 0.0
	while side != 0.0 and far < 600.0 and harms_at(brain.ground.over_ground(side * far)):
		far += 16.0
	return brain.threat.hazard_at(wizard.global_position) * brain.picture.paces().seconds(far)


## Which way the nearer edge of the harm it stands in lies.
func _out_of_harm() -> float:
	var off := 16.0
	while off < 600.0:
		for side: float in [-1.0, 1.0]:
			if not harms_at(brain.ground.over_ground(side * off)):
				return side
		off += 16.0
	return 0.0


## The leap it is at comes down in something that harms.
func _lands_in_harm() -> bool:
	var tile := brain.route.leap_to()
	if tile == WorldNav.NONE:
		return false
	var there := MoveMap.feet(tile) + Vector2(0.0, -10.0)
	# (it runs on where it comes down until it can answer)
	var on := (signf(there.x - wizard.global_position.x)
		* brain.picture.paces().covered(brain.reaction_time()))
	return (_harm_at(there)
		or _harm_at(brain.ground.over_ground(there.x + on - wizard.global_position.x)))


## Something harmful lies that far off along the ground, and the way does not go over it in a leap.
func _harm_ahead(off: float) -> bool:
	return _harm_at(_point_ahead(off))


func _point_ahead(off: float) -> Vector2:
	var landing := brain.route.leap_over(wizard.global_position.x + off)
	if landing != WorldNav.NONE:
		# (it is where the leap comes down that matters)
		return MoveMap.feet(landing) + Vector2(0.0, -10.0)
	return brain.ground.over_ground(off)


func _harm_at(point: Vector2) -> bool:
	return brain.threat.hazard_at(point + Vector2(0.0, 10.0)) > 0.0


## The points not going on would cost: what lies past, which is given up. What passes can be waited
## for instead, for as long again as the errand has been held up
## (at what a second of its way is worth), when that is less; what stays where it is (a thing with
## its own peril: thorns, a pool, spikes) cannot.
func _cost_of_stopping(off: float, leaping: bool) -> float:
	var there := MoveMap.feet(brain.route.leap_to()) + Vector2(0.0,
		-10.0) if leaping else _point_ahead(off)
	var past := brain.goals.lost_by_giving_up()
	if not brain.notice.perils_on_me(there).is_empty():
		return past
	var key: Variant = brain.goals.current_key()
	var lost: Dictionary = brain.goals.progress.lost
	var held := BrainMoves.held_left(float(lost.get(key, 0.0)) if key != null else 0.0)
	return minf(past, maxf(brain.goals.rate, brain.goals.explore_rate()) * held)


## Something it has seen harms whoever walks there (Perils), and it does not bear that.
func harms_at(point: Vector2, still := false) -> bool:
	for does: Dictionary in brain.notice.perils_on_me(point):
		var harm: float = does.get("still", does.get("harm", 0.0)) if still else does.get("harm", 0.0)
		if harm > 0.0 and not WizardStatus.proof_against(wizard, does.get("kind", "")):
			return true
	return false


## Held up on its way: it thinks of another by its spells to where it is going, and takes it when
## there is one. True when it has set out.
func _take_another_way() -> bool:
	if not wizard.is_on_floor() or wizard.pen.active() or brain.route.done():
		return false
	var end := brain.route.goal()
	if end == WorldNav.NONE:
		return false
	var to := MoveQueries.stand_near(brain, MoveMap.feet(end), 2)
	# (at a stair, a way on foot is the way it is on already)
	if (to == WorldNav.NONE or brain.go.ask(to) != "found"
			or (brain.route.waiting_for_stair and not brain.go.by_spells())):
		return false
	brain.route.clear()
	brain.go.set_out()
	return true


## Out of its depth there is no walking: it swims, as a person does, the jump key a stroke at a time
## and S to dive (Wizard.swim). The map of ways
## (WizardRoute) is made for legs, and in the sea a jump is a stroke and a fall a slow sink:
## following it, wizards bobbed at the top of the sea over
## the floor they meant to reach, and three drowned against the edge of the world. So it swims
## straight for where it is going (the end of its route,
## the page it wants), over whatever is in the way, and goes for air when its breath would only just
## last the way there: straight up when nothing is over it, else to an air pocket or to open water
## to one side. Returns its speed sideways.
func swim(delta: float) -> float:
	stroke_in -= delta
	wizard.pad.dive = false
	var here := wizard.center()
	var air := brain.breath.nearest_air(here)
	if wizard.deep_breath_time > 0.0:
		for_air = false
	# (the way across and then up, which it may have to take)
	elif (wizard.lungs.submerged()
			and wizard.lungs.air < BrainBreath.seconds(here, air) + brain.reaction_time()):
		for_air = true
	elif for_air and wizard.lungs.air >= Lungs.BREATH:
		for_air = false
	var target := air
	if not for_air:
		target = _swim_goal()
	if target == Vector2.INF:
		return 0.0
	var line := target - here
	if not for_air and line.length() < WizardBrain.SWIM_ARRIVE:
		brain.route.clear()  # it is there: what comes next is chosen afresh
		return 0.0
	# (a stroke takes it up over what is in the way)
	var blocked := wizard.is_on_wall() and absf(line.x) > WizardBrain.SWIM_ARRIVE
	# (its head over the water while it breathes)
	var keep_up := for_air and not wizard.lungs.submerged() and wizard.velocity.y > 0.0
	# something solid over the straight way (a wreck's hull): across under it first, then up
	var overhead := line.y < -24.0 and absf(line.x) > 12.0 and not brain.danger.clear_line(here,
		target)
	if ((line.y < -24.0 and not overhead) or blocked or keep_up) and stroke_in <= 0.0:
		stroke_in = Wizard.STROKE_EVERY
		wizard.pad.jump()
	elif line.y > 40.0 and not blocked:
		wizard.pad.dive = true
		if wizard.is_on_floor():
			# (on a deck or driftwood over where it is going: it goes down through it, as a person does with
			# S)
			wizard.pad.drop_through()
	return signf(line.x) * brain.flat_out() if absf(line.x) > 12.0 else 0.0


## Where its journey goes, swimming: the page it wants, or the end of its route (a place to look at,
## the rival it hunts). INF when it has none.
func _swim_goal() -> Vector2:
	if brain.goal == "page" and _page_believed():
		return goal_page.global_position + Vector2(0.0, -20.0)
	if not brain.route.done():
		var end := brain.route.goal()
		if end != WorldNav.NONE:
			var at := Vector2((end.x + 0.5) * WizardRoute.TILE,
				(end.y + 1) * WizardRoute.TILE) + wizard.center() - wizard.global_position
			# the map of the ways does not know a wreck's hull: a place inside one is given up as seen, and
			# another is chosen
			if _inside_solid(at):
				brain.explore.explored[brain.explore.square_of(at)] = true
				brain.route.clear()
				brain.goal = ""
				return Vector2.INF
			return at
	return Vector2.INF


## True when a point lies inside something solid that is not the ground: a wreck's hull, a wall of
## stone. (The ground's outlines have no inside
## for a query to find, so it is asked of the map instead.)
func _inside_solid(point: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = point
	query.collision_mask = 1
	return not wizard.get_world_2d().direct_space_state.intersect_point(query, 1).is_empty()


## The way to a place, as a person would know it (owner, 2026-11-12: the brain planned its ways with
## the whole world's map, ground it had never
## seen included). In a match, when the way goes over ground it has not seen, it goes only as far
## toward the place as the ground it has seen
## takes it (`BrainExplore.toward_known`); there it sees more, and finds the way on from there. So
## too in a room.
func find_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	# The search is over ground it has seen only (a mask), not the whole map: it found the way over the
	# whole map first, then threw it away
	# when it went over ground it had not seen, which cost a full search a look (and one of them spiked
	# a frame to 40 ms or more).
	var known := raw_path(from, to, brain.explore.seen, brain.explore.known_beside(from, to))
	if not known.is_empty() and known[-1] == to:
		return known
	return brain.explore.toward_known(from, to)


## The way from one tile to another over ground it has seen only (see BrainExplore.known_beside), or
## no way when that search does not reach the place.
func known_path(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var way := raw_path(from, to, brain.explore.seen, brain.explore.known_beside(from, to))
	return way if not way.is_empty() and way[-1] == to else no_path()


func no_path() -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	return none


## A search of the map's ways, remembered while it stands on the same tile and the ground is the
## same: one look asks for the same way many times over.
func _searched(from: Vector2i, to: Vector2i, only: Dictionary,
		also := {}) -> Array[Vector2i]:
	var perils: Array = brain.notice.perils_known()
	# (one that does nothing now, like mud baked dry, changes the ways as one gone does)
	var acting := 0
	for row: BrainNotice.Remembered in perils:
		if not row.does.is_empty():
			acting += 1
	_paces = brain.picture.paces()
	# (out of stamina it walks at half pace, but stands for some before it leaps: only what is on it
	# cuts a leap short)
	_leaping = _paces
	if wizard.stamina <= 0.0:
		_leaping = BrainPace.of(brain.picture.me if not brain.picture.me.is_empty()
			else brain.picture.body_of(wizard, wizard.global_position, true), true)
	var slowed := _leaping.at() < Wizard.SPEED
	var stamp := [wizard.nav.get_instance_id(), wizard.nav.version, perils.size(), acting,
		ceili(wizard.max_stamina / 10.0), brain.explore.seen.size(), wizard.golem.on,
		wizard.bear.on, int(_paces.at()), int(_leaping.at())]
	if stamp != _stamp:
		_stamp = stamp
		_ways = {}
	var key := [to, not (only.is_empty() and also.is_empty())]
	if _ways.has(key):
		var cached: Array = _ways[key]
		if cached.is_empty():
			return []
		var idx := cached.find(from)
		if idx >= 0:
			var sliced: Array[Vector2i] = []
			sliced.assign(cached.slice(idx))
			return sliced
	# the time that a tile of walking is worth is the same for every edge of one search: it is worked
	# out once here, not per edge in _toll
	_toll_rate = maxf(maxf(brain.goals.rate, brain.goals.explore_rate()), 0.001)
	_worked = brain.notice.worked()  # (nothing moves while one search runs)
	_heeds = not (perils.is_empty() and fallen.is_empty())
	var found: Array[Vector2i] = wizard.nav.path(from, to, [], _toll if _heeds else Callable(),
		only, BrainExplore.SQUARE, also)
	# (the best way of all is the best for a golem too, if it can go it: only one that it cannot go is
	# looked for again with every move asked about, which takes far longer)
	if not _heeds and _can_go(found, slowed) < found.size():
		found = wizard.nav.path(from, to, [], _toll, only, BrainExplore.SQUARE, also)
	_toll_rate = -1.0
	# (where there is no way on, as far as its body can go)
	found = found.slice(0, _can_go(found, slowed))
	_ways[key] = found
	return found.duplicate()


## How many of a way's tiles its body, as it is now, can come to.
func _can_go(way: Array[Vector2i], slowed: bool) -> int:
	if WizardShow.shifted(wizard) or slowed:
		for k in range(1, way.size()):
			if not _can_make(way[k - 1], way[k]):
				return k
	return way.size()


## Whether its body, as it is now, can make a move of the map of ways, which is a wizard's: a bear
## or a golem is too big for some places, a golem leaps neither so high nor so far, and a slowed
## body not so far. (It climbs a vine and walks as a wizard does.)
func _can_make(from: Vector2i, to: Vector2i) -> bool:
	var body := (FormBody.BEAR if wizard.bear.on
			else (FormBody.GOLEM if wizard.golem.on else ""))
	if body != "" and wizard.nav.has_ground() and not wizard.nav.ground().holds(to, body):
		return false
	if not WorldNav.leaps(from, to):
		return true
	if wizard.golem.on:
		var leap := GolemForm.leap()
		var up := absi(to.y - from.y)
		if up <= leap.x and absi(to.x - from.x) <= (leap.z if up <= 1 else leap.y):
			return true
	else:
		var pace := _pace_at_tile(_leaping, from)
		if pace >= Wizard.SPEED or MoveMap.covers(pace, from, to, wizard.gravity):
			return true
	return wizard.nav.has_ground() and wizard.nav.ground().climbs(from, to)


## The pace it would have by the time it had walked as far off as a tile is.
func _pace_at_tile(paces: BrainPace, tile: Vector2i) -> float:
	if not paces.changes():
		return paces.at()
	var far := wizard.global_position.distance_to(MoveMap.feet(tile))
	return paces.at(_paces.seconds(far))


## What a move would take from it, as tiles of walking, for what it knows of there. The harm is
## maximum stamina, which does not come back: it is turned into
## time at what a second of its way is worth, and then into tiles. (The stamina a leap spends does
## come back, and the map charges that as the time it takes to.)
## A leap comes down on one tile; what lies under it is nothing to it.
func _toll(from: Vector2i, to: Vector2i) -> float:
	if not _can_make(from, to):
		return NO_WAY
	if not _heeds:
		return 0.0
	var key := Vector4i(from.x, from.y, to.x, to.y)
	# (the searches of one moment go over the same steps again and again)
	var harm: float = _worked.get(key, -1.0)
	if harm < 0.0:
		harm = _harm_of(from, to)
		_worked[key] = harm
	var again := leap_again(fallen, from, to) if WorldNav.leaps(from, to) else 0.0
	if harm <= 0.0 and again <= 0.0:
		return 0.0
	if harm >= wizard.max_stamina:
		return NO_WAY
	var tiles_a_second := _pace_at_tile(_paces, from) / WizardRoute.TILE
	if harm <= 0.0:
		return again * tiles_a_second
	var rate := _toll_rate if _toll_rate > 0.0 else maxf(maxf(brain.goals.rate,
		brain.goals.explore_rate()), 0.001)
	return (again + harm / rate) * tiles_a_second


## The maximum stamina a move would cost it by what is on the way: INF for one that cannot be made
## at all.
func _harm_of(from: Vector2i, to: Vector2i) -> float:
	var leap := WorldNav.leaps(from, to)
	if leap:
		for does: Dictionary in brain.notice.perils_on_me(MoveMap.feet(from) + Vector2(0.0, -10.0)):
			if not does.get("jump", true):
				return INF  # nobody leaps out of what holds the feet
	var tiles := 1.0 if leap else maxf(Vector2(to - from).length(), 1.0)
	# (a first bite, a flame that catches)
	var there := _tile_harm(to)
	var entry := maxf(there[0] - _tile_harm(from)[0], 0.0)
	return entry + there[1] * tiles * WizardRoute.TILE / _pace_at_tile(_paces, from)


## What a tile would do to it, as [what getting in takes, harm a second]: many steps of a search
## meet the same tile, so it is asked once.
func _tile_harm(tile: Vector2i) -> PackedFloat64Array:
	var known: Variant = _worked.get(tile)
	if known != null:
		return known
	var feet := MoveMap.feet(tile)
	var out := PackedFloat64Array([brain.threat.entry_at(feet), brain.threat.hazard_at(feet, false)])
	_worked[tile] = out
	return out


## The way from one tile to another that it can walk, over the whole world's map.
func raw_path(from: Vector2i, to: Vector2i, only := {}, also := {}) -> Array[Vector2i]:
	return _searched(from, to, only, also)


## Sets out for the way out, as far toward it as the ground it has seen takes it. False when that
## leads nowhere nearer.
func make_for(start: Vector2i, to: Vector2i) -> bool:
	var way: Array[Vector2i] = find_path(start, to)
	if way.is_empty():
		way = brain.explore.toward_known(start, to)
	if way.is_empty():
		return false
	brain.goal = "exit"
	brain.route.set_path(way)
	return true


## The page it was going to has gone: someone else read it, or it has it already.
func goal_lost() -> bool:
	if (brain.goal == "page" and brain.wise_to_mirages and _page_believed()
			and goal_page.mirage()):
		return true
	if brain.goal == "portal":
		return goal_portal.is_empty() or not brain.notice.portal_there(goal_portal)
	return (brain.goal == "page"
			and (not _page_believed() or not goal_page.gives(wizard.ledger)))


## Whether the page it is after is still there as far as it has seen: it has not looked at the place
## and found it gone.
func _page_believed() -> bool:
	return goal_page != null and goal_page.believed


## Whether a body standing on this tile would touch the page, which is how a page is taken.
func takes_from(stand: Vector2i, pickup: SeenPage) -> bool:
	return pickup.touches(SupposedWizard.wizard_at(MoveMap.feet(stand)))


## Reads the page it touches, if it does not have it.
func read_page_underfoot() -> void:
	# (a bell is bonded by the same Tab, when no page is under it: WizardHand.read_underfoot)
	var hitbox := Touching.of(wizard)
	for group: StringName in [&"pages", &"bells", &"food"]:
		for pickup: SeenPage in brain.notice.known(group):
			if not pickup.touches(hitbox):
				continue
			if not pickup.gives(wizard.ledger) or not _worth_reading(pickup):
				continue
			# standing on the place of a page it believes in, the body must find that very page (or
			# its bell) to read it. If it finds nothing, or another thing, the page it believes in
			# is gone: it forgets it, or it would Tab at this place for ever (the sky soak's stall)
			var found: Node = PagePickup.under(wizard.get_tree(), wizard)
			if found == null:
				found = FamiliarBell.bell_underfoot(wizard.get_tree(), wizard)
			if group == &"food":
				# (a page or a bell there takes the Tab first)
				if WizardHand.tab_has_a_read(wizard):
					continue
				found = WizardHand.food_underfoot(wizard)
			# (one bush is as good as another: two may stand on the same spot)
			if found == null or (group != &"food" and found.get_instance_id() != pickup.node_id):
				brain.notice.forget_thing(pickup.node_id)
				continue
			wizard.pad.read()  # Tab: the body reads the page under it
			brain.goal = ""
			return


## A bell is read (bonded) only when the brain's own bond value for its school is above zero:
## the same score that chose it (BrainGoals._bond_value). A page is always worth reading.
func _worth_reading(pickup: SeenPage) -> bool:
	if pickup.servings() > 0:
		return wizard.max_stamina < Wizard.MAX_STAMINA  # something to mend
	var school := pickup.bell()
	if school == "":
		return true
	return brain.goals.worth.bond_value(school) > 0.0


## Stands under the portal it is after and jumps until it is carried off. Returns the speed to go
## at.
func _jump_for_portal() -> float:
	if wizard.is_on_floor() and brain.jump_cooldown <= 0.0:
		wizard.pad.jump()
		brain.jump_cooldown = WizardMotion.air_time(wizard)
	var off: float = goal_portal["at"].x - wizard.global_position.x
	return signf(off) * brain.flat_out() * 0.5 if absf(off) > 14.0 else 0.0


## Its way has gone wrong (it is not where the way thinks): it finds the way again. How long it goes
## on getting nowhere is counted with the errand.
func _stuck_on_goal() -> void:
	var start: Vector2i = wizard.nav.nearest(brain.tile_of(wizard.global_position))
	if start != WorldNav.NONE and not MoveQueries.knows(brain, MoveMap.feet(start)):
		# (a place it has not seen is not one to start from)
		start = brain.tile_of(wizard.global_position)
	var path: Array[Vector2i] = find_path(start, brain.route.goal())
	if path.is_empty():
		brain.goals.progress.failed(brain.goals.current_key())
		brain.goal = ""
	else:
		brain.route.set_path(path)
