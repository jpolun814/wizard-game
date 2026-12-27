class_name BrainExplore
extends RefCounted

## Where an AI wizard looks when it does not know where the pages are: the squares of the world it
## has been to, the places it picks to go and see, the portals it can reach, and the ground it will
## plan through. A room is no different from a world: it knows what it has seen.


# tiles: the squares it remembers having looked at (the grain of its map)
# tiles looked over for a walk back from where it would go to look
const WALK_BACK_MOST := 300
const SQUARE := Vector2i(16, 12)
const STAND_EVERY := 4  # columns between the places of a square that `places_in` gives
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
# path and walk-back searches for the spots of one frame's thinking: each is a search through the
# map, so this bounds a frame's cost
const CANDIDATES_A_THINK := 1  # one A* search per think keeps spikes small with 15-31 AI wizards
const PICK_NO := 0
const PICK_YES := 1
const PICK_THINKING := 2
# how far past the edge of what it has looked at it goes on seeking a square it can get to (a
# computing budget)
const RINGS := 12

# the squares it need not go and look at again ((x / 16, y / 12) -> true): emptied when there is
# nowhere left to look
var explored := {}
# the squares it has had on its screen: what it knows the ground of. Never emptied, and written by
# its eyes alone
var seen := {}
# tile -> whether it was rock when its screen last showed it (ground dug while it
# looked away is not known to it: see MoveWorld.ground_seen)
var rock := {}
var sight_timer := 0.0
# whether the last look for an errand ended with the spots still being weighed: it stands till it
# knows, so it goes on with them at its next look (see BrainGoals.tick)
var weighing := false
var brain: WizardBrain
var wizard: Wizard


var _job := {}  # the search for somewhere to explore, between frames (see choose_explore)
var _pick := {}  # the spots of one ring being weighed, between frames (see _go_to_one_of)
var _stands := {}                # square -> the place to stand nearest its middle
var _stands_of := -1             # the version of the map of ways they were found on

func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Goes to look at what it has not: frontier-based exploration (Yamauchi, 1997), which makes for the
## nearest boundary between the known and the unknown. When no
## square on the boundary can be got to, the ring of squares past it is tried, and so on out.
func choose_explore(start: Vector2i) -> bool:
	# The spot it walked to is looked at now. A walk counts as arrived within ARRIVE_X of a tile's
	# middle (WizardRoute), but the tile the wizard stands in is the floor of its feet, so a spot it
	# stopped on at the edge would be chosen again from where it stands, forever.
	if brain.goal == "explore" and brain.route.done() and brain.route.last() != WorldNav.NONE:
		explored[square_at(brain.route.last())] = true
	if _job.is_empty() or _job["start"] != start:
		_job = {"start": start, "round": 0, "out": 0, "ring": frontier(), "taken": {}}
	while _job["round"] < 2:
		if _job["out"] >= RINGS:
			look_afresh()  # it has been everywhere it can get to: it looks again
			_job["round"] += 1
			_job["out"] = 0
			_job["ring"] = frontier()
			_job["taken"] = {}
			continue
		var ring: Array[Vector2i] = _job["ring"]
		var taken: Dictionary = _job["taken"]
		PerfTimer.begin(&"explore_spots")
		var found := _go_to_one_of(ring, start)
		PerfTimer.end(&"explore_spots")
		if found == PICK_THINKING:
			# (still weighing the spots: it stands while it does, and goes on from here next time)
			weighing = true
			return true
		if found == PICK_YES:
			_job = {}
			return true
		for square in ring:
			taken[square] = true
		_job["ring"] = _beyond(ring, taken)
		_job["out"] += 1
	_job = {}
	return false


## Its body has changed: the places it was weighing were weighed by the ways of the one before.
func weigh_again() -> void:
	_job = {}
	_pick = {}


## Where it could stand in a square it has had on its screen, taken every few columns (a
## resolution): places it knows of. (Looked up tile by tile: the nearest point of the map of ways is
## a search through all of them.)
func places_in(square: Vector2i) -> Array[Vector2]:
	var places: Array[Vector2] = []
	if wizard.nav == null or not wizard.nav.has_ground():
		return places
	var ground := wizard.nav.ground()
	for column in range(STAND_EVERY / 2, SQUARE.x, STAND_EVERY):
		for row in SQUARE.y:
			var tile := square * SQUARE + Vector2i(column, row)
			if ground.can_stand(tile):
				places.append(MoveMap.feet(tile))
	return places


