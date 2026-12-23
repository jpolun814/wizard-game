class_name MovePlan
extends RefCounted

## The cheapest way from one place to another, by foot and by whatever the wizard's spells do to a
## body (docs/handoff/23_movement_planning.md, section 2C). One search, over places to
## stand and places it would hang in the air for a moment. The price of everything is seconds: the
## going, the drawing of a stroke, the stamina (the seconds it takes to come back).
## It reads what a spell does from the spell's own data (`Spell.effect_of`) and knows none by name;
## what it cannot use is not offered. It is worked on a little at a time (`work`).

const CLEAR := 40.0                     # pixels over a ledge that it climbs before it lets go
const CLIMB_SPEED := VineHold.CLIMB_SPEED
# a mean stay and a mean swing: how long it expects to wait
const STAIR_WAIT := (SwingStair.HOLD_LEAST + SwingStair.HOLD_MOST + SwingStair.SWING_LEAST
	+ SwingStair.SWING_MOST) * 0.5
const FLOOR_TILES := MoveMap.TILE
# seconds after it could first cast in the air that it thinks of doing it
const AIR_CASTS := [0.0, 0.2, 0.4]
# effort (see work) for each simulated step of a flight: one place's worth for about 10 steps (about
# a sixth of a second of flight)
const FLIGHT_STEP_EFFORT := 0.1
const FLY_MOST := 7.0                   # seconds of a flight it thinks ahead
# the slants of a stroke it thinks of (degrees, below 0 is up)
const STEEPS := [0.0, -20.0, -40.0, -55.0, 25.0]
const THROWS := [-90.0, -65.0, -45.0]
const SETTLE := 0.15                    # seconds to come to rest before a stroke on the ground
const RIDE_MOST := 44                   # columns of water it thinks of going over at once
# pixels of floor it lays at a time: what it can draw of it on its screen
const LAID_AT_ONCE := 260.0
const RIDE_FROM := 3                    # columns from the water's edge it sets out
# degrees a slab is leaned: as steep as a body walks up, and near enough level
const TILTS: Array[float] = [-36.0, -6.0]
const FOOT_AHEAD := 10.0
const STEP_UP := 112.0                  # pixels: a step no higher than this is hopped up onto
const SIGHT := 420.0                    # how far off it draws a thing where it wants it
const STATE_BITS := 6
# how many things in the way it bears in mind that it might put an end to
const PERILS_MOST := 6
# columns: it thinks of its spells when what is in the way is this near
const NEAR_PERIL := 9
const WADE_LEAP := 2                    # columns a body can leap out of what slows it
# a walk this many times the straight line is a long way round
const SHORT_WALK := 1.6
# pixels a second still rising when it takes the jump in the air
const AT_THE_TOP := 20.0
# how many places it looks out from for a shortcut, where it could walk
const SHORTCUT_PLACES := 60
# weighted A*: it leans on the guess of what is left, for far less searching; the guess may
# overshoot, so no bound on the way found is claimed (a computing budget;
# https://en.wikipedia.org/wiki/A*_search_algorithm#Bounded_relaxation)
const GREED := 1.3
# about how fast spells take a wizard up, all told, in pixels a second (only a guess to steer the
# search by)
const UP_PACE := 190.0
# rows: and at every so many, whether or not there is a ledge
const LEAN_EVERY := 3
const LEAN_WITHIN := 8                  # columns from which a floor overhead may be leaned over to

var map: MoveMap
var goal := Vector2i.ZERO
var found := false
var finished := false
var places := 0                    # how many it has looked out from
var flights := 0
# how much work it has done (see work). A float: a flight's steps are fractions of a unit, which an
# int drops (docs/handoff/30_jungle_lag.md)
var effort := 0.0
var most_places := 4000

var _keep := 0.0                   # stamina it would rather not go under
var _most := Wizard.MAX_STAMINA
var _fallen := {}   # leaps it has fallen short of (see BrainTravel.leap_again)
# casts that did not carry it where it reckoned (see cast_key): it does not trust to them again
var _failed := {}
var _knows := Callable()           # whether it has seen a tile
# what standing on a tile costs, in seconds (thorns, lava), where that is asked
var _price := Callable()
var _pace := Wizard.SPEED
var _per_harm := 0.0          # seconds a point of its own strength is worth
var _stamina_price := Callable()  # what spending so much stamina costs, in points
var _reads := Callable()          # whether the game reads a stroke as the spell it was meant for
var _silences: Array = []          # the rings it knows of where nothing can be cast
var _middle := Vector2.ZERO        # from a body's feet to where it casts from
# [spell, the angles of the middle and the end of a dragged stroke] -> that, remembered
var _read := {}
var _worth := 1.0
# what the thinking about the things in the way keeps (see PlanPerils)
# the spell tables, filled once from the spells held (see PlanSpells)
var _spells: PlanSpells
var _peril: PlanPerils  # set first in _init, once the states exist
var _sink: Array[PlanEdge] = []
# the flights of the edge being worked out, queued to run one at a time (see _edge_job)
var _defer: Array[Callable] = []
var _deferring := false
# what is still to be thought of from the place it looks out from, so that a moment's work is never
# long
var _todo: Array[Callable] = []
var _carry_names := ""
var _heap: Array[PlanPlace] = []
var _ranks := PackedFloat32Array()
var _best := {}                    # key -> the PlanPlace
var _end: PlanPlace
var _from := Vector2i.ZERO
var _foot := false
var _foot_end: PlanPlace
var _ceiling := INF                # what it costs on foot: nothing dearer is worth a look
var _walk: MovePlan                # the same question on foot alone, asked first


