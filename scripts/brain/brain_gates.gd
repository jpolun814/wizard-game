class_name BrainGates
extends RefCounted

## What an AI wizard does at the gates of a world: a crossing in its way (it asks `MoveDo` for a way
## over, and keeps cover from a sentinel) and the clearing of a gate
## that is struck open. It keeps what it has covered and what it cannot do.

const LOOK_COLUMNS := 28
const LOOK_DOWN := 14
const WALK_BACK_MOST := 300  # tiles looked over for a walk back from where it would go to look

# the gate it is going to clear: {"kind", "outside", "target", "entry"}
var goal_gate := {}
var gate_gone := 0              # how many pieces of the gate had gone when it last struck it
# crossing (by key) -> seconds more that the way over it, which this wizard made, will last
var bridged := {}
# crossings (by key) it fell short of -> how many times, until the ground changes
var cannot := {}

var brain: WizardBrain
var wizard: Wizard


# whether the place far_side last gave is past the crossing, not merely along it
var _far_is_past := false


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## The spells that can do a job, the least costly first: the points their stamina is worth, and
## those its time is.
func _ordered(names: Array) -> Array:
	var out := names.filter(brain.knows)
	var cost := func(name: String) -> float:
		return (
			brain.stamina_value.price(SpellData.spells[name].cost_at({}, wizard.ledger.level(name)))
			+ brain.goals.rate * brain.draw_time(name)
		)
	out.sort_custom(func(a: String, b: String) -> bool: return cost.call(a) < cost.call(b))
	return out


## The crossing the way goes over soon, if the way over it is not made: {"kind", "key", "span",
## "post"}. A pit counts when it is the next few tiles
## off, a sentinel from much farther, for it sees a long way.
func crossing_ahead() -> Dictionary:
	var known := brain.notice.crossings()
	for tiles in ceili(Sentinel.RANGE / WizardRoute.TILE):  # as far along as one sees
		for key: String in tolls_between(
			brain.route.ahead(tiles - 1) if tiles > 0
			else wizard.nav.nearest(brain.tile_of(wizard.global_position), true),
			brain.route.ahead(tiles)
		):
			if bridged.has(key):
				continue
			for crossing: Dictionary in known:
				if crossing["key"] == key and (tiles <= _near() or crossing["kind"] == "sentinel"):
					return crossing
	return {}


## Columns it covers before it can answer what it sees: a crossing this near must be thought of now.
func _near() -> int:
	return ceili(Wizard.SPEED * brain.reaction_time() / WizardRoute.TILE)


## The crossings whose toll lies on a move from one tile to the next: a long jump over a pit passes
## over tiles that the path never names, and may pass over more
## than one crossing (statues watch the near side of a pit).
func tolls_between(from: Vector2i, to: Vector2i) -> Array[String]:
	var out: Array[String] = []
	if to == WorldNav.NONE:
		return out
	for step in range(1, absi(to.x - from.x) + 1):
		var key: String = wizard.nav.toll_at(Vector2i(from.x + step * signi(to.x - from.x),
			to.y if step == absi(to.x - from.x) else from.y))
		if key != "" and not out.has(key):
			out.append(key)
	var last: String = wizard.nav.toll_at(to)
	if last != "" and not out.has(last):
		out.append(last)
	return out


## Makes the way over a crossing, a stroke at a time. True while it is at it and must stand; false
## when it may walk on (a sentinel too
## far off to see it yet, or nothing it can do).
func cross(crossing: Dictionary) -> bool:
	if wizard.pen.active():
		return true
	if crossing["kind"] == "sentinel":
		return cross_sentinel(crossing)
	return cross_by_plan(crossing)