## Whether there is ground it has never had on its screen, with somewhere to stand, against ground
## it has: a frontier. With none, frontier exploration is over.
func ground_left() -> bool:
	if wizard.nav == null:  # a room with no map of ways has no ground to look over
		return false
	for square: Vector2i in seen:
		for side in SIDES:
			if seen.has(square + side):
				continue
			var tile := _stand_in(square + side)
			if tile != WorldNav.NONE and not seen.has(square_at(tile)):
				return true
	return false


## The squares it has not looked at that lie against ones it has.
func frontier() -> Array[Vector2i]:
	return _beyond(explored.keys(), {})


func _beyond(squares: Array, taken: Dictionary) -> Array[Vector2i]:
	var met := {}
	var out: Array[Vector2i] = []
	for square: Vector2i in squares:
		for side in SIDES:
			var next := square + side
			if not met.has(next) and not explored.has(next) and not taken.has(next):
				met[next] = true
				out.append(next)
	return out


## Forgets where it has looked, but for what is before it now.
func look_afresh() -> void:
	explored.clear()
	sight_timer = 0.0
	note_sights(0.0)


## Sets out for the nearest by the way of these squares, if it can get to any. The spots are weighed
## a few at a time (see CANDIDATES_A_THINK), so that no
## frame holds all of them: PICK_THINKING until they have all been weighed.
func _go_to_one_of(squares: Array[Vector2i], start: Vector2i) -> int:
	if _pick.is_empty() or _pick["start"] != start:
		var spots: Array[Vector2i] = []
		for square in squares:
			var tile := _stand_in(square)
			if tile != WorldNav.NONE and tile != start and not explored.has(square_at(tile)):
				spots.append(tile)
		spots.sort_custom(
			func(a: Vector2i, b: Vector2i) -> bool:
				return Vector2(a - start).length_squared() < Vector2(b - start).length_squared()
		)
		_pick = {"start": start, "spots": spots, "at": 0, "path": [], "cost": INF}
	var spots: Array[Vector2i] = _pick["spots"]
	var searches := 0
	while _pick["at"] < spots.size():
		if searches >= CANDIDATES_A_THINK:
			return PICK_THINKING
		var tile: Vector2i = spots[_pick["at"]]
		if Vector2(tile - start).length() >= _pick["cost"]:
			break  # (a way is seldom shorter than the straight line, and these are farther off still)
		var weighed := _weigh(tile, start, _pick["cost"])
		if weighed["unpaid"]:
			return PICK_THINKING  # (this spot is still to be weighed: it is asked about again next time)
		_pick["at"] += 1
		searches += weighed["searches"]
		if not weighed["path"].is_empty() and weighed["cost"] < _pick["cost"]:
			_pick["cost"] = weighed["cost"]
			_pick["path"] = weighed["path"]
	var best_path: Array[Vector2i] = []
	# (the search keeps its way untyped: it is typed here, where it is taken)
	best_path.assign(_pick["path"])
	_pick = {}
	if best_path.is_empty():
		return PICK_NO
	brain.goal = "explore"
	brain.route.set_path(best_path)
	return PICK_YES


## One spot's way from where it stands, and what it costs: {path, cost, searches, unpaid}, with an
## empty path when it is not to be gone to. `searches` counts the path and walk-back searches it
## took, which are what cost a frame; `unpaid` says the match's budget did not allow the search
## this time, so nothing is known of the spot yet.
func _weigh(tile: Vector2i, start: Vector2i, _best_cost: float) -> Dictionary:
	var out := {"path": [] as Array[Vector2i], "cost": INF, "searches": 0, "unpaid": false}
	var point := Vector2((tile.x + 0.5) * WizardRoute.TILE, (tile.y + 1) * WizardRoute.TILE)
	if brain.notice.known(&"wrecks").any(
			func(w: Sighting) -> bool: return Wreck.under(w.global_position, point)):
		# (a wreck is taken in at a glance: its page and its air are sought for themselves, its hold is
		# not searched square by square)
		return out
	if (tile.y > start.y + int(brain.ground.jump_rise() / WizardRoute.TILE)
			and seen.has(square_at(tile))):
		out["searches"] += 1
		PerfTimer.begin(&"explore_walks_back")
		var back := _walks_back(tile, start)
		PerfTimer.end(&"explore_walks_back")
		if not back:
			# (nobody drops somewhere they cannot get back from to look at what they have already seen)
			return out
	PerfTimer.begin(&"explore_path")
	# (over ground it has seen: a search of the whole map, then a throw-away, was a spike)
	var paid: Variant = brain.goals.ways.from_here(start, tile, tile)
	if paid == null:
		PerfTimer.end(&"explore_path")
		out["unpaid"] = true
		return out
	var path: Array[Vector2i] = paid
	PerfTimer.end(&"explore_path")
	out["searches"] += 1
	if path.is_empty():
		return out
	PerfTimer.begin(&"explore_harm")
	var harm: float = brain.threat.walk_harm(path)
	PerfTimer.end(&"explore_harm")
	if harm >= wizard.max_stamina:
		return out  # (nothing is learned by one who dies on the way)
	# (time lost on a place, and the time what it would be hurt on the way is worth, count as way)
	var lost := float(brain.goals.progress.lost.get(square_at(tile),
		0.0)) + harm / maxf(brain.goals.explore_rate(), 0.001)
	out["cost"] = (WorldNav.length(path)
		+ brain.picture.paces().covered(lost) / WizardRoute.TILE)
	out["path"] = path
	return out