## kit: {"spells": the Spells held, "stamina", "most", "keep", "pace", "draw": seconds to draw a
## spell (Callable(Spell) -> float), "knows": Callable(tile) -> bool, "price": Callable(tile) ->
## float}
func _init(over: MoveMap, from: Vector2i, to: Vector2i, kit: Dictionary) -> void:
	_spells = PlanSpells.new()
	_peril = PlanPerils.new(_spells.states)
	map = over
	goal = to
	_from = from
	_keep = kit.get("keep", 0.0)
	_most = kit.get("most", Wizard.MAX_STAMINA)
	_failed = kit.get("failed", {})
	_fallen = kit.get("fallen", {})
	_knows = kit.get("knows", Callable())
	_price = kit.get("price", Callable())
	_worth = kit.get("worth", 1.0)
	_per_harm = 1.0 / maxf(float(kit.get("second", BrainPriors.num("harm_rate"))), 0.001)
	_stamina_price = kit.get("stamina_price", Callable())
	_reads = kit.get("reads", Callable())
	_silences = kit.get("silences", [])
	_middle = kit.get("middle", Vector2.ZERO)
	_peril.bear_in_mind(kit.get("perils", []), from, goal)
	_pace = kit.get("pace", Wizard.SPEED)
	_spells.learn(kit.get("spells", []), kit.get("draw", func(_spell: Spell) -> float: return 0.5),
		_keep, _most, _pace, kit.get("levels", {}))
	for move in _spells.carries:
		_carry_names += "+" + PlanWays.id_of(move)
	var start := PlanPlace.new()
	start.tile = from
	start.key = _key(from, false, 0)
	start.left = kit.get("stamina", _most)
	start.ends.resize(_spells.states.size())
	_best[start.key] = start
	_push(start)
	if (not (_spells.carries.is_empty() and _spells.launches.is_empty() and _spells.states.is_empty()
			and _spells.climbs.is_empty()
			and _spells.touches.is_empty() and _spells.rides.is_empty() and _spells.stands.is_empty())):
		var bare := kit.duplicate()
		bare["spells"] = []
		_walk = MovePlan.new(over, from, to, bare)


## Up onto what a spell leaves to stand on, and a leap from there.
func _stand_on(body: MoveBody, stand: Dictionary) -> void:
	for dir: int in [1, -1]:
		for tilt: float in (TILTS if stand.has("long") else [0.0]):
			var foot := body.at
			var tip := Vector2.ZERO
			var way := Vector2(dir, 0.0)
			if stand.has("long"):
				way = Vector2.from_angle(deg_to_rad(tilt)) * Vector2(dir, 1.0)
				foot = body.at + Vector2(dir * FOOT_AHEAD, 4.0)
				if not map.solid_at(foot + Vector2(0.0, 12.0)) or not map.solid_at(foot + Vector2(dir * 60.0,
					12.0)):
					continue  # (it stands on the ground)
				tip = foot + way * float(stand["long"]) + Vector2(-dir * 14.0, -float(stand["half"]))
			else:
				var ledge: Array = stand["ledge"]
				tip = body.at + Vector2((float(ledge[1]) + float(ledge[2])) * 0.5 - dir * 0.0, -float(ledge[0]))
				if dir < 0:
					tip.x = body.at.x + (float(ledge[1]) + float(ledge[2])) * 0.5
			if not _open(body.at, tip):
				continue
			var up := body.copy()
			up.at = tip
			up.grounded = true
			var lead := (float(stand["draw"]) + SETTLE + float(stand["after"]) + absf(tip.x - body.at.x)
				/ up.pace + (0.5 if stand.has("ledge") else 0.2))
			var cast := {"spell": stand["spell"], "way": way, "far": 0.0, "at": body.at, "when": 0.0,
				"tip": tip - body.at, "after": stand["after"]}
			if stand.has("long"):
				cast["foot"] = foot - body.at
				cast["long"] = stand["long"]
			up.jump()
			up.air_x = dir * up.pace
			_fly(up, float(dir), [cast], [{"dir": float(dir), "from": lead, "lead": lead}], lead,
				float(stand["cost"]) + Wizard.JUMP_COST, true)


## Whether a body can go up in a straight line from one place to another: nothing solid in the way
## of its feet, middle or head.
func _open(from: Vector2, to: Vector2) -> bool:
	for up: float in [-14.0, -34.0, -56.0]:
		if not _clear(from + Vector2(0.0, up), to + Vector2(0.0, up)):
			return false
	return true


