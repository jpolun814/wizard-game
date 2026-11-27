class_name BrainGates
extends RefCounted

## What an AI wizard does at the gates of a world: a crossing in its way (it asks `MoveDo` for a way over, and keeps cover from a sentinel) and the clearing of a gate
## that is struck open. It keeps what it has covered and what it cannot do.

var goal_gate := {}              # the gate it is going to clear: {"kind", "outside", "target", "entry"}
var gate_tries := 0
var gate_gone := 0              # how many pieces of the gate had gone when it last struck it
var bridged := {}               # crossing (by key) -> seconds more that the way over it, which this wizard made, will last
var cannot := {}                # crossing (by key) -> seconds more that it will not try it, having fallen in

const EDGE_NEAR := 4      # columns: it thinks of a way over once it is this near
const LOOK_COLUMNS := 28
const LOOK_DOWN := 14

var brain: WizardBrain
var wizard: Wizard


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## The spells that can do a job, in the order to try them: the cheapest first (`SpellFacts.cheapest_first`), or as they are listed for a seat that has `nb_ways` off.
func _ordered(names: Array) -> Array:
	return names if BrainProfile.off("nb_ways") else SpellFacts.cheapest_first(names)


## The crossing the way goes over soon, if the way over it is not made: {"kind", "key", "span", "post"}. A pit counts when it is the next few tiles
## off, a sentinel from much farther, for it sees a long way.
func crossing_ahead() -> Dictionary:
	var world := brain.the_world()
	for tiles in WizardBrain.SENTINEL_LOOKOUT:
		var key := toll_between(brain.route.ahead(tiles - 1) if tiles > 0 else wizard.nav.nearest(brain.tile_of(wizard.global_position), true), brain.route.ahead(tiles))
		if key == "" or bridged.has(key):
			continue
		for crossing: Dictionary in world.crossings():
			if crossing["key"] == key and (tiles < 4 or crossing["kind"] == "sentinel"):
				return crossing
	return {}


## The crossing whose toll lies on a move from one tile to the next, or "": a long jump over a pit passes over tiles that the path never names.
func toll_between(from: Vector2i, to: Vector2i) -> String:
	if to == WorldNav.NONE:
		return ""
	for step in range(1, absi(to.x - from.x) + 1):
		var key: String = wizard.nav.toll_at(Vector2i(from.x + step * signi(to.x - from.x), to.y if step == absi(to.x - from.x) else from.y))
		if key != "":
			return key
	return wizard.nav.toll_at(to)


## Makes the way over a crossing, a stroke at a time. True while it is at it and must stand; false when it may walk on (a sentinel too
## far off to see it yet, or nothing it can do).
func cross(crossing: Dictionary) -> bool:
	if wizard.pen.active() or brain.react > 0.0:
		return true
	if crossing["kind"] == "sentinel":
		return cross_sentinel(crossing)
	return cross_by_plan(crossing)


## A crossing that can only be made by spells: it thinks of a way to the place its route goes on from at the far side, and takes it. True while it is thinking
## of it, or has set out.
func cross_by_plan(crossing: Dictionary) -> bool:
	var to := far_side(crossing["key"])
	if to == WorldNav.NONE:
		var here := brain.tile_of(wizard.global_position)
		var on := wizard.nav.nearest(here, true)
		if wizard.nav.toll_at(on) == crossing["key"] and Vector2(on - here).length() < 2.0 and _ground_ahead():
			return false  # it is on it already (on top of a wall): the way goes on from here as any way does
		if not _edge_is_near(crossing["key"], here):
			return false
		to = look_from(here)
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


## Whether the first of a crossing is a few steps along its way.
func _edge_is_near(key: String, here: Vector2i) -> bool:
	var last := here
	for k in range(0, 20):
		var tile: Vector2i = brain.route.ahead(k)
		if tile == WorldNav.NONE:
			return true
		if toll_between(last, tile) == key:
			return absi(last.x - here.x) <= EDGE_NEAR  # (a move of the way may be a leap over the whole of it, so it is where the move begins that counts)
		last = tile
	return true


