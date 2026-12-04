class_name BrainExplore
extends RefCounted

## Where an AI wizard looks when it does not know where the pages are: the squares of the world it has been to, the places it picks to go and see, the portals it can reach, and the ground it will plan through. A room is no different from a world: it knows what it has seen.


var explored := {}              # the squares it need not go and look at again ((x / 16, y / 12) -> true): emptied when there is nowhere left to look
var seen := {}                  # the squares it has had on its screen: what it knows the ground of. Never emptied, and written by its eyes alone
var sight_timer := 0.0
var _stands := {}                # square -> the place to stand nearest its middle
var _stands_of := -1             # the version of the map of ways they were found on

const SQUARE := Vector2i(16, 12)  # tiles: the squares it remembers having looked at (the grain of its map)
const SIDES: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
const RINGS := 12                 # how far past the edge of what it has looked at it goes on seeking a square it can get to (a computing budget)

var brain: WizardBrain
var wizard: Wizard


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Goes to look at what it has not: frontier-based exploration (Yamauchi, 1997), which makes for the nearest boundary between the known and the unknown. When no
## square on the boundary can be got to, the ring of squares past it is tried, and so on out.
func choose_explore(start: Vector2i) -> bool:
	for round in 2:
		var ring := frontier()
		var taken := {}
		for out in RINGS:
			if _go_to_one_of(ring, start):
				return true
			for square in ring:
				taken[square] = true
			ring = _beyond(ring, taken)
		look_afresh()  # it has been everywhere it can get to: it looks again
	return false


## Whether there is ground it has never had on its screen, with somewhere to stand, against ground it has: a frontier. With none, frontier exploration is over.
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


## Sets out for the nearest by the way of these squares, if it can get to any.
func _go_to_one_of(squares: Array[Vector2i], start: Vector2i) -> bool:
	var spots: Array[Vector2i] = []
	for square in squares:
		var tile := _stand_in(square)
		if tile != WorldNav.NONE and tile != start and not explored.has(square_at(tile)):
			spots.append(tile)
	spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return Vector2(a - start).length_squared() < Vector2(b - start).length_squared())
	var best_path: Array[Vector2i] = []
	var best_cost := INF
	for tile in spots:
		if Vector2(tile - start).length() >= best_cost:
			break  # (a way is seldom shorter than the straight line, and these are farther off still)
		var point := Vector2((tile.x + 0.5) * WizardRoute.TILE, (tile.y + 1) * WizardRoute.TILE)
		if brain.notice.known(&"wrecks").any(func(w: Node2D) -> bool: return Wreck.under(w, point)):
			continue  # (a wreck is taken in at a glance: its page and its air are sought for themselves, its hold is not searched square by square)
		if tile.y > start.y + int(brain.ground.jump_rise() / WizardRoute.TILE) and seen.has(square_at(tile)) and not brain.gates.walks_back(tile, start):
			continue  # (nobody drops somewhere they cannot get back from to look at what they have already seen)
		var path: Array[Vector2i] = brain.travel.raw_path(start, tile)
		if path.is_empty() or not through_known(path, start, tile):
			continue
		var harm: float = brain.threat.walk_harm(path)
		if harm >= wizard.max_stamina:
			continue  # (nothing is learned by one who dies on the way)
		var lost := float(brain.goals.lost.get(square_at(tile), 0.0)) + harm / maxf(brain.goals.explore_rate(), 0.001)  # (time lost on a place, and the time what it would be hurt on the way is worth, count as way)
		var cost := WorldNav.length(path) + lost * Wizard.SPEED / WizardRoute.TILE
		if cost < best_cost:
			best_cost = cost
			best_path = path
	if best_path.is_empty():
		return false
	brain.goal = "explore"
	brain.route.set_path(best_path)
	return true