## Along the top of water to the bank at the far side: on a wave that carries it, or on a floor laid
## there.
func _ride(here: PlanPlace, ride: Dictionary) -> void:
	for dir: int in [1, -1]:
		var row := here.tile.y
		# a ride over water keeps a margin of 0.8 of its reach; over dry ground the wave takes its whole
		# reach (it cannot be stopped early), and only a wall ends it early (see below)
		var margin := 0.8 if ride["laid"] else 1.0
		var most := int(float(ride["speed"]) * float(ride["lasts"]) * margin / MoveMap.TILE)
		var wet_from := INF
		var wet_to := INF
		var level := 0.0
		# the ground under each column walked so far: index k is column k (index 0 is here)
		var tiles: Array[Vector2i] = [here.tile]
		var ys: Array[float] = [MoveMap.feet(here.tile).y]
		var reads := int(float(ride.get("reads", 0.0)) / MoveMap.TILE)  # columns the wave reads ahead
		var dry_k := 0  # the last column a ride over no water reaches
		for k in range(1, mini(most, RIDE_MOST)):
			var x := here.tile.x + dir * k
			var mid := (x + 0.5) * MoveMap.TILE
			var feet := MoveMap.feet(Vector2i(x, row)).y
			var top := INF
			for water in _peril.waters:
				if not is_instance_valid(water):
					continue
				var box: Rect2 = water.peril_box()
				if mid > box.position.x and mid < box.end.x:
					var at: float = water.surface_at(mid)
					if at > feet - 10.0 and at < feet + 52.0:
						top = minf(top, at)
			var dry := WorldNav.NONE
			for dy in [0, -1, 1]:
				var tile := Vector2i(x, row + dy)
				if map.can_stand(tile) and MoveMap.feet(tile).y <= top + 6.0:
					dry = tile
					break
			if dry != WorldNav.NONE:
				if wet_from == INF and not ride["laid"]:
					# over dry ground the wave goes on until the slope it reads ahead would break it
					tiles.append(dry)
					ys.append(MoveMap.feet(dry).y)
					row = dry.y
					if reads > 0 and k >= reads:
						var rise := ys[k - reads] - ys[k]  # (y grows downward: a rise ahead is a drop here)
						if rise / (reads * MoveMap.TILE) >= float(ride["steep"]):
							dry_k = k - reads  # the wave breaks on the slope it reads: it stops where it sees it
							break
					dry_k = k
					continue
				row = dry.y
				if wet_from < INF:
					var leg := PlanLeg.new()
					leg.kind = "ride"
					leg.to = dry
					leg.seconds = (float(ride["draw"]) + SETTLE + (0.5 if ride["laid"] else 0.0) + k * MoveMap.TILE
							/ float(ride["speed"]))
					var cast := {"spell": ride["spell"], "way": Vector2(dir, 0.0), "far": 0.0,
						"at": MoveMap.feet(here.tile), "when": 0.0}
					if ride["laid"]:
						var a := minf(wet_from, wet_to) - MoveMap.TILE
						cast["after"] = ride["after"]
						cast["wide"] = ride["wide"]  # (a floor in pieces may end a piece short)
						cast["span"] = Rect2(a, level, absf(wet_to - wet_from) + 2.0 * MoveMap.TILE, 8.0)
					leg.casts.append(cast)
					leg.holds.append({"dir": float(dir), "from": 0.0})
					var dear: float = ride["cost"]
					if ride["laid"]:  # a stretch at a time, as much as it can draw at once
						var stretches := ceilf((cast["span"] as Rect2).size.x / LAID_AT_ONCE)
						var long := minf((cast["span"] as Rect2).size.x, LAID_AT_ONCE)
						dear = float(ride["spell"].cost_at({"line": PackedVector2Array([Vector2.ZERO,
							Vector2(long, 0.0)]), "length": long, "rect": Rect2(0.0, 0.0, long, 8.0),
							"radius": long * 0.5}, int(ride.get("level", 1)))) * stretches
						leg.seconds += (stretches - 1.0) * (float(ride["draw"]) + 0.6)
					_come(here, dry, null, leg, leg.seconds, dear, here.buffs)
					break
			elif top < INF and not map.solid(Vector2i(x, row)) and bool(ride["floats"]):
				# (only a spell that floats can cross water)
				if wet_from == INF:
					if k > RIDE_FROM:
						dry_k = 0  # (it walks up to the water first; a dry leg here would end at the edge, not past the water)
						break
					wet_from = mid
					level = top
				wet_to = mid
			else:
				# a wall: the wave reads it `reads` columns ahead and breaks there; a pit ends the
				# ride where it is (conservative: the real wave may run out over a gap)
				if wet_from == INF and not ride["laid"] and reads > 0 and (map.solid(Vector2i(x, row))
						or map.solid(Vector2i(x, row - 1))):
					dry_k = maxi(0, mini(dry_k, k - reads))
				break
		if wet_from == INF and dry_k >= 1 and not ride["laid"]:
			_dry_ride(here, ride, dir, tiles[dry_k], dry_k)


## One ride over dry ground, from here to where the wave stops: `k` tiles along, at `to`. It
## takes the draw, the settle, and the time the wave needs to cover the tiles.
func _dry_ride(here: PlanPlace, ride: Dictionary, dir: int, to: Vector2i, k: int) -> void:
	var leg := PlanLeg.new()
	leg.kind = "ride"
	leg.to = to
	leg.seconds = float(ride["draw"]) + SETTLE + k * MoveMap.TILE / float(ride["speed"])
	var cast := {"spell": ride["spell"], "way": Vector2(dir, 0.0), "far": 0.0,
		"at": MoveMap.feet(here.tile), "when": 0.0}
	leg.casts.append(cast)
	leg.holds.append({"dir": float(dir), "from": 0.0})
	_come(here, to, null, leg, leg.seconds, float(ride["cost"]), here.buffs)


## Whether there is a way on foot alone, over ground that costs nothing: then spells are only a
## shortcut, and it does not look long for one.
func on_foot() -> bool:
	return _foot