## Whether there is ground where its way goes next.
func _ground_ahead() -> bool:
	for k in range(0, 4):
		var tile: Vector2i = brain.route.ahead(k)
		if tile != WorldNav.NONE and brain.go.stand_near(MoveMap.feet(tile), 1) == WorldNav.NONE:
			return false
	return true


## The far side of a wide crossing is off its screen: the safe place nearest to that side, of all it can see, to look from (down the slope of a pit, say).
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
			if ground.can_stand(there) and brain.go.knows(MoveMap.feet(there)) and not brain.go.harms(there):
				best = there
				break
	return best


func _give_up_crossing(key: String) -> void:
	give_up_on(key)
	brain.goal = ""
	brain.goal_timer = 0.0
	brain.route.clear()


## The place to make for over a crossing: the first along its route past it, where it has seen that, and else the farthest along it that it has (the top of a wall,
## say, to look from).
func far_side(key: String) -> Vector2i:
	var within := false
	var best := WorldNav.NONE
	var last := brain.tile_of(wizard.global_position)
	for k in range(0, 90):
		var tile: Vector2i = brain.route.ahead(k)
		if tile == WorldNav.NONE:
			break
		var over: bool = wizard.nav.toll_at(tile) == key
		within = within or over or toll_between(last, tile) == key
		last = tile
		if not within:
			continue
		var there := brain.go.stand_near(MoveMap.feet(tile), 2)
		if there != WorldNav.NONE and brain.go.knows(MoveMap.feet(there)) and not brain.go.harms(there) and there.distance_to(brain.tile_of(wizard.global_position)) > 2.0:
			best = there
			if not over:
				break
	return best


## A sentinel in the way: it covers itself from the post, once near enough to see it.
func cross_sentinel(crossing: Dictionary) -> bool:
	if wizard.center().distance_to(crossing["post"].center()) > WizardBrain.COVER_RANGE:
		return false
	var used := cover(crossing["post"], int(crossing.get("posts", 1)) > 1)
	if used == "":
		return false
	bridged[crossing["key"]] = WizardBrain.LASTS[used]
	return true


## Draws what keeps a sentinel from hitting it: smoke over the statue, or a Barrier, or a Decoy. The name of the spell, or "" when it can do none.
func cover(post: Node2D, many := false) -> String:
	for spell_name: String in _ordered(WizardBrain.COVER_ALL if many else WizardBrain.COVERS):  # (a screen over one shooter does nothing against the rest: a shield goes with the wizard)
		if not brain.knows(spell_name) or wizard.stamina < SpellData.SPELLS[spell_name].cost:
			continue
		var around: Vector2 = wizard.center()
		match spell_name:
			"Smoke Screen":
				var base: Vector2 = post.center()
				brain.hand.begin_cast(spell_name, BrainStrokes.offset(GestureTemplates.preview_points("smoke"), base + Vector2(0, -30.0), 0.9), WizardBrain.QUICK_DRAW)
			"Eclipse":
				brain.hand.begin_cast(spell_name, BrainStrokes.offset(GestureTemplates.preview_points("eclipse"), post.center() + Vector2(0, -20.0), 1.0), WizardBrain.QUICK_DRAW)
			"Barrier":
				brain.hand.begin_cast(spell_name, BrainStrokes.offset(GestureTemplates.preview_points("circle"), around, 0.8), WizardBrain.QUICK_DRAW)
			"Decoy":
				brain.hand.begin_cast(spell_name, BrainStrokes.offset(GestureTemplates.preview_points("stick"), around + Vector2(-40.0 * signf(post.center().x - around.x), 0.0), 0.7), WizardBrain.QUICK_DRAW)
		return spell_name
	return ""


## Whether a way over a crossing is worth a thought: cover from a sentinel, or any spell that moves it or works on what is there.
func may_cross(crossing: Dictionary) -> bool:
	if crossing["kind"] == "sentinel":
		return WizardBrain.COVERS.any(func(spell_name: String) -> bool: return brain.knows(spell_name))
	return brain.go.can_go_by_spells()


## A crossing it fell short of: it will not try it again for a while.
func give_up_on(key: String) -> void:
	cannot[key] = WizardBrain.GIVE_UP


## What a gate is called on the list of what it has given up.
func gate_key(gate: Dictionary) -> String:
	return "gate %s" % str(gate["outside"])