## A crossing that can only be made by spells: it thinks of a way to the place its route goes on
## from at the far side, and takes it. True while it is thinking
## of it, or has set out.
func cross_by_plan(crossing: Dictionary) -> bool:
	var to := far_side(crossing["key"])
	if to == WorldNav.NONE:
		var here := brain.tile_of(wizard.global_position)
		var on := wizard.nav.nearest(here, true)
		if (wizard.nav.toll_at(on) == crossing["key"] and Vector2(on - here).length() < 2.0
				and _ground_ahead()):
			return false  # it is on it already (on top of a wall): the way goes on from here as any way does
		if not _edge_is_near(crossing["key"], here):
			return false
	if (to == WorldNav.NONE or not _far_is_past) and _edge_is_near(crossing["key"],
		brain.tile_of(wizard.global_position)):
		# it cannot see the far side: it sets out over it all the same, where it holds what may carry it
		match brain.go.ask_over(_way_on()):
			"found":
				brain.route.clear()
				brain.go.set_out()
				return true
			"thinking":
				return true
	if to == WorldNav.NONE:
		# nothing it holds would do that: it goes to where it can see more
		to = look_from(brain.tile_of(wizard.global_position))
	if to == WorldNav.NONE:
		_give_up_crossing(crossing["key"])
		return true
	match brain.go.ask(to):
		"found":
			brain.route.clear()
			brain.go.set_out()
		"none":
			_give_up_crossing(crossing["key"])
	return true


## The side its way goes on to.
func _way_on() -> int:
	var here := brain.tile_of(wizard.global_position)
	for k in range(0, 90):
		var tile: Vector2i = brain.route.ahead(k)
		if tile != WorldNav.NONE and tile.x != here.x:
			return signi(tile.x - here.x)
	return int(wizard.facing)


## Whether the first of a crossing is a few steps along its way.
func _edge_is_near(key: String, here: Vector2i) -> bool:
	var last := here
	for k in range(0, 20):
		var tile: Vector2i = brain.route.ahead(k)
		if tile == WorldNav.NONE:
			return true
		if tolls_between(last, tile).has(key):
			# (a move of the way may be a leap over the whole of it, so it is where the move begins that
			# counts)
			return absi(last.x - here.x) <= _near()
		last = tile
	return true


## Whether there is ground where its way goes next.
func _ground_ahead() -> bool:
	for k in range(0, 4):
		var tile: Vector2i = brain.route.ahead(k)
		if (tile != WorldNav.NONE
				and MoveQueries.stand_near(brain, MoveMap.feet(tile), 1) == WorldNav.NONE):
			return false
	return true


## The far side of a wide crossing is off its screen: the safe place nearest to that side, of all it
## can see, to look from (down the slope of a pit, say).
func look_from(here: Vector2i) -> Vector2i:
	var along := brain.route.ahead(0)
	for k in range(1, 12):
		if brain.route.ahead(k) != WorldNav.NONE:
			along = brain.route.ahead(k)
	var dir := signi(along.x - here.x)
	var best := WorldNav.NONE
	var ground := wizard.nav.ground()
	for step in range(3, LOOK_COLUMNS):
		for dy in range(0, LOOK_DOWN):
			var there := here + Vector2i(dir * step, dy)
			if (ground.can_stand(there) and MoveQueries.knows(brain, MoveMap.feet(there))
					and not MoveQueries.harms(brain, there)):
				if walks_back(there, here):  # nobody drops somewhere they cannot get back from just to look
					best = there
				break
	return best


## Whether there is a walk from one tile back to another, over ground it has seen (a person does not
## count on ground they have not looked at).
func walks_back(from: Vector2i, to: Vector2i) -> bool:
	var ground := wizard.nav.ground()
	var here := brain.explore.square_at(from)
	var there := brain.explore.square_at(to)
	var open: Array[Vector2i] = [from]
	var met := {from: true}
	while not open.is_empty() and met.size() < WALK_BACK_MOST:
		var at: Vector2i = open.pop_front()
		if at == to:
			return true
		for next in ground.steps(at):
			if not met.has(next) and _seen_or_beside(brain.explore.square_at(next), here, there):
				met[next] = true
				open.append(next)
	return false


## Whether a square has been seen, or is next to where the walk starts or ends (as `known_beside`).
func _seen_or_beside(square: Vector2i, here: Vector2i, there: Vector2i) -> bool:
	return (brain.explore.seen.has(square)
		or maxi(absi(square.x - here.x), absi(square.y - here.y)) <= 1
		or maxi(absi(square.x - there.x), absi(square.y - there.y)) <= 1)


func _give_up_crossing(key: String) -> void:
	give_up_on(key)
	brain.goal = ""
	brain.route.clear()