## Goes on searching for so much work. Work is counted, not timed, so that a game comes out the same
## on a quick machine and a slow one. Measured 2026-12-05 (headless,
## docs/handoff/30_jungle_lag.md): about 40 to 47 units are a millisecond's, so a budget of 60 is
## about a millisecond and a half. Flights are charged in the same units now.
## True when it has done.
func work(budget := 1 << 40) -> bool:
	var until := effort + budget
	if _walk != null:
		var before := _walk.effort
		var walked := _walk.work(budget)
		effort += _walk.effort - before
		if not walked:
			return false
		_foot = _walk.found and _walk._end.hurt <= 0.0
		# (a long way round, or a wait, is worth a better look)
		if (_foot and _walk.cost() < Vector2(goal - _from).length() * MoveMap.TILE / _pace * SHORT_WALK
				+ 1.0):
			most_places = mini(most_places, SHORTCUT_PLACES)
		_ceiling = _walk.cost()
		if effort >= until:
			_walk_over()
			return finished
		_walk_over()
	while not finished:
		if not _todo.is_empty():
			(_todo.pop_back() as Callable).call()
			effort += 1
			if effort >= until:
				break
			continue
		if _heap.is_empty() or places >= most_places:
			finished = true
			if _foot_end != null and not found and _ceiling < INF:  # no shortcut was come upon: it walks
				found = true
				_end = _foot_end
			break
		var here := _pop()
		if here.done:
			continue
		here.done = true
		if here.body == null and here.tile == goal:
			_end = here
			found = true
			finished = true
			break
		places += 1
		effort += 1
		if here.body == null:
			_from_ground(here)
		else:
			_from_air(here)
		if effort >= until:
			break
	return finished


## The way that was found, from its beginning.
func legs() -> Array[PlanLeg]:
	var out: Array[PlanLeg] = []
	var here := _end
	while here != null and here.leg != null:
		out.push_front(here.leg)
		here = here.parent
	return out


func cost() -> float:
	return _end.price if _end != null else INF


# --- looking out from a place
# --------------------------------------------------------------------------------------------

func _from_ground(here: PlanPlace) -> void:
	var walk := _walk_speed(here)
	var free := _peril.jumps_from(here.tile, here.buffs)
	var pace := _peril.pace_on(here.tile, here.buffs)
	for to in map.steps(here.tile):
		var across := absi(to.x - here.tile.x)
		var rise := here.tile.y - to.y
		var climbs := map.climbs(here.tile, to)
		var jumps := not climbs and (across >= 2 or rise >= 2)
		if jumps and (here.left < Wizard.JUMP_COST or not free or (pace < 1.0 and across > WADE_LEAP)):
			# (what slows a body slows its leap: in it, a body wades, and hops up onto what is beside it)
			continue
		var seconds := Vector2(to - here.tile).length() * MoveMap.TILE / walk
		if climbs:
			seconds = absf(rise) * MoveMap.TILE / CLIMB_SPEED if across <= 2 else seconds + STAIR_WAIT
		var leg := PlanLeg.new()
		leg.kind = "jump" if jumps else "walk"
		leg.to = to
		leg.seconds = seconds
		var toll := _peril.toll(to, seconds if not jumps or pace < 1.0 else 0.3, here.buffs)
		leg.hurt = toll.y + _peril.after(here.tile, to, here.buffs)
		leg.seconds += toll.x
		_come(here, to, null, leg, seconds + toll.x , Wizard.JUMP_COST if jumps else 0.0, here.buffs)
	if (_spells.carries.is_empty() and _spells.launches.is_empty() and _spells.states.is_empty()
			and _spells.climbs.is_empty()
			and _spells.touches.is_empty() and _spells.rides.is_empty() and _spells.stands.is_empty()):
		return
	var near := _peril.near(here.tile, here.buffs)
	if near:
		_undo(here)
	for ride in _spells.rides:  # (a ride over dry ground is a way to go, not only an escape)
		if near or not ride["laid"]:
			_ride(here, ride)
	if not near and not map.turns(here.tile,
		9 if not _spells.stands.is_empty() else (6 if not _spells.carries.is_empty() else 3)):
		return
	if not _peril.on(here.tile).is_empty() and _peril.toll(here.tile, 1.0, here.buffs).y > 0.0:
		return  # (no one stands in it to draw)
	for k in _spells.states.size():
		if here.buffs & (1 << k) == 0:
			_put_on(here, k)
	for move in _spells.carries:
		_think(here, PlanWays.id_of(move),
			func() -> void: _carry_on(_standing(here), move, [], [], 0.0, SETTLE))
	for move in _spells.launches:
		for way in PlanWays.launch_ways(move["effect"]):
			_think(here, "%s %s %s" % [PlanWays.id_of(move), _carry_names, way],
				func() -> void: _launch(here.tile, _standing(here), move, way))
	for move in _spells.climbs:
		_think(here, PlanWays.id_of(move), func() -> void: _climb(_standing(here), move))
	for stand in _spells.stands:
		_think(here, "stand %s" % stand["spell"].spell_name,
			func() -> void: _stand_on(_standing(here), stand))
	if not _spells.carries.is_empty() or here.buffs != 0:
		for dir: float in [1.0, -1.0]:
			_think(here, "leap%d %s" % [int(dir), _carry_names], func() -> void: _leap(_standing(here), dir))


func _from_air(here: PlanPlace) -> void:
	for dir: float in [1.0, -1.0, 0.0]:
		_think(here, "hang%d %s" % [int(dir), _carry_names], func() -> void: _drop(here.body.copy(), dir))


func _drop(body: MoveBody, dir: float) -> void:
	body.map = map
	_fly(body, dir, [], [{"dir": dir, "from": 0.0}], 0.0, 0.0, true)


func _leap(leap: MoveBody, dir: float) -> void:
	leap.jump()
	leap.air_x = dir * leap.pace
	var hold := {"dir": dir, "from": 0.0, "leap": true}
	if leap.again > 0.0:
		hold["double"] = true
	_fly(leap, dir, [], [hold], 0.0, Wizard.JUMP_COST, true)


func _think(here: PlanPlace, what: String, work_out: Callable) -> void:
	_todo.append(func() -> void: _edge_job(here, what, work_out))


