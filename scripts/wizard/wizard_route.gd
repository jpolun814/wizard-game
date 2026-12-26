class_name WizardRoute
extends RefCounted

## A wizard's way along a path of tiles from WorldNav: which way to walk, how fast, and when to
## jump, each frame. A tile in the path is a
## place to stand; the move between two of them is a walk (to the next column, level or a tile up),
## a fall off an edge, or a jump (up a wall,
## or across a gap), as Walkways describes them. A jump is made from the middle of the tile it
## starts from, flown across at the pace the body walks, and let go of where that brings it down on
## the middle of the next, as a person lets go of the key. When the wizard stops making headway the
## route says so, and the one who owns it finds another.

const TILE := float(ArenaGen.TILE)
const WALK := 300.0         # a wizard's walking speed
const JUMP_SPEED := 520.0   # how fast a jump leaves the ground, the same as the player's
const FALL_SPEED := 60.0   # how fast to drift across while falling
const LEAN := 10.0          # pixels past the middle of a tile that a jump aims at
const ARRIVE_X := 18.0      # how close to the middle of a tile counts as being at it
const RIDGE_OVER := 72.0  # and how far the ground there may be from the tile's floor
const ARRIVE_Y := 28.0
# a move up this many rows is a vine, or a stair if it goes as far across
const CLIMB_ROWS := 8

## True while it stands at the landing of a swinging stair, waiting for it to come.
var waiting_for_stair := false
## The two landings of the stair it waits at, {"from": tile, "to": tile}, while it waits (empty when
## it does not).
var waiting_way := {}


var _path: Array[Vector2i] = []
var _along := PackedFloat32Array()  # how far along the path each of its tiles is, in tiles
var _next := 0
var _stuck := 0.0
# tile -> times the way to it has been given up (see BrainMoves.wait); forgotten once it gets there
var _gave_up_route := {}
var _gave_up_stair := {}  # the same for the far landing of a swinging stair
var _best := INF
var _air_dir := 0.0
var _jumped := false  # this move's jump has been made, and its tile not come to yet
# the jump's own flight: from the take-off until the wizard next stands, wherever that is
var _flying := false
var _aloft := false   # and it has left the floor in that flight
var _short := false   # this jump has been recorded as fallen short
var _leap_for := 0.0  # seconds since it was made
var _hop := 0.0
# the landing it is crossing a swinging stair to: once begun, it is carried through whatever else
# the wizard decides
var _ride := WorldNav.NONE
var _ride_from := 0           # the row it began from
var _gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
var _ride_time := 0.0

var _body_id := 0
var _body: CharacterBody2D  # (the same body, for the recorder to find its world by)
var _answers := 0.0


## Sets out along a path (its first tile is where the wizard stands).
func set_path(path: Array[Vector2i]) -> void:
	_path = path
	_along.resize(path.size())
	for k in path.size():
		_along[k] = _along[k - 1] + Vector2(path[k] - path[k - 1]).length() if k > 0 else 0.0
	_next = 1
	_stuck = 0.0
	_best = INF
	_jumped = false
	_flying = false
	_short = false


func clear() -> void:
	_path = []
	_next = 0


## The tile a number of moves on from the one it is going to (0 is that one), or (-1, -1) when the
## path is not so long.
func ahead(moves: int) -> Vector2i:
	return _path[_next + moves] if _next + moves < _path.size() else WorldNav.NONE


## The last tile of the way, or NONE when there is none.
## The leap it was about to make is not made after all.
func hold_leap() -> void:
	_jumped = false
	_flying = false
	_short = false


## Where the leap it is at goes to.
func leap_to() -> Vector2i:
	return _path[_next] if _next < _path.size() else WorldNav.NONE


## Where the leap comes down that takes the way over this place, or WorldNav.NONE where it is gone
## over on foot (what lies on the ground under a leap is nothing to it).
func leap_over(x: float) -> Vector2i:
	var column := floori(x / TILE)
	for k in range(maxi(_next, 1), mini(_next + 8, _path.size())):
		var from := _path[k - 1]
		var to := _path[k]
		if absi(to.x - from.x) >= 2 and to.y - from.y < absi(to.x - from.x) and column > mini(from.x,
			to.x) and column < maxi(from.x, to.x):
			return to
	return WorldNav.NONE


func last() -> Vector2i:
	return _path[_path.size() - 1] if not _path.is_empty() else WorldNav.NONE


## True when there is no path, or the wizard has come to the end of it.
func done() -> bool:
	return _next >= _path.size()