## The place to make for over a crossing: the first along its route past it, where it has seen that,
## and else the farthest along it that it has (the top of a wall,
## say, to look from).
func far_side(key: String) -> Vector2i:
	_far_is_past = false
	var within := false
	var best := WorldNav.NONE
	var last := brain.tile_of(wizard.global_position)
	for k in range(0, 90):
		var tile: Vector2i = brain.route.ahead(k)
		if tile == WorldNav.NONE:
			break
		var over: bool = wizard.nav.toll_at(tile) == key
		within = within or over or tolls_between(last, tile).has(key)
		last = tile
		if not within:
			continue
		var there := MoveQueries.stand_near(brain, MoveMap.feet(tile), 2)
		if (there != WorldNav.NONE and MoveQueries.knows(brain, MoveMap.feet(there))
				and not MoveQueries.harms(brain, there)
				and there.distance_to(brain.tile_of(wizard.global_position)) > 2.0):
			best = there
			if not over:
				_far_is_past = true
				break
	return best


## A sentinel in the way: it covers itself from the post, once near enough to see it.
func cross_sentinel(crossing: Dictionary) -> bool:
	if (wizard.center().distance_to(crossing["post"].center()) > Sentinel.RANGE + Wizard.SPEED
			* brain.reaction_time()):
		return false
	var used := cover(crossing["post"], int(crossing.get("posts", 1)))
	if used == "":
		return false
	bridged[crossing["key"]] = SpellData.spells[used].cover_lasts
	return true


## What a cover is worth against so many posts: the harm of the bolts it stops while it is under
## their eyes (a screen lies over one of them; a shield goes with
## the wizard and a decoy draws them all), and whatever else casting it is worth just now, less its
## stamina and its time.
func _cover_score(name: String, posts: int) -> float:
	var spell: Spell = SpellData.spells[name]
	var under := 2.0 * Sentinel.RANGE / Wizard.SPEED  # seconds to go through what one sees
	var stops := minf(spell.cover_lasts,
		under) * Sentinel.DAMAGE / Sentinel.INTERVAL * (1.0 if spell.covers == "screen" else float(posts))
	return (stops + brain.self_model.spell_value(name)
			- brain.stamina_value.price(spell.cost_at({}, wizard.ledger.level(name)))
			- brain.goals.rate * brain.draw_time(name))


## Draws what keeps a sentinel from hitting it: smoke over the statue, or a Barrier, or a Decoy. The
## name of the spell, or "" when it can do none.
func cover(post: Node2D, posts := 1) -> String:
	var names := SpellData.that_cover().filter(brain.knows)
	var score := {}
	for name: String in names:
		score[name] = _cover_score(name, posts)
	names.sort_custom(func(a: String, b: String) -> bool: return score[a] > score[b])
	for spell_name: String in names:
		var spell: Spell = SpellData.spells[spell_name]
		if score[spell_name] <= 0.0:
			break  # (they are in order: the rest cost more than they save too)
		if wizard.stamina < spell.cost_at({}, wizard.ledger.level(spell_name)):
			continue
		var around: Vector2 = wizard.center()
		var shape := GestureTemplates.preview_points(spell.gesture)
		match spell.covers:
			"screen":
				brain.hand.begin_cast(spell_name,
					BrainStrokes.offset(shape, post.center() + Vector2(0, -25.0), 0.9),
					brain.draw_time(spell_name))
			"shield":
				brain.hand.begin_cast(spell_name, BrainStrokes.offset(shape, around, 0.8),
					brain.draw_time(spell_name))
			"lure":
				brain.hand.begin_cast(spell_name,
					BrainStrokes.offset(shape, around + Vector2(-40.0 * signf(post.center().x - around.x), 0.0),
					0.7), brain.draw_time(spell_name))
		return spell_name
	return ""


## Whether a way over a crossing is worth a thought: cover from a sentinel, or any spell that moves
## it or works on what is there.
func may_cross(crossing: Dictionary) -> bool:
	if crossing["kind"] == "sentinel":
		return SpellData.that_cover().any(brain.knows)
	return MoveQueries.can_go_by_spells(brain)


## A crossing it fell short of: it expects more tries of it from now (see `BrainTravel.raw_path`).
func give_up_on(key: String) -> void:
	cannot[key] = int(cannot.get(key, 0)) + 1


## What a gate is called on the list of what it has given up.
func gate_key(gate: Dictionary) -> String:
	return "gate %s" % str(gate["outside"])