func _stand_in(square: Vector2i) -> Vector2i:
	if _stands_of != wizard.nav.version:
		_stands.clear()
		_stands_of = wizard.nav.version
	if not _stands.has(square):
		_stands[square] = wizard.nav.nearest(square * SQUARE + SQUARE / 2)
	return _stands[square]


func note_sights(delta: float) -> void:
	sight_timer -= delta
	if sight_timer > 0.0:
		return
	sight_timer = 0.4
	var at := wizard.center()
	# (a familiar's bell is seen as a page is: it is bonded from the same list, see
	# BrainGoals._bond_value)
	var sights: Array = wizard.get_tree().get_nodes_in_group("pages")
	sights.append_array(wizard.get_tree().get_nodes_in_group("bells"))
	for pickup: PagePickup in sights:
		# (the halo is drawn round the page where it floats, not at its foot)
		if (wizard.eyes.rect().grow(PagePickup.GLOW_REACH).has_point(
				pickup.global_position + Vector2(0.0, -PagePickup.FLOAT))
				and not Sight.blocked(wizard.get_tree(), at, pickup.global_position,
					wizard, pickup.z_index)):
			brain.seen_pages[pickup.get_instance_id()] = true
			brain.notice.mark(pickup)
	brain.notice.look()
	explored[square_of(wizard.global_position)] = true
	seen[square_of(wizard.global_position)] = true
	# Everything on its screen has been seen: the squares whose middles lie on it are explored too.
	var view := wizard.eyes.rect()
	var square := Vector2(SQUARE) * WizardRoute.TILE
	var first := square_of(view.position)
	var last := square_of(view.end)
	for sx in range(first.x, last.x + 1):
		for sy in range(first.y, last.y + 1):
			if view.has_point((Vector2(sx, sy) + Vector2(0.5, 0.5)) * square):
				explored[Vector2i(sx, sy)] = true
				seen[Vector2i(sx, sy)] = true
	_note_rock(view)
	if brain.seen_pages.size() > 400:
		brain.seen_pages.clear()


## What its screen shows of the ground: which tiles are rock now.
func _note_rock(view: Rect2) -> void:
	if wizard.nav == null or not wizard.nav.has_ground():
		return
	var ground := wizard.nav.ground()
	var tile := float(WizardRoute.TILE)
	for x in range(floori(view.position.x / tile), ceili(view.end.x / tile)):
		for y in range(floori(view.position.y / tile), ceili(view.end.y / tile)):
			rock[Vector2i(x, y)] = ground.solid(Vector2i(x, y))


func square_of(point: Vector2) -> Vector2i:
	return Vector2i((point / (Vector2(SQUARE) * WizardRoute.TILE)).floor())


func square_at(tile: Vector2i) -> Vector2i:
	return square_of(Vector2(tile * WizardRoute.TILE))


## Whether a way to an unexplored square goes only over ground it has seen, and the square itself or
## ground next to where it stands: a person
## exploring knows the ground they have seen, not the ground beyond, so they go to the edge of what
## they know and look. (The map of the ways is
## the whole world's; this keeps the brain to the part a person would know.)
func through_known(path: Array[Vector2i], start: Vector2i, target: Vector2i) -> bool:
	var here := square_of(Vector2(start.x * WizardRoute.TILE, start.y * WizardRoute.TILE))
	var there := square_of(Vector2(target.x * WizardRoute.TILE, target.y * WizardRoute.TILE))
	for tile in path:
		var sq := square_of(Vector2(tile.x * WizardRoute.TILE, tile.y * WizardRoute.TILE))
		if (seen.has(sq) or (absi(sq.x - there.x) <= 1 and absi(sq.y - there.y) <= 1)
				or (absi(sq.x - here.x) <= 1 and absi(sq.y - here.y) <= 1)):
			continue
		return false
	return true