## What is to be had from a place, worked out the first time anyone asks. The work is done a piece
## at a time (see _edge_job).
func _edge_key(here: PlanPlace, what: String) -> String:
	var states := ""
	for k in _spells.states.size():
		if here.buffs & (1 << k) != 0:
			states += String(_spells.states[k]["state"])
	return "%d %s %s %d" % [(here.key >> 12) if here.body != null else map.id(here.tile) * 2, what,
		states, int(_pace)]


## One edge's work, in pieces. Its flights (see _fly) are each a piece of work of their own, so the
## budget (see work) is checked between them,
## and not only after the whole of a move's flights: a move that tries many flights was once a
## frame's worth of thinking all at once. The flights
## run in the order they were asked for, so the edges come out as they always did.
func _edge_job(here: PlanPlace, what: String, work_out: Callable) -> void:
	var key := _edge_key(here, what)
	if map.edges.has(key):
		_take(here, map.edges[key])
		return
	_sink = []
	_defer = []
	_deferring = true
	work_out.call()
	_deferring = false
	var sink := _sink
	var pieces := _defer
	_defer = []
	_todo.append(func() -> void:
		map.edges[key] = sink
		_take(here, sink))  # (the last piece: the edge is complete, and taken up)
	for k in range(pieces.size() - 1, -1, -1):
		_todo.append(pieces[k])  # (the queue is last in, first out: the first flight is the next to run)


func _take(here: PlanPlace, edges: Array) -> void:
	for edge: PlanEdge in edges:
		if (not _failed.is_empty()
				and edge.leg.casts.any(func(cast: Dictionary) -> bool:
					return _failed.has(PlanWays.cast_key(cast)))):
			continue
		_come(here, edge.to, edge.body, edge.leg, edge.seconds, edge.spent, here.buffs)


func _emit(to: Vector2i, body: MoveBody, leg: PlanLeg, spent: float) -> void:
	var edge := PlanEdge.new()
	edge.to = to
	edge.body = body
	if body != null:
		body.map = null  # (it is kept on the map: holding it too, neither would ever be let go)
	edge.leg = leg
	edge.seconds = leg.seconds
	edge.spent = spent
	_sink.append(edge)


## Puts an end to what is in the way with whatever it holds that does, from where it stands.
func _undo(here: PlanPlace) -> void:
	var feet := MoveMap.feet(here.tile)
	var eye := feet + Vector2(0.0, -40.0)
	for k in mini(_peril.items.size(), PERILS_MOST):
		var bit := 1 << (STATE_BITS + k)
		if here.buffs & bit != 0 or not is_instance_valid(_peril.items[k]["node"]):
			continue
		var box: Rect2 = _peril.items[k]["box"]
		var near := Vector2(clampf(feet.x, box.position.x, box.end.x),
			clampf(feet.y - 10.0, box.position.y, box.end.y))
		var at := near + Vector2(signf(near.x - feet.x) * minf(box.size.x * 0.5, 40.0), 0.0)
		if _peril.items[k]["middle"]:
			at.x = box.get_center().x
		var off := at.distance_to(eye) if _peril.items[k]["middle"] else near.distance_to(eye)
		if off < 60.0 or absf(near.x - feet.x) < 30.0:
			continue
		for touch in _spells.touches:
			if (off > float(touch["reach"]) - 20.0
					or not PlanWays.has_any(touch["made_of"], _peril.items[k]["undone"])):
				continue
			if touch["where"] != "place" and not _clear(eye, near + Vector2(0.0, -8.0)):
				continue
			if touch["spell"].targeting == "pointed" and not _read_pointed(touch["spell"],
				(at - eye).angle()):
				continue  # (a shape turned to point there would be taken for something else)
			var leg := PlanLeg.new()
			leg.kind = "undo"
			leg.to = here.tile
			leg.undoes = _peril.items[k]["node"]
			leg.point = at
			var node: Object = _peril.items[k]["node"]
			leg.seconds = (float(touch["draw"]) + SETTLE
					+ (float(node.goes_in()) if node.has_method("goes_in") else 0.0))
			leg.casts.append({"spell": touch["spell"], "way": (leg.point - eye).normalized(), "far": 0.0,
				"at": feet, "when": 0.0})
			_come(here, here.tile, null, leg, leg.seconds, touch["cost"], here.buffs | bit)


func _clear(from: Vector2, to: Vector2) -> bool:
	var steps := maxi(1, int(from.distance_to(to) / 16.0))
	for k in steps + 1:
		if map.solid_at(from.lerp(to, float(k) / steps)):
			return false
	return true


## Puts a state on itself, standing.
func _put_on(here: PlanPlace, k: int) -> void:
	var move := _spells.states[k]
	var leg := PlanLeg.new()
	leg.kind = "fly"
	leg.to = here.tile
	leg.seconds = float(move["draw"]) + SETTLE
	leg.casts.append({"spell": move["spell"], "way": Vector2.ZERO, "far": 0.0,
		"at": MoveMap.feet(here.tile), "when": 0.0})
	_come(here, here.tile, null, leg, leg.seconds, move["cost"], here.buffs | (1 << k), k)