## At the gate: strikes it when it is near enough, and otherwise steps up to it, for the part of it
## that is left may lie farther in. The speed it walks at meanwhile.
func work_gate() -> float:
	var world := brain.the_world()
	var target: Vector2 = world.gate_target(goal_gate["entry"])
	var spell_name := clearing_spell(goal_gate["kind"])
	if spell_name == "":
		return clear_gate(target)  # (which gives it up)
	var reach: int = SpellData.spells[spell_name].strike_reach
	if wizard.center().distance_to(target) <= reach * WizardRoute.TILE:
		return clear_gate(target)
	var side := -1 if target.x > wizard.global_position.x else 1  # it stands on the side it came by
	var tile := brain.tile_of(target)
	var stand: Vector2i = wizard.nav.nearest(Vector2i(tile.x + side * maxi(reach - 1, 1), tile.y))
	var path: Array[Vector2i] = brain.travel.find_path(
		wizard.nav.nearest(brain.tile_of(wizard.global_position), true), stand
	)
	if path.is_empty() or Vector2(stand - tile).length() > reach:
		brain.goals.failed(gate_key(goal_gate))
		brain.goal = ""
	else:
		brain.route.set_path(path)
	return 0.0


## The speed at which it must walk back before it strikes there: what falls out of the sky on the
## one who called it is not drawn close to itself. 0 when it stands clear.
func stand_clear(spell: Spell, target: Vector2) -> float:
	var does := spell.strikes_at(wizard.ledger.level(spell.spell_name))
	if not (does.get("hits_caster", false) and does.get("by", "") == "sky"):
		return 0.0
	# (kept clear by as far as it goes before it can answer what rolls its way)
	var room := float(does["half"]) + MoveBody.HALF + Wizard.SPEED * brain.reaction_time()
	var across := target.x - wizard.global_position.x
	if absf(across) >= room:
		return 0.0
	var away := -signf(across) if across != 0.0 else -wizard.facing
	var behind := brain.tile_of(wizard.global_position) + Vector2i(int(away), 0)
	return away * WizardBrain.WALK_SPEED if wizard.nav.ground().can_stand(behind) else 0.0


## Whether a gate has been cleared; a creature it was striking is cleared when it is dead or asleep.
func gate_open(entry: Dictionary) -> bool:
	var live: bool
	if entry.has("mob"):
		var mob = entry["mob"]
		live = not is_instance_valid(mob) or mob.is_dead() or mob.is_fainted()
	else:
		live = WorldGates.is_cleared(entry)
	return brain.notice.gate_open(entry, brain.the_world().gate_target(entry), live)


## The spell it will clear this kind of gate with: one it knows and can pay for, or "".
func clearing_spell(kind: String) -> String:
	for spell_name: String in _ordered(SpellData.that_clear(kind)):
		if brain.knows(spell_name) and wizard.stamina >= SpellData.spells[spell_name].cost_at(
			{}, wizard.ledger.level(spell_name)):
			return spell_name
	return ""


## At the gate: strikes it, and again, until it is open or it has tried enough. The speed it walks
## at meanwhile (it may have to step back first).
func clear_gate(target: Vector2) -> float:
	if wizard.pen.active():
		return 0.0
	var next := clearing_spell(goal_gate["kind"])
	var back := stand_clear(SpellData.spells[next], target) if next != "" else 0.0
	if back != 0.0:
		return back
	if brain.cast_cooldown > 0.0:
		return 0.0
	var spell_name := clearing_spell(goal_gate["kind"])
	if spell_name == "":
		brain.goals.failed(gate_key(goal_gate))
		brain.goal = ""
		return 0.0
	gate_gone = brain.notice.gate_pieces_gone(goal_gate["entry"], target)
	# it sees what that did before the next
	brain.cast_cooldown = (brain.draw_time(spell_name) + brain.reaction_time()
		+ SpellData.spells[spell_name].span)
	brain.hand.begin_cast(spell_name, brain.hand.gate_stroke(spell_name, target),
		brain.draw_time(spell_name))
	return 0.0


## What the gate it is working on has in the way (a cloud of gas, a wall): each may be gone by now,
## so each is to be checked.
func gate_nodes() -> Array:
	return goal_gate["entry"].get("nodes", [])