func _stand_in(square: Vector2i) -> Vector2i:
	if _stands_of != wizard.nav.version:
		_stands.clear()
		_stands_of = wizard.nav.version
	if not _stands.has(square):
		_stands[square] = wizard.nav.nearest(square * SQUARE + SQUARE / 2, true)
	return _stands[square]


func note_sights(delta: float) -> void:
	sight_timer -= delta
	if sight_timer > 0.0:
		return
	sight_timer = 0.4
	var at := wizard.center()
	for pickup: PagePickup in wizard.get_tree().get_nodes_in_group("pages"):
		if wizard.eyes.rect().grow(WizardBrain.PAGE_GLOW).has_point(pickup.global_position) and not SpellTargets.sight_blocked(wizard.get_tree(), at, pickup.global_position):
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
	if brain.seen_pages.size() > 400:
		brain.seen_pages.clear()


func square_of(point: Vector2) -> Vector2i:
	return Vector2i((point / (Vector2(SQUARE) * WizardRoute.TILE)).floor())


func square_at(tile: Vector2i) -> Vector2i:
	return square_of(Vector2(tile * WizardRoute.TILE))


## Whether a way to an unexplored square goes only over ground it has seen, and the square itself or ground next to where it stands: a person
## exploring knows the ground they have seen, not the ground beyond, so they go to the edge of what they know and look. (The map of the ways is
## the whole world's; this keeps the brain to the part a person would know.)
func through_known(path: Array[Vector2i], start: Vector2i, target: Vector2i) -> bool:
	var here := square_of(Vector2(start.x * WizardRoute.TILE, start.y * WizardRoute.TILE))
	var there := square_of(Vector2(target.x * WizardRoute.TILE, target.y * WizardRoute.TILE))
	for tile in path:
		var sq := square_of(Vector2(tile.x * WizardRoute.TILE, tile.y * WizardRoute.TILE))
		if seen.has(sq) or (absi(sq.x - there.x) <= 1 and absi(sq.y - there.y) <= 1) or (absi(sq.x - here.x) <= 1 and absi(sq.y - here.y) <= 1):
			continue
		return false
	return true


## As far toward a place as the ground it has seen takes it: of the places it can walk to over ground it has seen, the one nearest the place. Empty when none
## is nearer than where it stands.
func toward_known(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var only := seen.duplicate()
	var here := square_at(from)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			only[here + Vector2i(dx, dy)] = true  # (the ground next to where it stands, as `through_known` has it)
	var path := brain.travel.raw_path(from, to, only)
	while not path.is_empty() and not seen.has(square_at(path[-1])):
		path.pop_back()
	if path.size() < 2 or Vector2(to - path[-1]).length() >= Vector2(to - from).length() - 1.0:
		return brain.travel.no_path()
	return path


## How much longer a portal is expected to stay open. How long one stays is known to anyone who has seen a few, but not how old one is when first seen: with any
## age as likely as another, one that has been known for t has (LIFETIME - t) / 2 left on average.
func _left_open(portal: Dictionary) -> float:
	return maxf(PortalField.LIFETIME - brain.notice.known_for(portal["id"]), 0.0) * 0.5


## The open portal it knows of nearest by the way it must walk, as {"portal", "path"}.
func nearest_portal(start: Vector2i) -> Dictionary:
	var best := {}
	for portal: Dictionary in brain.notice.portals():
		if portal["lift"] > PortalField.JUMPABLE:  # one hung higher than a jump reaches is not for it
			continue
		var path: Array[Vector2i] = brain.travel.find_path(start, wizard.nav.nearest(brain.tile_of(portal["at"] + Vector2(0.0, Portal.RY + portal["lift"]))))
		if not path.is_empty() and _left_open(portal) * Wizard.SPEED > WorldNav.length(path) * WizardRoute.TILE and (best.is_empty() or WorldNav.length(path) < WorldNav.length(best["path"])):  # (open long enough to be walked to)
			best = {"portal": portal, "path": path}
	return best