## Carried along a stroke, from the ground or the air. `seconds` is how long into the leg the stroke
## is begun. `drag` is how far the view moves by the middle
## and by the end of the stroke: a stroke drawn over a moving view goes where it ends up, not where
## the hand meant (see `Pen`).
func _carry_on(body: MoveBody, move: Dictionary, casts: Array, holds: Array, spent: float,
	seconds: float, drag: Array[Vector2] = []) -> void:
	var most: float = move["effect"]["most"]
	for far: float in ([most, most * 0.55] if body.grounded else [most]):
		for way: Vector2 in move["ways"]:
			if way.y > 0.0 and body.grounded:
				continue
			var goes := way * far
			if not drag.is_empty() and drag[1].length() >= 1.0 and move["spell"].gesture == "flick":
				if not _read_dragged(move["spell"], goes * 0.5 + drag[0], goes + drag[1]):
					continue
				goes += drag[1]
			var length := minf(goes.length(), most)
			var dear: float = move["spell"].cost_at({"length": length}, int(move.get("level", 1)))
			var ends := body.copy()
			ends.carried(goes.normalized(), length)
			if ends.at.distance_to(body.at) < 40.0:
				continue
			ends.grounded = false
			var leg := PlanLeg.new()
			leg.kind = "fly"
			leg.to = ends.tile()
			leg.hangs = true
			leg.seconds = seconds + float(move["draw"])
			leg.holds.assign(holds)
			leg.casts.assign(casts)
			leg.casts.append({"spell": move["spell"], "way": way, "far": far, "at": body.at,
				"when": seconds})
			_emit(ends.tile(), ends, leg, spent + dear)


## Whether the game would read a spell's shape turned to point a way as that spell (asked once for
## each two degrees).
func _read_pointed(spell: Spell, angle: float) -> bool:
	if not _reads.is_valid():
		return true
	var key := [spell.spell_name, "turned", roundi(rad_to_deg(angle) * 0.5)]
	if not _read.has(key):
		var shape := GestureTemplates.preview_points(spell.gesture)
		var turn := angle - (shape[shape.size() - 1] - shape[0]).angle()
		var drawn := PackedVector2Array()
		for point in shape:
			drawn.append((point - shape[0]).rotated(turn))
		_read[key] = _reads.call(spell.spell_name, spell.buttons, BrainStrokes.densify(drawn))
	return _read[key]


## Whether the game would read a straight stroke bent through `middle` to `end` as the spell (asked
## once for each pair of angles, to two degrees).
func _read_dragged(spell: Spell, middle: Vector2, end: Vector2) -> bool:
	if not _reads.is_valid():
		return true
	return DragReads.reads(spell.spell_name, DragReads.shape(middle, end))


## Cast where it stands, and then up: it may lean either way at any height on the way, or at the
## top.
func _launch(tile: Vector2i, body: MoveBody, move: Dictionary, along: Vector2) -> void:
	var effect: Dictionary = move["effect"]
	for way: Vector2 in [along]:
		var up := body.copy()
		match String(effect["do"]):
			"drive":
				up.driven(effect)
			"lift":
				up.lifts = up.lifts.duplicate()
				up.lifts.append({"at": up.at, "lift": effect})
			"throw":
				var begins := up.time + float(effect.get("after", 0.0))
				up.jets.append({"at": up.at, "throw": effect, "way": way, "from": begins,
					"to": begins + float(effect.get("for", 0.1)), "next": 0.0})
		var lead := float(move["draw"]) + SETTLE
		var casts := [{"spell": move["spell"], "way": way, "far": 0.0, "at": body.at, "when": 0.0,
			"chancy": effect.has("aside")}]
		if absf(way.x) > 0.01:  # thrown to a side: it leans that way, or not
			_fly(up.copy(), signf(way.x), casts, [{"dir": signf(way.x), "from": lead, "lead": lead}], lead,
				move["cost"], true)
			continue
		var from_y := up.at.y
		var rows := {}  # dir -> the heights (in rows) at which to lean that way
		for dir: int in [1, -1]:
			rows[dir] = map.ledges(tile, dir, LEAN_WITHIN, 24)
			for rise in range(LEAN_EVERY, 25, LEAN_EVERY):
				if not rows[dir].has(rise):
					rows[dir].append(rise)
		var left := false
		var began := up.time
		while up.time - began < FLY_MOST:
			up.tick(0.0)
			if not up.grounded:
				left = true
			var rising := from_y - up.at.y
			var top := left and up.speed_y >= 0.0 and up.drive.is_empty()
			if left:
				var since := up.time - began
				for dir: int in [1, -1]:
					var leans := top
					for k in range(rows[dir].size() - 1, -1, -1):
						if rising >= rows[dir][k] * MoveMap.TILE + 4.0:
							rows[dir].remove_at(k)
							leans = true
					if leans:
						_fly(up.copy(), float(dir), casts,
							[{"dir": float(dir), "from": lead + since, "rise": rising, "lead": lead}], lead + since,
							move["cost"], top)
			if top or (left and up.grounded):
				break
			if up.at.y < -100000.0:
				break


## Up what a spell leaves to climb, and off it either way.
func _climb(body: MoveBody, move: Dictionary) -> void:
	var effect: Dictionary = move["effect"]
	var rise := 2.0 * MoveMap.TILE + CLEAR
	while rise <= float(effect["most"]):
		var up := body.copy()
		up.at.y -= rise
		if map.solid_span(up.at.x, up.at.y - MoveBody.TALL, up.at.y):
			break
		up.grounded = false
		var since := rise / CLIMB_SPEED + 0.6  # (it grows first)
		var lead := float(move["draw"]) + SETTLE + since
		for dir: float in [1.0, -1.0]:
			_fly(up.copy(), dir,
				[{"spell": move["spell"], "way": Vector2.UP, "far": rise, "at": body.at, "when": 0.0}],
				[{"dir": dir, "from": lead, "climb": rise, "lead": lead}], lead, move["cost"], false)
		rise += 2.0 * MoveMap.TILE