## Where the route is now, for a report: the tile it is going to, and how many tiles it has left.
func status() -> String:
	if done():
		return "no route"
	return "from %s to %s, %d left, stuck %.1fs" % [str(_path[_next - 1]), str(_path[_next]),
		_path.size() - _next, _stuck]


## The tile the path ends at, or (-1, -1) with no path.
## It is standing still on purpose (waiting for something to pass): that is not being stuck.
func wait() -> void:
	_stuck = 0.0


## Moves still to make along the way.
func remaining() -> int:
	return maxi(_path.size() - _next, 0)


## The seconds the moves still to make take at a walk, the one in hand counted whole.
func seconds_left() -> float:
	return (_along[_path.size() - 1] - _along[_next - 1]) * TILE / WALK if not done() else 0.0


func goal() -> Vector2i:
	return _path[_path.size() - 1] if not _path.is_empty() else WorldNav.NONE


## What the body should do this frame: {"dir": -1, 0 or 1, "speed", "jump": leave the ground now,
## "replan": it is getting nowhere}.
func steer(body: CharacterBody2D, delta: float) -> Dictionary:
	_body_id = body.get_instance_id()  # (for the recorder)
	_body = body
	_answers = _answer(body)
	var out := {"dir": 0.0, "speed": _walk_of(body), "jump": false, "replan": false, "climb": false,
		"let_go": false, "drop": false}
	waiting_for_stair = false
	waiting_way = {}
	if _jumped:
		_leap_for += delta
	_hop = maxf(_hop - delta, 0.0)
	var feet := body.global_position
	var grounded := body.is_on_floor()
	if _flying and not grounded:
		_aloft = true
	elif _aloft:
		_flying = false  # it has come down: what takes it off the floor after this is not the leap
		_aloft = false
	# across a swinging stair: walk to the far landing, whatever has been decided since
	if _ride != WorldNav.NONE:
		return _ride_steer(body, feet, delta, out)
	# after a jump, it has to be down
	while _next < _path.size() and (grounded or not _jumped) and _reached(feet, _path[_next]):
		if _jumped:
			if not _short:
				out["landed"] = [_path[_next - 1], _path[_next]]
				_note_leap(true)
		_short = false
		_gave_up_route.erase(_path[_next])
		_next += 1
		_stuck = 0.0
		_best = INF
		_jumped = false
	if _next >= _path.size():
		return out
	var goal_tile := _path[_next]
	var from := _path[_next - 1]
	var across := absi(goal_tile.x - from.x)
	var down := goal_tile.y - from.y
	# a stair that swings: wait at the landing until it has come, then walk across it
	if SwingStair.is_a_way(body.get_tree(), from, goal_tile):
		var at_landing := absf(feet.x - (from.x + 0.5) * TILE) < TILE * 2.5 and absf(feet.y - (from.y
			+ 1) * TILE) < TILE * 1.5
		if not at_landing:
			out["replan"] = true  # it is somewhere else, and has to find its way back to the landing
		elif SwingStair.is_joined(body.get_tree(), from, goal_tile,
			Vector2(goal_tile - from).length() * TILE / _walk_of(body) + _answer(body)):
			_ride = goal_tile
			_ride_from = from.y
			_ride_time = 0.0
		_stuck = 0.0  # waiting is not being stuck
		waiting_for_stair = at_landing
		if at_landing:
			waiting_way = {"from": from, "to": goal_tile}
		return out
	# (the map marks a short vine as one: two columns across)
	var vine: bool = (down < 0 and across == 2 and body is Wizard and body.nav != null
		and body.nav.ground().climbs(from, goal_tile))
	if vine or (-down >= CLIMB_ROWS and across <= 2):
		_climb(feet, grounded, from, goal_tile, out)
		return _track(out, feet, goal_tile, delta)
	if absi(down) >= CLIMB_ROWS and across == absi(down):  # a stair: walk its slope
		out["dir"] = signf((goal_tile.x + 0.5) * TILE - feet.x)
		return _track(out, feet, goal_tile, delta)
	return _leap_or_walk(body, feet, grounded, delta, out, from, goal_tile, across, down)