## The squares a way may go through when it is looked for over ground it has seen: what it has seen,
## and the ground next to where it stands and where
## it is bound (the same allowance `through_known` makes). A search over these squares only is the
## search a person would make, and far smaller.
## The squares are `seen` and what this gives: only the ground beside the two ends, so `seen` is not
## copied for each search (it grows with the match).
func known_beside(start: Vector2i, target: Vector2i) -> Dictionary:
	var also := {}
	var here := square_at(start)
	var there := square_at(target)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			also[here + Vector2i(dx, dy)] = true
			also[there + Vector2i(dx, dy)] = true
	return also


## As far toward a place as the ground it has seen takes it: of the places it can walk to over
## ground it has seen, the one nearest the place. Empty when none
## is nearer than where it stands.
func toward_known(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var also := {}
	var here := square_at(from)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			# (the ground next to where it stands, as `through_known` has it)
			also[here + Vector2i(dx, dy)] = true
	var path := brain.travel.raw_path(from, to, seen, also)
	while not path.is_empty() and not seen.has(square_at(path[-1])):
		path.pop_back()
	if path.size() < 2 or Vector2(to - path[-1]).length() >= Vector2(to - from).length() - 1.0:
		return brain.travel.no_path()
	return path


## How much longer a portal is expected to stay open. How long one stays is known to anyone who has
## seen a few, but not how old one is when first seen: with any
## age as likely as another, one that has been known for t has (LIFETIME - t) / 2 left on average.
func _left_open(portal: Dictionary) -> float:
	return maxf(PortalField.LIFETIME - brain.notice.known_for(portal["id"]), 0.0) * 0.5


## The open portal it knows of nearest by the way it must walk, as {"portal", "path", "tiles"}. No
## way counts as shorter than the straight line (see tiles_to), so they are gone through from the
## nearest in a straight line, and a way is searched only for one that could still be the nearest:
## searching to every one of them was most of the cost. Of two as near, the first listed is taken.
func nearest_portal(start: Vector2i) -> Dictionary:
	var listed: Array = brain.notice.portals()
	var ahead: Array[Dictionary] = []
	for k in listed.size():
		if listed[k]["lift"] > PortalField.JUMPABLE:  # one hung higher than a jump reaches is not for it
			continue
		var tile := _portal_tile(listed[k])
		ahead.append({"portal": listed[k], "at": k, "to": tile,
			"line": Vector2(tile - start).length()})
	ahead.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["line"] < b["line"])
	var best := {}
	for next: Dictionary in ahead:
		if not best.is_empty() and next["line"] > best["tiles"]:
			break
		var reach := brain.picture.paces().covered(_left_open(next["portal"]))
		if reach <= next["line"] * WizardRoute.TILE:  # it closes before anyone could get there
			continue
		var path: Array[Vector2i] = brain.travel.find_path(start, next["to"])
		if path.is_empty():
			continue
		var tiles := tiles_to(path, next["to"])
		# (open long enough to be walked to)
		if (reach > tiles * WizardRoute.TILE and (best.is_empty() or tiles < best["tiles"]
				or (tiles == best["tiles"] and next["at"] < best["at"]))):
			best = {"portal": next["portal"], "path": path, "tiles": tiles, "at": next["at"]}
	return best


## The tile it would stand on to go in by a portal.
func _portal_tile(portal: Dictionary) -> Vector2i:
	return wizard.nav.nearest(brain.tile_of(portal["at"] + Vector2(0.0, Portal.RY + portal["lift"])))


## How far a place is, in tiles, by a way toward it. A way may stop where the ground it has seen
## does: what is left counts as the crow flies, as it does for a page it knows no way to. Counted
## by the way alone, a portal it could only set out for looked nearer than one it could walk into.
static func tiles_to(path: Array[Vector2i], to: Vector2i) -> float:
	return WorldNav.length(path) + Vector2(to - path[-1]).length()


## Whether there is a walk from one tile back to another, over ground it has seen (a person does not
## count on ground they have not looked at).
func _walks_back(from: Vector2i, to: Vector2i) -> bool:
	var ground := wizard.nav.ground()
	var here := square_at(from)
	var there := square_at(to)
	var open: Array[Vector2i] = [from]
	var met := {from: true}
	while not open.is_empty() and met.size() < WALK_BACK_MOST:
		var at: Vector2i = open.pop_front()
		if at == to:
			return true
		for next in ground.steps(at):
			if not met.has(next) and _seen_or_beside(square_at(next), here, there):
				met[next] = true
				open.append(next)
	return false


## Whether a square has been seen, or is next to where the walk starts or ends (as `known_beside`).
func _seen_or_beside(square: Vector2i, here: Vector2i, there: Vector2i) -> bool:
	return (seen.has(square)
		or maxi(absi(square.x - here.x), absi(square.y - here.y)) <= 1
		or maxi(absi(square.x - there.x), absi(square.y - there.y)) <= 1)