## A flight, holding one way, from here to where it lands; where `may_cast`, it also thinks of being
## carried on from the air.
## A flight: queued while an edge is being worked out (see _edge_job), run at once otherwise.
func _fly(body: MoveBody, dir: float, casts: Array, holds: Array, seconds: float, spent: float,
	may_cast: bool) -> void:
	if _deferring:
		_defer.append(_fly_now.bind(body, dir, casts, holds, seconds, spent, may_cast))
		return
	_fly_now(body, dir, casts, holds, seconds, spent, may_cast)


## The flight itself: simulated a step at a time, and every step is work (see FLIGHT_STEP_EFFORT).
func _fly_now(body: MoveBody, dir: float, casts: Array, holds: Array, seconds: float, spent: float,
	may_cast: bool) -> void:
	flights += 1
	effort += 2
	var began := body.time
	var marks: Array[float] = []
	var draw := 0.0
	var pieces: Array[float] = []      # the moments at which it looks where its view has got to
	var view_at := {}                  # the moment a stroke would begin -> where the view was
	if may_cast and not _spells.carries.is_empty():
		draw = _spells.carries[0]["draw"]
		for wait: float in AIR_CASTS:
			marks.append(wait + draw)
		if body.speed_y < 0.0:
			marks.append(maxf(-body.speed_y / map.gravity, draw))  # at the top of it
		for mark in marks:
			for k in 5:
				pieces.append(mark - draw + draw * 0.25 * k)
		pieces.sort()
		body.look(0.0)
		view_at[0.0] = body.view
	var still := 0
	while body.time - began < FLY_MOST:
		var was := body.at
		var clock := body.time
		if body.drive.is_empty() and body.lifts.is_empty() and body.jets.is_empty():
			var next := began + FLY_MOST
			while not pieces.is_empty() and began + pieces[0] <= body.time + 0.001:
				pieces.pop_front()
			if not pieces.is_empty():
				next = minf(next, began + pieces[0])
			var before := body.time
			if body.again > 0.0:
				next = minf(next, body.time + maxf((-body.speed_y - AT_THE_TOP) / map.gravity, MoveBody.STEP))
			body.fly(dir, next)
			# the jump in the air, at the top of the first
			if body.again > 0.0 and not body.grounded and body.speed_y > -AT_THE_TOP:
				body.jump(body.again)
				body.again = 0.0
			body.look(body.time - before)
			still = 0
		else:
			body.tick(dir)
			body.leave_behind(dir)
		# a flight is simulated a step at a time: each step is work, so a long one cannot pass as a few
		# places
		effort += (body.time - clock) / MoveBody.STEP * FLIGHT_STEP_EFFORT
		var since := body.time - began
		if (body.grounded and (body.speed_y == 0.0) and since > 0.05 and body.shove.y >= 0.0
				and body.drive.is_empty()):
			var tile := body.tile()
			if not map.can_stand(tile):
				for off: Vector2i in [Vector2i(0, -1), Vector2i(signi(int(dir)), 0),
					Vector2i(-signi(int(dir)), 0), Vector2i(0, 1)]:
					if map.can_stand(tile + off):
						tile += off
						break
			if map.can_stand(tile):
				var leg := PlanLeg.new()
				leg.kind = "fly"
				leg.to = tile
				leg.seconds = seconds + since
				leg.casts.assign(casts)
				leg.holds.assign(holds)
				leg.chancy = not casts.is_empty() and casts[0].get("chancy", false)
				_emit(tile, null, leg, spent)
			return
		if body.at.y > map.bottom_y():
			return
		still = still + 1 if body.at.distance_squared_to(was) < 0.01 else 0
		if still > 90:
			return
		if not marks.is_empty():
			view_at[since] = body.view
		for k in range(marks.size() - 1, -1, -1):
			if since >= marks[k] - 0.009:
				var begins := marks[k] - draw
				marks.remove_at(k)
				var from := PlanWays.view_then(view_at, begins)
				if not _steady(from, body.view):
					continue
				var drag: Array[Vector2] = [PlanWays.view_then(view_at, begins + draw * 0.5) - from,
					body.view - from]
				for move in _spells.carries:
					_carry_on(body, move, casts, holds, spent, seconds + since - float(move["draw"]), drag)


## Whether a stroke begun with the view at one place and ended with it at another keeps its shape
## (BrainHand.drag_ok: how much each shape stands has been measured).
func _steady(from: Vector2, to: Vector2) -> bool:
	var stands: Dictionary = BrainStrokes.drift_table().get(_spells.carries[0]["spell"].spell_name, {})
	if not stands.has("right"):
		return true
	var slide := to - from
	return (
		absf(slide.x) <= float(stands["right"] if slide.x >= 0.0 else stands["left"])
		* BrainHand.DRAG_MARGIN
		and absf(slide.y) <= float(stands["down"] if slide.y >= 0.0 else stands["up"])
		* BrainHand.DRAG_MARGIN
	)


# --- the search's own
# --------------------------------------------------------------------------------------------------

func _walk_speed(here: PlanPlace) -> float:
	return _pace * _pace_of(here.buffs)


func _pace_of(buffs: int) -> float:
	var share := 1.0
	for k in _spells.states.size():
		if buffs & (1 << k) != 0:
			share *= BodyStates.pace(_spells.states[k]["state"])
	return share