## The walk across a swinging stair: the way along it, and what happens when it is thrown
## off or never boarded.
func _ride_steer(body: CharacterBody2D, feet: Vector2, delta: float, out: Dictionary) -> Dictionary:
	var along := (_ride.x + 0.5) * TILE - feet.x
	out["dir"] = 0.0 if absf(along) < 4.0 else signf(along)
	_ride_time += delta
	if _reached(feet, _ride):
		MatchRecorder.event(body, "move",
			{"id": body.get_instance_id(), "stage": "stair", "lasted": snappedf(_ride_time, 0.01),
			"ok": true})
		_gave_up_stair.erase(_ride)
	# a swing, and the walk across
	var gave_up: bool = _ride_time > BrainMoves.wait("stair",
		SwingStair.SWING_MOST + absf(_ride.y - _ride_from) * TILE / _walk_of(body) + _answers,
		int(_gave_up_stair.get(_ride, 0)))
	if gave_up:
		_gave_up_stair[_ride] = int(_gave_up_stair.get(_ride, 0)) + 1
		MatchRecorder.event(body, "move",
			{"id": body.get_instance_id(), "stage": "stair", "lasted": snappedf(_ride_time, 0.01),
			"ok": false})
	# arrived, thrown off, or it never boarded
	if _reached(feet, _ride) or feet.y > float(maxi(_ride_from, _ride.y) + 4) * TILE or gave_up:
		_ride = WorldNav.NONE
	_stuck = 0.0
	return out


## The leap or walk to the next tile of the way, once the stairs and climbs are set aside.
func _leap_or_walk(body: CharacterBody2D, feet: Vector2, grounded: bool, delta: float,
		out: Dictionary, from: Vector2i, goal_tile: Vector2i, across: int, down: int) -> Dictionary:
	# not a step, a slope or a fall (a drop as deep as it is wide is walked off the edge: it needs no
	# jump)
	var leaps := (across >= 2 and down < across) or down <= -2
	var goal_x := (goal_tile.x + 0.5) * TILE
	# below both ends of it: it has not made it
	if _jumped and not _short and feet.y > float(maxi(from.y, goal_tile.y) + 2) * TILE:
		_short = true
		out["fell"] = [from, goal_tile, _leap_for]
		_note_leap(false)
	if leaps:
		# the edge of a ledge is rounded off: land a little way in
		goal_x += signf(goal_tile.x - from.x) * LEAN
	var gap := goal_x - feet.x
	out["dir"] = 0.0 if absf(gap) < 4.0 else signf(gap)
	if (grounded and not leaps and _stuck > _airtime() and absf(gap) < ARRIVE_X
			and absf(feet.y - float(goal_tile.y + 1) * TILE) < RIDGE_OVER):
		# it stands over the very tile, on ground a little off the tile's floor (a ridge of the peaks runs
		# above its tiles): it is there
		_next += 1
		_stuck = 0.0
		_best = INF
		return out
	if (grounded and down >= 2 and across <= 1 and _stuck > _answer(body)
			and feet.y < float(goal_tile.y) * TILE - 24.0):
		out["drop"] = true  # the way down lies through the wooden platform it stands on
	if (grounded and out["dir"] == 0.0 and _stuck > _answer(body) and feet.y < float(goal_tile.y)
		* TILE - 24.0):
		# it stands straight over where it is going, on something the map has not got there (a branch of a
		# great tree)
		out["drop"] = true
	var held: bool = body is Wizard and (body.tangle_time > 0.0 or body.sink_time > 0.0)
	if grounded and leaps and held:
		_jumped = false  # a tangled body cannot jump: the leap is still to be made
	var past := (feet.x - (from.x + 0.5) * TILE) * signf(goal_tile.x - from.x)
	if grounded and leaps and not _jumped and _stuck > _answer(body) and past > TILE:
		out["dir"] = -signf(goal_tile.x - from.x)  # it has come past where the leap begins: back to it
		return _track(out, feet, goal_tile, delta)
	if grounded and leaps and not _jumped and not held and not WizardMotion.can_jump(body):
		# it stands till it has the stamina, which does not come back to one who walks; waiting is not
		# being stuck (unless it can never have so much)
		out["dir"] = 0.0
		if body.max_stamina >= Wizard.JUMP_COST:
			_stuck = 0.0
			return out
		return _track(out, feet, goal_tile, delta)
	if grounded and leaps and not _jumped and not held:
		out["jump"] = true
		_air_dir = out["dir"]
		_jumped = true
		_flying = true
		_aloft = false
		_short = false
		_leap_for = 0.0
	elif not grounded and _flying:
		out["dir"] = 0.0 if _lets_go(body, gap) else _air_dir
	elif not grounded and body.velocity.y >= 0.0:
		out["speed"] = FALL_SPEED  # off an edge: drop beside it, not far out over what is below
	elif grounded and not leaps and body.is_on_wall() and down < 0 and _hop <= 0.0:
		out["jump"] = true  # a step up that is a little too sheer to walk
		_hop = _airtime()
	return _track(out, feet, goal_tile, delta)