## At the gate: strikes it when it is near enough, and otherwise steps up to it, for the part of it that is left may lie farther in.
func work_gate() -> void:
	var world := brain.the_world()
	var target: Vector2 = world.gate_target(goal_gate["entry"])
	var across: float = target.x - wizard.global_position.x
	var reach: int = WizardBrain.STRIKE_REACH.get(clearing_spell(goal_gate["kind"]), 5)
	if absf(across) <= reach * WizardRoute.TILE and absf(target.y - wizard.center().y) <= minf(reach, 6) * WizardRoute.TILE:
		clear_gate(target)
		return
	var side := -1 if across > 0.0 else 1  # it stands on the side it came by
	var tile := brain.tile_of(target)
	var stand: Vector2i = wizard.nav.nearest(Vector2i(tile.x + side * WizardBrain.STRIKE_STAND, tile.y))
	var path: Array[Vector2i] = brain.travel.find_path(wizard.nav.nearest(brain.tile_of(wizard.global_position), true), stand)
	if path.is_empty() or absi(stand.x - tile.x) > reach + 2 or absi(stand.y - tile.y) > 6:
		brain.skip[gate_key(goal_gate)] = WizardBrain.GIVE_UP
		brain.goal = ""
		brain.goal_timer = 0.0
	else:
		brain.route.set_path(path)


## Whether a gate has been cleared: a piece of the world marks itself open; a creature in the way is cleared when it is dead or asleep.
func gate_open(entry: Dictionary) -> bool:
	if entry.get("open", false):
		return true
	if entry.has("mob"):
		var mob = entry["mob"]
		return not is_instance_valid(mob) or mob.is_dead() or mob.is_fainted()
	return false


## A creature in the way ahead that it holds a spell for: it deals with it where it stands before it walks on.
func creature_ahead() -> Dictionary:
	var world := brain.the_world()
	if world == null or not wizard.is_on_floor():
		return {}
	var toward := signf(float(brain.route.ahead(1).x - brain.tile_of(wizard.global_position).x)) if not brain.route.done() and brain.route.ahead(1) != WorldNav.NONE else wizard.facing
	for gate: Dictionary in world.closed_gates():
		if gate["kind"] != "creature" and gate["kind"] != "giant":
			continue
		var spell_name := clearing_spell(gate["kind"])
		if spell_name == "" or gate_open(gate["entry"]):
			continue
		var apart: Vector2 = gate["target"] - wizard.center()
		if signf(apart.x) == toward and absf(apart.x) < float(WizardBrain.STRIKE_REACH.get(spell_name, 8)) * WizardRoute.TILE * 0.7 and absf(apart.y) < 120.0:
			return gate
	return {}


## The spell it will clear this kind of gate with: one it knows and can pay for, or "".
func clearing_spell(kind: String) -> String:
	for spell_name: String in _ordered(WizardBrain.CLEARS.get(kind, [])):
		if brain.knows(spell_name) and wizard.stamina >= SpellData.SPELLS[spell_name].cost:
			return spell_name
	return ""


## At the gate: strikes it, and again, until it is open or it has tried enough.
func clear_gate(target: Vector2) -> void:
	if wizard.pen.active() or brain.cast_cooldown > 0.0 or brain.react > 0.0:
		return
	var spell_name := clearing_spell(goal_gate["kind"])
	if spell_name == "" or gate_tries >= WizardBrain.CLEAR_TRIES:
		brain.skip[gate_key(goal_gate)] = WizardBrain.GIVE_UP
		brain.goal = ""
		brain.goal_timer = 0.0
		return
	var gone: int = goal_gate["entry"].get("gone", []).count(true)
	if gone > gate_gone:  # a piece has gone since it last struck: it has the whole of its tries for the next
		gate_tries = 0
	gate_gone = gone
	gate_tries += 1
	brain.cast_cooldown = 2.2
	brain.hand.begin_cast(spell_name, brain.hand.gate_stroke(spell_name, target), WizardBrain.ATTACK_DRAW)


## What the gate it is working on has in the way (a cloud of gas, a wall): each may be gone by now, so each is to be checked.
func gate_nodes() -> Array:
	return goal_gate["entry"].get("nodes", [])