func _standing(here: PlanPlace) -> MoveBody:
	var body := MoveBody.new()
	body.map = map
	body.at = MoveMap.feet(here.tile)
	body.grounded = true
	# (what slows a body slows what it does from there)
	body.pace = _walk_speed(here) * _peril.pace_on(here.tile, here.buffs)
	for k in _spells.states.size():
		if here.buffs & (1 << k) != 0:
			body.fall_most = minf(body.fall_most, BodyStates.fall(_spells.states[k]["state"]))
			var state: String = _spells.states[k]["state"]
			body.again = maxf(body.again, float(BodyStates.TABLE[state].get("air_jump", 0.0)))
	return body


func _key(tile: Vector2i, hangs: bool, buffs: int) -> int:
	if hangs:  # (a body in the air is much the same a tile off)
		tile = Vector2i(tile.x & ~1, tile.y & ~1)
	return (map.id(tile) * 2 + int(hangs)) * 4096 + buffs


## Whether a place is worth weighing at all: not in a ring of silence, not off
## the ground it can stand on, and not a place it knows is closed.
func _can_weigh(leg: PlanLeg, tile: Vector2i, body: MoveBody) -> bool:
	if (not _silences.is_empty() and leg.casts.any(func(cast: Dictionary) -> bool:
			return PlanWays.muted((cast["at"] as Vector2) + _middle, _silences))):
		# (asked here and not where the ways are worked out: those are kept for every wizard, and a ring
		# comes and goes)
		return false
	if body == null and not map.can_stand(tile):
		return false
	if _knows.is_valid() and not _knows.call(tile):
		return false
	return true


func _come(here: PlanPlace, tile: Vector2i, body: MoveBody, leg: PlanLeg, seconds: float,
		spent: float, buffs: int, put_on := -1) -> void:
	# each candidate it weighs is work (about 25 microseconds): the budget in work counts these, so a
	# frame's thinking is bounded by its time, not by how many places it happened to open
	effort += 1
	if not _can_weigh(leg, tile, body):
		return
	# maximum stamina its casts take: that is health, and counts as harm, not as stamina that comes
	# back
	var paid := 0.0
	for cast: Dictionary in leg.casts:
		if (cast["spell"] as Spell).pays_max():
			paid += PlanSpells.dear_of(cast["spell"], int(cast.get("level", 1)))
	leg.spent = spent
	var price := here.price + seconds
	price += PlanWays.stamina_seconds(maxf(spent - paid, 0.0), _stamina_price, _per_harm)
	if body == null and _price.is_valid():
		price += _price.call(tile)
	var hurt := leg.hurt + paid
	# it comes down in it, and has to get out
	if body == null and leg.kind in ["fly", "ride"] and not _peril.items.is_empty():
		hurt = paid + _peril.toll(tile, 0.3, buffs).y + _peril.after(here.tile, tile, buffs)
		if leg.chancy and _peril.near(here.tile, here.buffs):
			hurt += _peril.worst()
	price += hurt * _per_harm
	# a move that comes off p of the time is expected to be tried 1 / p times
	price += seconds * (1.0 / BrainMoves.success(PlanWays.move_of(leg)) - 1.0)
	if leg.casts.is_empty():
		price += BrainTravel.leap_again(_fallen, here.tile, tile)
	if here.hurt + hurt > _most * _worth:
		return
	var clock := here.clock + seconds
	var ends := here.ends
	if put_on >= 0:
		ends = ends.duplicate()
		ends[put_on] = clock + float(_spells.states[put_on]["lasts"])
	for k in _spells.states.size():  # what has worn off by then
		if buffs & (1 << k) != 0 and ends[k] < clock:
			buffs &= ~(1 << k)
	if price >= _ceiling:
		return
	var key := _key(tile, body != null, buffs)
	var old: PlanPlace = _best.get(key)
	if old != null and (old.done or old.price <= price):
		return
	var place := PlanPlace.new()
	place.key = key
	place.tile = tile
	place.body = body
	place.buffs = buffs
	# (on the ground it can wait until it has enough: the waiting is in the price)
	place.left = maxf(here.left, spent + _keep if here.body == null else 0.0) - spent
	if place.left < 0.0:
		return
	place.price = price
	place.hurt = here.hurt + hurt
	place.clock = clock
	place.ends = ends
	place.parent = here
	place.leg = leg
	if old != null:
		old.done = true  # (the dearer way there is dropped when it comes up)
	_best[key] = place
	_push(place)


func _rank(place: PlanPlace) -> float:
	var off := Vector2(place.tile - goal).abs() * MoveMap.TILE
	return place.price + (off.x / _pace + off.y
		/ (UP_PACE if place.tile.y > goal.y else 700.0)) * GREED


func _walk_over() -> void:
	_foot_end = _walk._end
	_walk = null


func _push(place: PlanPlace) -> void:
	var rank := _rank(place)
	_heap.append(place)
	_ranks.append(rank)
	var k := _heap.size() - 1
	while k > 0:
		var up := (k - 1) >> 1
		if _ranks[up] <= rank:
			break
		_heap[k] = _heap[up]
		_ranks[k] = _ranks[up]
		k = up
	_heap[k] = place
	_ranks[k] = rank


func _pop() -> PlanPlace:
	var top := _heap[0]
	var last: PlanPlace = _heap.pop_back()
	var rank := _ranks[_ranks.size() - 1]
	_ranks.resize(_ranks.size() - 1)
	var size := _heap.size()
	if size > 0:
		var k := 0
		while true:
			var down := 2 * k + 1
			if down >= size:
				break
			if down + 1 < size and _ranks[down + 1] < _ranks[down]:
				down += 1
			if _ranks[down] >= rank:
				break
			_heap[k] = _heap[down]
			_ranks[k] = _ranks[down]
			k = down
		_heap[k] = last
		_ranks[k] = rank
	return top