## How fast the body walks now: a hurried one is asked for all of its haste.
func _walk_of(body: CharacterBody2D) -> float:
	return WizardMotion.walking_speed(body) if body is Wizard else WALK


## Seconds a jump is in the air, up and down to the same height.
func _airtime() -> float:
	return 2.0 * JUMP_SPEED / _gravity


## Seconds whoever steers takes to answer what it sees.
func _answer(body: CharacterBody2D) -> float:
	return ((body as Wizard).brain.reaction_time() if body is Wizard and (body as Wizard).brain != null
			and (body as Wizard).brain.has_method("reaction_time") else _airtime())


## Up a rope ladder or a jungle vine: walk to its foot, climb until the feet are near the floor
## above, then hop off onto it.
func _climb(feet: Vector2, grounded: bool, from: Vector2i, goal_tile: Vector2i,
	out: Dictionary) -> void:
	# a rope ladder hangs on the edge between two columns
	var ladder_x := float(from.x + (1 if goal_tile.x < from.x else 0)) * TILE
	if absi(goal_tile.x - from.x) == 2:
		ladder_x = (from.x + 0.5) * TILE  # a vine hangs in the middle of its column
	var floor_y := float(goal_tile.y + 1) * TILE
	if feet.y <= floor_y + 12.0:  # near the top: a hop off the ladder, sideways onto the floor
		out["dir"] = signf((goal_tile.x + 0.5) * TILE - feet.x)
		out["let_go"] = not grounded
	elif grounded and absf(ladder_x - feet.x) > 8.0:
		out["dir"] = signf(ladder_x - feet.x)
	else:
		out["climb"] = true


## For the record: how the leap to the tile in hand came out, and its size.
func _note_leap(ok: bool) -> void:
	MatchRecorder.event(_body, "move",
		{"id": _body_id, "from": [_path[_next - 1].x, _path[_next - 1].y], "stage": "leap", "ok": ok,
		"across": absi(_path[_next].x - _path[_next - 1].x), "up": _path[_next - 1].y - _path[_next].y})


## Notes whether the wizard is getting closer to the tile it is going to, and says so when it is
## not.
func _track(out: Dictionary, feet: Vector2, goal_tile: Vector2i, delta: float) -> Dictionary:
	var gap := (goal_tile.x + 0.5) * TILE - feet.x
	var progress := absf(gap) + absf(feet.y - (goal_tile.y + 1) * TILE) * 0.5
	if progress < _best - 3.0:
		if _stuck > 0.1 and _best < INF:
			# it was held up and got on again
			MatchRecorder.event(_body, "move",
				{"id": _body_id, "stage": "route", "lasted": snappedf(_stuck, 0.01), "ok": true})
		_best = progress
		_stuck = 0.0
	else:
		_stuck += delta
		# the move to the next tile, with the time a leap is in the air
		var leg_of_it := Vector2(goal_tile - _path[_next - 1]).length() * TILE / WALK + _airtime()
		if _stuck > BrainMoves.wait("route", leg_of_it + _answers, int(_gave_up_route.get(goal_tile, 0))):
			_gave_up_route[goal_tile] = int(_gave_up_route.get(goal_tile, 0)) + 1
			out["replan"] = true
			if _jumped and not _short:
				_short = true
				out["fell"] = [_path[_next - 1], goal_tile, _leap_for]
				_note_leap(false)
			MatchRecorder.event(_body, "move",
				{"id": _body_id, "stage": "route", "lasted": snappedf(_stuck, 0.01), "ok": false})
			_stuck = 0.0
	return out


func _reached(feet: Vector2, tile: Vector2i) -> bool:
	return (absf(feet.x - (tile.x + 0.5) * TILE) < ARRIVE_X
			and absf(feet.y - (tile.y + 1) * TILE) < ARRIVE_Y)


## Whether a leap lets go of the way across now: what is left to its landing is no more than the
## body covers in stopping. Under a low roof or over a ledge's face it has not come so far, and goes
## on.
func _lets_go(body: CharacterBody2D, gap: float) -> bool:
	var speed := maxf(body.velocity.x * _air_dir, 0.0)
	return gap * _air_dir <= speed * speed / (2.0 * Wizard.AIR_OWN_ACCEL)
