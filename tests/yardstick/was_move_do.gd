class_name WasMoveDo
extends RefCounted

## An AI wizard getting somewhere by a way it has worked out (WasMovePlan): it walks the legs on foot, stands where a spell is to be cast, draws the stroke, leans when it should, and
## sees whether it came down where it meant to. When it did not, it thinks again from where it is. Nothing here knows one spell from another: a stroke is made from the spell's own
## picture and how it is aimed (docs/handoff/23_movement_planning.md, section 2D).

const THOUGHT := 60            # how much it thinks in a frame (about 3 ms of work; WasMovePlan.work)
const DRAW := 0.2              # the least time it takes over a stroke
const CHORD := 0.08            # and more where the buttons are a chord
const ON_THE_SPOT := 5.0       # pixels
const STILL_FOR := 0.12
const FULL_STROKE := 1.12      # a stroke meant to carry it as far as it can is drawn a little longer than it need be
const EDGE := 14.0
const AT_A_FACE := 28.0        # pixels: the foot of a face is rounded, and a body against it may stand no nearer to the middle of the tile than this
const CAST_WAIT := 2.5         # seconds it waits for its spell to go off before it thinks again
const LEG_LONGEST := 14.0
const AIR_TRIES := 0.35        # seconds it goes on trying to begin a stroke in the air
const FORGET := 6.0           # seconds it remembers that it found no way somewhere
const WORTH := {"page": 0.3, "foe": 0.2, "explore": 0.16}  # the share of all it has it would lose to get there, by what it goes for
const WORTH_ELSE := 0.2
const HELD_LONG := 10.0        # seconds held up by harm on its way, and how much more it would lose by then to be past it
const HELD_WORTH := 0.3
const MORE_THAN_RECKONED := 1.5
const HARM_SLACK := 12.0
const OUT_LONGEST := 2.5       # seconds a way out may take
const OUT_REST := 240          # frames it then leaves it to its reflexes
const OUT_EVERY := 20          # frames between two thoughts of a way out
const LEAST_LAID := 210.0
const HOP_ON := 0.45
const LAID_FOR := 0.4          # seconds it gives a floor to be there
const MOUNT_LONGEST := 4.0     # seconds it may take to get up onto what it has made
const SCREEN_EDGE := 10.0
const GOES_BY := ["carry", "drive", "throw", "lift", "climb", "floor", "solid", "touch"]
const REFUSALS := 90  # frames on end that a stroke cannot be drawn
const CHANT := "chant:"
const SUPPOSE := [44, 36, 28, 20]  # tiles off it supposes the ground goes on again, past what it has seen: the farthest it can reach is tried first
const SUPPOSE_ROOM := Vector2i(8, 22)  # tiles it pictures behind it, and over its head
const FELL_FOR := 6.0          # seconds: a stroke it made this lately had a part in a fall
const AROUND := Vector2i(10, 12)  # tiles round a way that are looked over for solid things standing there
const VINE_SCALE := 2.4  # how much bigger than its picture it draws a vine, to grow it taller than a wall
const HIGHER_WHEN_SHORT := 3.0  # pixels higher it climbs for each pixel its way up stands off from where it meant it to
const WAY_OUT := 24            # columns it looks for the edge of what harms it
const MISSES := 3              # times it thinks again before it gives the place up

var brain: WasWizardBrain
var wizard: Wizard
var goal := WorldNav.NONE
var braving := false           # it goes through something that harms it, and has reckoned the price
var fails := 0
var chasing := false           # it goes after a rival it is fighting
var fleeing := false           # it gets away from one
var desperate := false         # it is getting out of harm it is in already: nothing is too dear
var last_miss := ""            # why it last thought again, for the logs
var told := false              # it says what it does, for a person looking into it
var _plan: WasMovePlan
var _plan_to := WorldNav.NONE
var _no_way := {}              # tile -> seconds it still remembers that there was no way there
var failed := {}               # casts that took it somewhere other than it reckoned (WasMovePlan.cast_key): remembered for as long as it lives, and past a fall
var _legs: Array[WasMovePlan.Leg] = []
var _at := 0
var _from := WorldNav.NONE     # the tile the leg in hand began on
var _stage := ""               # "", "walk", "settle", "cast", "go"
var _t := 0.0                  # seconds into the leg's flight (since its spell went off, where it begins with one)
var _waited := 0.0
var _still := 0.0
var _casts := 0                # how many of the leg's casts are done
var _made := 0                 # the wizard's count of casts when the stroke in hand was begun
var _left := false             # it has left the ground in this leg
var _from_y := 0.0
var _climbed := false
var _hops := 0
var _next_out := 0
var _hopped := false
var _refused := 0
var _hung := 0.0
var _climb_y := 0.0
var _laid_to := 0.0            # how far the floor it is laying goes so far
var _bears := 0.0              # below this much maximum stamina it gives up what it is braving
var _over := {}                 # the thought of a way into what it has not seen: {"from", "dir", "next" (of SUPPOSE)}
var _no_over := {}              # [from, dir] -> seconds it still remembers that it found no such way
var _leaping := 0               # the side (-1 or 1) the way it is on goes into what it had not seen, or 0
var _tried: Array[Dictionary] = []  # strokes of its ways, lately: {"key" (WasMovePlan.cast_key), "at" (physics frame)}


func _init(owner: WasWizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


# --- thinking ------------------------------------------------------------------------------------------------------------

## Whether there is a way to a tile by its spells: "found", "none", or "thinking" (ask again: it goes on thinking in `tick_thought`).
func ask(to: Vector2i) -> String:
	if _no_way.has(to) or not wizard.nav.has_ground():
		return "none"
	var here := _standing_on()
	if here == WorldNav.NONE:
		return "thinking"
	if _plan == null or _plan_to != to or not _over.is_empty():
		_begin_thought(here, to)
	if not _plan.finished:
		return "thinking"
	if not _plan.found:
		_no_way[to] = FORGET
		_plan = null
		return "none"
	if _plan_from != here:  # it has moved on since: it thinks again from here (what it worked out is remembered, so this is quick)
		_begin_thought(here, to)
		return "thinking"
	return "found"


var _plan_from := WorldNav.NONE


## Whether it can set out toward a side (-1 or 1) over what it cannot see the far side of: "found", "none", or "thinking". It supposes the ground goes on again
## somewhere past what it has seen (MoveMap.supposing), and looks for a way there by its spells, the farthest first, as a person throws themself as far as they can
## and looks for the landing on the way.
func ask_over(dir: int) -> String:
	if not wizard.nav.has_ground():
		return "none"
	var here := _standing_on()
	if here == WorldNav.NONE:
		return "thinking"
	if _no_over.has([here, dir]):
		return "none"
	if _over.is_empty() or _over["dir"] != dir or _over["from"] != here:
		_over = {"from": here, "dir": dir, "next": 0}
		_plan = null
	if _plan == null:
		var seen: Callable = kit()["knows"]
		while _plan == null and int(_over["next"]) < SUPPOSE.size():
			var there := Vector2i(here.x + dir * (int(SUPPOSE[_over["next"]]) + 2), here.y)
			_over["next"] = int(_over["next"]) + 1
			if not seen.call(there):
				_begin_over(here, there, dir, seen)
		if _plan == null:
			_over = {}
			_no_over[[here, dir]] = FORGET
			return "none"
	if not _plan.finished:
		return "thinking"
	if not _plan.found:
		_plan = null
		return "thinking"
	return "found"


func _begin_over(from: Vector2i, to: Vector2i, dir: int, seen: Callable) -> void:
	var ground := wizard.nav.ground()
	var back := from.x - dir * SUPPOSE_ROOM.x
	var on := to.x + dir * SUPPOSE_ROOM.x
	var top := from.y - SUPPOSE_ROOM.y
	var box := Rect2i(mini(back, on), top, absi(on - back) + 1, ground.origin.y + ground.height - top)
	var with := kit()
	with.erase("knows")  # (all of what it supposes is there to be thought about)
	_plan_to = to
	_plan_from = from
	_plan = WasMovePlan.new(ground.supposing(box, seen, dir, to.x - dir * 2, from.y), from, to, with)


## It has fallen: what it drew on its way lately had a part in it, and is not trusted again.
func fell() -> void:
	_distrust_lately()
	_plan = null
	_over = {}
	stop()


func _distrust_lately() -> void:
	var now := Engine.get_physics_frames()
	for one: Dictionary in _tried:
		if now - int(one["at"]) <= FELL_FOR * Engine.physics_ticks_per_second:
			failed[one["key"]] = true
	_tried.clear()


func thinking() -> bool:
	return _plan != null and not _plan.finished


## It has thought of going there lately, and there is no way.
func ask_before(to: Vector2i) -> bool:
	return _no_way.has(to)


func _begin_thought(from: Vector2i, to: Vector2i) -> void:
	_over = {}
	_plan_to = to
	_plan_from = from
	var there := toward(to, from)
	_plan = WasMovePlan.new(ground_seen(from, there), from, there, kit())


## The ground for a way between two tiles: the world's, and when something solid it can see stands there that the world's ground has not got, the piece round about
## with that filled in.
func ground_seen(from: Vector2i, to: Vector2i) -> MoveMap:
	var ground := wizard.nav.ground()
	var box := Rect2i(from, Vector2i.ONE).expand(to).grow_individual(AROUND.x, AROUND.y, AROUND.x, AROUND.y)
	var view := wizard.eyes.rect()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(MoveMap.TILE, MoveMap.TILE) * 0.7
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = 1
	var space := wizard.get_world_2d().direct_space_state
	var more: Array[Vector2i] = []
	for x in range(box.position.x, box.end.x):
		for y in range(box.position.y, box.end.y):
			var middle := (Vector2(x, y) + Vector2(0.5, 0.5)) * MoveMap.TILE
			if not view.has_point(middle) or ground.solid(Vector2i(x, y)):
				continue
			query.transform = Transform2D(0.0, middle)
			# (the ground's own rock is smooth and spills past its tiles at a face: it is not something standing there)
			if space.intersect_shape(query, 4).any(func(hit: Dictionary) -> bool: return not (hit["collider"] as Node).is_in_group(&"ground_bodies")):
				more.append(Vector2i(x, y))
	return ground if more.is_empty() else ground.with_more(box, more)


## A frame's thinking, and the forgetting.
func tick_thought(delta: float) -> void:
	for key: Array in _no_over.keys():
		_no_over[key] -= delta
		if _no_over[key] <= 0.0:
			_no_over.erase(key)
	for tile: Vector2i in _no_way.keys():
		_no_way[tile] -= delta
		if _no_way[tile] <= 0.0:
			_no_way.erase(tile)
	if _plan != null and not _plan.finished and not active():
		_plan.work(THOUGHT)


## What it has to go by: the spells it holds, its strength, and what it has seen.
func kit() -> Dictionary:
	var spells: Array[Spell] = []
	for spell: Spell in SpellData.SPELLS.values():
		if not spell.parts.is_empty() and wizard.ledger.knows_spell(spell.spell_name):
			spells.append(spell)
	for id: String in RitualInput.RITUALS:
		if RitualInput.RITUALS[id].has("parts") and wizard.ledger.knows_chant(id):
			spells.append(_said(id))
	var out := {"failed": failed, "spells": spells, "stamina": wizard.stamina, "most": wizard.max_stamina, "draw": draw_time, "keep": brain.price.answer_cost() if brain.opponent != null and not fleeing else 0.0}  # (what it keeps by for a fight is for getting out of one)
	out["perils"] = Perils.all(wizard.get_tree()).filter(func(node: Node) -> bool: return knows(wizard.center().clamp(node.peril_box().position, node.peril_box().end)) and not (node.has_method("peril_kind") and wizard.proof_against(node.peril_kind())))
	out["worth"] = 1.0 if desperate else WORTH.get("foe" if chasing or fleeing else brain.goal, WORTH_ELSE) + clampf(brain.travel.balked / HELD_LONG, 0.0, 1.0) * HELD_WORTH
	var view := wizard.eyes.rect()  # what is on its screen now, and what it has seen before
	var seen: Dictionary = brain.explore.seen
	out["knows"] = func(tile: Vector2i) -> bool: return view.has_point(MoveMap.feet(tile)) or seen.has(brain.explore.square_of(MoveMap.feet(tile)))
	return out


## A chant that does something to the body, as the planning reads a spell: what it does is in its data, as a spell's is.
static var _chants := {}   # id -> the Spell that stands for it


static func _said(id: String) -> Spell:
	if not _chants.has(id):
		var spell := Spell.new()
		spell.spell_name = CHANT + id
		spell.cost = 0.0
		spell.parts.assign(RitualInput.RITUALS[id]["parts"])
		_chants[id] = spell
	return _chants[id]


## Stood still, it types the words.
func _say_it(leg: WasMovePlan.Leg) -> float:
	var id := (leg.casts[0]["spell"] as Spell).spell_name.trim_prefix(CHANT)
	if brain.chant.type_then_say(id):
		return _done(leg)
	if not brain.chant.is_typing() and _waited > CAST_WAIT:
		return _miss("the words did not come")
	return 0.0


## Whether it holds any spell that moves it, or makes or unmakes what is in its way: whether a crossing is worth a thought.
func can_go_by_spells() -> bool:
	for spell: Spell in kit()["spells"]:
		for part in spell.parts:
			for one: Dictionary in part["does"]:
				if (one["do"] in GOES_BY and part["where"] != "target") or (one["do"] == "state" and part["where"] == "self" and BodyStates.TABLE[one["state"]].has("proof")):
					return true
	return false


## Whether it has seen the place.
func knows(point: Vector2) -> bool:
	return brain.explore.seen.has(brain.explore.square_of(point)) or wizard.eyes.rect().has_point(point)


## The place to stand nearest one it has not seen that it has: as far as it knows of, on the straight line there.
func toward(to: Vector2i, from: Vector2i) -> Vector2i:
	if knows(MoveMap.feet(to)):
		return to
	var ground := wizard.nav.ground()
	var steps := maxi(absi(to.x - from.x), absi(to.y - from.y))
	for k in range(steps, 0, -1):
		var at := Vector2i(Vector2(from).lerp(Vector2(to), float(k) / steps).round())
		for dy in [0, 1, -1, 2, -2, 3, -3, 5, -5, 7, -7]:
			var there := at + Vector2i(0, dy)
			if ground.can_stand(there) and knows(MoveMap.feet(there)) and not harms(there):
				return there
	return to


## Whether what lies on a tile harms whoever stands there.
func harms(tile: Vector2i) -> bool:
	return brain.travel.harms_at(MoveMap.feet(tile) + Vector2(0.0, -10.0))


## The place to stand and stay nearest a tile, on a side of it (-1 or 1), or NONE within so many columns.
func safe_beside(tile: Vector2i, side: int, columns: int) -> Vector2i:
	var ground := wizard.nav.ground()
	var row := tile.y
	for k in columns + 1:
		for dy in [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6, -7, 7]:
			var there := Vector2i(tile.x + side * k, row + dy)
			if ground.can_stand(there):
				if not harms(there):
					return there
				row = there.y
				break
	return WorldNav.NONE


## It is in what harms it: it thinks of the quickest way out of it, whatever that costs, and takes it. True when it has set out.
func get_out() -> bool:
	var here := _standing_on()
	if here == WorldNav.NONE or Engine.get_physics_frames() < _next_out or not harms(here):
		return false
	_next_out = Engine.get_physics_frames() + OUT_EVERY
	var best := WorldNav.NONE
	for side: int in [-1, 1]:
		var there := safe_beside(here, side, WAY_OUT)
		if there != WorldNav.NONE and (best == WorldNav.NONE or absi(there.x - here.x) < absi(best.x - here.x)):
			best = there
	if best == WorldNav.NONE:
		return false
	desperate = true
	_no_way.erase(best)
	var plan := WasMovePlan.new(wizard.nav.ground(), here, best, kit())
	plan.work()
	desperate = false
	if not plan.found:
		return false
	_plan_from = here
	_plan_to = best
	goal = best
	fails = 0
	_plan = plan
	desperate = true
	_take_up(plan)
	desperate = active()
	return active()


func draw_time(spell: Spell) -> float:
	if spell.spell_name.begins_with(CHANT):
		return brain.chant.typing_time(spell.spell_name.trim_prefix(CHANT)) + WasBrainChant.STOPPING
	var chord: bool = spell.buttons & (spell.buttons - 1) != 0
	return maxf(DRAW, WasBrainStrokes.quickest_stroke(spell.spell_name) * minf(brain.slow, 1.0)) + (CHORD if chord else 0.0)


## The tile it stands on, as the map has it.
func _standing_on() -> Vector2i:
	if not wizard.is_on_floor():
		return WorldNav.NONE
	var ground := wizard.nav.ground()
	var tile := Vector2i(floori(wizard.global_position.x / MoveMap.TILE), floori((wizard.global_position.y - 4.0) / MoveMap.TILE))
	for off: Vector2i in [Vector2i.ZERO, Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1), Vector2i(0, 2)]:
		if ground.can_stand(tile + off):
			return tile + off
	return WorldNav.NONE


## The place to stand nearest a point, within reach of it.
func stand_near(point: Vector2, within: int) -> Vector2i:
	if not wizard.nav.has_ground():
		return WorldNav.NONE
	var ground := wizard.nav.ground()
	var tile := Vector2i(floori(point.x / MoveMap.TILE), floori((point.y - 4.0) / MoveMap.TILE))
	var best := WorldNav.NONE
	for dx in range(-within, within + 1):
		for dy in range(-within, within + 1):
			var there := tile + Vector2i(dx, dy)
			if ground.can_stand(there) and (best == WorldNav.NONE or Vector2(there - tile).length_squared() < Vector2(best - tile).length_squared()):
				best = there
	return best


## Whether the way it has found casts anything before it comes to a stair (else it is the way it is on already).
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


# --- going ---------------------------------------------------------------------------------------------------------------

func active() -> bool:
	return _at < _legs.size()


## It is in the middle of a leg that cannot be dropped: in the air, or drawing.
func committed() -> bool:
	return active() and _stage in ["cast", "go", "mount"]


## Sets out on the way it has found (see ask).
func set_out() -> void:
	var into: int = _over.get("dir", 0)
	goal = _plan_to
	fails = 0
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


func _take_up(plan: WasMovePlan) -> void:
	_legs = plan.legs()
	_at = 0
	_from = _plan_from
	_stage = ""
	_plan = null
	if told:
		for leg in _legs:
			if leg.kind == "fly" or leg == _legs[-1]:
				print("      leg %s to %s%s %s %s" % [leg.kind, leg.to, " (hangs)" if leg.hangs else "", leg.casts.map(func(c: Dictionary) -> String: return "%s at %s when %.2f way %s far %.0f" % [c["spell"].spell_name, Vector2i(c["at"]), c["when"], c["way"], c["far"]]), leg.holds])


## Goes on with it. The speed to go at.
func go(delta: float) -> float:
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
func _mount(leg: WasMovePlan.Leg, delta: float) -> float:
	_t += delta
	var cast: Dictionary = leg.casts[0]
	if _t < float(cast["after"]):
		return 0.0
	if _t > float(cast["after"]) + MOUNT_LONGEST:
		return _miss("it did not get up onto it")
	var tip: Vector2 = (cast["at"] as Vector2) + (cast["tip"] as Vector2)
	var dir: float = leg.holds[0]["dir"]
	var off := tip.x - wizard.global_position.x
	var up := absf(wizard.global_position.y - tip.y) < 16.0
	if wizard.is_on_floor() and up and (off * dir < 10.0 if cast.has("long") else absf(off) < 22.0):
		wizard.request_jump()
		_stage = "go"
		_t = 0.0
		_left = false
		return dir * WasWizardBrain.WALK_SPEED
	if not cast.has("long") and wizard.is_on_floor() and not up and absf(off) < 30.0:
		wizard.request_jump()  # up through the branch
	if cast.has("long") and wizard.is_on_floor() and wizard.is_on_wall() and absf(off) > 60.0:
		wizard.request_jump(0.3)  # over the foot of the slab
	if not cast.has("long") and absf(off) < 8.0:
		return 0.0
	return signf(off) * minf(WasWizardBrain.WALK_SPEED, absf(off) * 8.0 + 60.0)


## Along the top of water, the way the leg goes, to the bank.
func _ride(leg: WasMovePlan.Leg, delta: float) -> float:
	_t += delta
	var dir: float = leg.holds[0]["dir"]
	if leg.casts[0].has("span") and _t < LAID_FOR + float(leg.casts[0]["after"]):
		return 0.0
	var left := (MoveMap.feet(leg.to).x - wizard.global_position.x) * dir
	if wizard.is_on_floor() and left < 16.0 and wizard.surf_time <= 0.0:
		return _done(leg)
	if leg.casts[0].has("span") and (_laid_to - wizard.global_position.x) * dir < 34.0 + float(leg.casts[0]["wide"]) and left > 90.0:  # the end of what is laid: the next stretch
		_still = _still + delta if absf(wizard.velocity.x) < 4.0 else 0.0
		if _still > STILL_FOR and not wizard.pen.active() and wizard.stamina >= _dear(leg.casts[0]) and _draw(leg.casts[0]):
			_stage = "cast"
			_waited = 0.0
			_still = 0.0
		return 0.0 if _t < LEG_LONGEST else _miss("it could not lay more")
	if float(leg.casts[0].get("wide", 0.0)) > 0.0 and not _hopped and wizard.is_on_floor() and absf(wizard.velocity.x) > 100.0:
		_hopped = true  # a floor in pieces begins a step out from the edge: it hops onto it
		wizard.request_jump(HOP_ON)
	if wizard.is_on_wall() and wizard.is_on_floor() or (left < 80.0 and wizard.is_on_wall()):
		wizard.request_jump()  # up onto the bank
	if _t > leg.seconds * 1.6 + 4.0:
		return _miss("the ride did not end")
	if (MoveMap.feet(leg.to).x - wizard.global_position.x) * dir < -40.0 and wizard.surf_time > 0.0:
		return 0.0  # (the wave carries it on a little)
	return dir * WasWizardBrain.WALK_SPEED


func _begin_leg(leg: WasMovePlan.Leg) -> void:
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
		_bears = 0.0 if desperate else wizard.max_stamina - reckoned * MORE_THAN_RECKONED - HARM_SLACK
		brain.route.set_path(tiles)
		_stage = "walk"
	elif _at > 0 and _legs[_at - 1].hangs:
		_stage = "go"  # it hangs in the air from the one before
		_from_y = wizard.global_position.y
		_left = true
	else:
		_stage = "settle"


func _walk(delta: float) -> float:
	if desperate and _waited > OUT_LONGEST and harms(_standing_on()):  # it is not getting out this way: the reflex has it
		_next_out = Engine.get_physics_frames() + OUT_REST
		stop()
		return 0.0
	if braving and wizard.max_stamina < _bears:  # it hurts more than it reckoned: it gives it up, and does not think of it again for a while
		_no_way[goal] = FORGET
		brain.goal = ""
		brain.goal_timer = 0.0
		stop()
		return 0.0
	var steer := brain.route.steer(wizard, delta)
	if steer["replan"] or _waited > LEG_LONGEST * 4.0:
		return _miss("walk: " + brain.route.status())
	if brain.route.done():
		braving = false
		while active() and _legs[_at].kind in ["walk", "jump"]:
			_from = _legs[_at].to
			_at += 1
		_stage = ""
		return 0.0
	if steer["drop"]:
		wizard.drop_through()
	if steer["jump"] and wizard.is_on_floor():
		wizard.request_jump()
	wizard.pad.climb = steer["climb"]
	wizard.pad.let_go = steer["let_go"]
	return steer["dir"] * steer["speed"]


## Where on a tile it stands to begin: the middle, but a little in from a drop, whose edge is rounded off and would slide it over.
func _spot(tile: Vector2i) -> float:
	var ground := wizard.nav.ground()
	var x := MoveMap.feet(tile).x
	for dir: int in [-1, 1]:
		if not ground.walks_on(tile, dir) and not ground.solid(tile + Vector2i(dir, 0)) and ground.walks_on(tile, -dir):
			x -= dir * EDGE
	return x


## To the middle of the tile, and still.
func _settle(leg: WasMovePlan.Leg, delta: float) -> float:
	var off := _spot(_from) - wizard.global_position.x
	if _waited > 5.0 or absf(off) > 160.0 or absf(wizard.global_position.y - MoveMap.feet(_from).y) > 60.0:
		return _miss("settle: %.0f px off" % off)
	if not wizard.is_on_floor():
		_still = 0.0
		return 0.0
	var pressed := absf(off) < AT_A_FACE and (wizard.is_on_wall() or _hops > 0)
	if wizard.is_on_wall() and wizard.velocity.y >= 0.0:
		_hops += 1  # (it keeps from walking at it, which would set it hopping)
	if absf(off) > ON_THE_SPOT and not pressed:
		_still = 0.0
		return clampf(off * 8.0, -WasWizardBrain.WALK_SPEED, WasWizardBrain.WALK_SPEED) if absf(off) > 24.0 else signf(off) * 50.0 if absf(off) > ON_THE_SPOT else 0.0
	_still += delta
	if _still < STILL_FOR or wizard.pen.active():
		return 0.0
	_from_y = wizard.global_position.y
	if _leaps(leg):  # it goes with a leap, and casts in the air if at all
		if wizard.stamina < Wizard.JUMP_COST or wizard.tangle_time > 0.0 or wizard.sink_time > 0.0:
			_waited = 0.0
			return 0.0
		wizard.request_jump()
		_stage = "go"
		return float(leg.holds[0]["dir"]) * WasWizardBrain.WALK_SPEED if not leg.holds.is_empty() else 0.0
	if (leg.casts[0]["spell"] as Spell).spell_name.begins_with(CHANT):
		return _say_it(leg)
	if wizard.stamina < _dear(leg.casts[0]):
		_waited = minf(_waited, 1.0)  # it waits till it has the strength
		return 0.0
	if _draw(leg.casts[0]):
		_stage = "cast"
		_waited = 0.0
	elif _refused > REFUSALS:
		_refused = 0
		return _miss("it could not be drawn")
	return 0.0


## A leg that begins with a leap, and not with a spell.
func _leaps(leg: WasMovePlan.Leg) -> bool:
	return not leg.holds.is_empty() and leg.holds[0].get("leap", false)


func _dear(cast: Dictionary) -> float:
	var spell: Spell = cast["spell"]
	return spell.cost_for({"radius": spell.size_unit, "length": cast["far"], "line": PackedVector2Array([Vector2.ZERO, Vector2(spell.size_unit, 0.0)])})


func _draw(cast: Dictionary) -> bool:
	var spell: Spell = cast["spell"]
	_made = wizard.casts_made
	_tried.append({"key": WasMovePlan.cast_key(cast), "at": Engine.get_physics_frames()})
	if _tried.size() > 8:
		_tried.pop_front()
	var begun := brain.hand.begin_cast(spell.spell_name, stroke_of(cast), draw_time(spell) - (CHORD if spell.buttons & (spell.buttons - 1) != 0 else 0.0))
	_refused = 0 if begun else _refused + 1
	if not begun:
		brain.hand.pending = {}
	_tell("stroke %s%s" % [spell.spell_name, "" if begun else " REFUSED"])
	return begun


## The stroke of a spell, from its picture and how it is aimed.
func stroke_of(cast: Dictionary) -> PackedVector2Array:
	var spell: Spell = cast["spell"]
	if _legs[_at].kind == "undo":
		return stroke_at(spell, _legs[_at].point)
	if cast.has("span"):
		var whole: Rect2 = cast["span"]
		var dir: float = cast["way"].x
		var far := whole.end.x if dir > 0.0 else whole.position.x
		var near := whole.position.x if dir > 0.0 else whole.end.x
		if (wizard.global_position.x - near) * dir > 0.0:
			near = wizard.global_position.x + dir * 8.0
		if (far - near) * dir > WasMovePlan.LAID_AT_ONCE:
			far = near + dir * WasMovePlan.LAID_AT_ONCE
		if (far - near) * dir < LEAST_LAID:  # (a stroke too short to be read goes back over what is laid)
			near = far - dir * LEAST_LAID
		var screen: Rect2 = wizard.eyes.rect().grow(-SCREEN_EDGE)
		var drawn := GestureTemplates.bounds(brain.hand.bridge_stroke(spell.spell_name, Rect2(minf(near, far), whole.position.y, absf(far - near), whole.size.y)))
		if dir > 0.0:
			far -= clampf(drawn.end.x - screen.end.x, 0.0, maxf(absf(far - near) - LEAST_LAID, 0.0))  # (no more of it than there is room on the screen to draw)
		else:
			far += clampf(screen.position.x - drawn.position.x, 0.0, maxf(absf(far - near) - LEAST_LAID, 0.0))
		_laid_to = far
		_hopped = false
		return brain.hand.fitted(brain.hand.bridge_stroke(spell.spell_name, Rect2(minf(near, far), whole.position.y, absf(far - near), whole.size.y)))  # (it may be drawn over the water: what it makes lies on what is below)
	if cast.has("long"):
		var foot: Vector2 = (cast["at"] as Vector2) + (cast["foot"] as Vector2)
		return WasBrainStrokes.line(foot, foot + (cast["way"] as Vector2) * float(cast["long"]))
	if cast.has("tip"):
		return WasBrainStrokes.offset(GestureTemplates.preview_points(spell.gesture), wizard.global_position + Vector2(0.0, -GestureTemplates.bounds(GestureTemplates.preview_points(spell.gesture)).size.y * 0.5), 1.0)
	if _legs[_at].kind == "ride":
		return stroke_at(spell, wizard.center() + (cast["way"] as Vector2) * 200.0)
	var middle := wizard.center()
	var feet := wizard.global_position
	match spell.gesture:
		"flick":
			var most: float = spell.effect_of("carry").get("most", 0.0)
			var far: float = cast["far"]
			var line := WasBrainStrokes.line(middle, middle + (cast["way"] as Vector2) * (far * FULL_STROKE if far >= most - 1.0 else far))
			return brain.hand.fitted(line) if spell.targeting == "directional" else line
		"circle_push":
			return brain.hand.push_stroke(middle, cast["way"])
		"vine":  # as tall as it likes to draw one, and no taller than there is screen over its feet to draw on (a view that sits low leaves less)
			var picture := GestureTemplates.preview_points("vine")
			var room: float = feet.y - wizard.eyes.rect().position.y - SCREEN_EDGE
			var scale := minf(VINE_SCALE, room / (75.0 + GestureTemplates.bounds(picture).size.y * 0.5))  # (the picture is put down by its middle, 75 of its own units over the feet)
			return WasBrainStrokes.offset(picture, Vector2(middle.x + 50.0 * scale, feet.y - 75.0 * scale), scale)
		"feather":
			return brain.hand.tend_stroke(spell.spell_name, Vector2.ZERO)
	return WasBrainStrokes.offset(GestureTemplates.preview_points(spell.gesture), middle, 0.6)


## The stroke of a spell that is to reach a point: along a line to it, out of the mouth toward it, or drawn over it, as the spell is aimed.
func stroke_at(spell: Spell, point: Vector2) -> PackedVector2Array:
	var middle := wizard.center()
	var way := (point - middle).normalized()
	match spell.targeting:
		"cone":
			return brain.hand.breath_stroke(point)
		"angled":
			return brain.hand.push_stroke(point, Vector2(signf(way.x), 0.0))
		"pointed":
			var shape := GestureTemplates.preview_points(spell.gesture)
			return WasBrainStrokes.offset(brain.hand.turned(shape, way.angle() - (shape[shape.size() - 1] - shape[0]).angle()), middle, 0.9)
		"directional":
			if spell.gesture == "flick":
				return WasBrainStrokes.line(middle, middle + way * 90.0)
			var shape := GestureTemplates.preview_points(spell.gesture)
			if way.x < 0.0:
				for k in shape.size():
					shape[k].x = -shape[k].x
			return WasBrainStrokes.offset(shape, middle, 0.8)
	return WasBrainStrokes.offset(GestureTemplates.preview_points(spell.gesture), point + Vector2(0.0, -70.0), 0.9)


## It has cast at what is in the way, and waits to see it go.
func _see_it_end(leg: WasMovePlan.Leg) -> float:
	if not is_instance_valid(leg.undoes) or leg.undoes.is_queued_for_deletion() or leg.undoes.peril_at(leg.point).is_empty():
		return _done(leg)
	if _waited > CAST_WAIT + WasMovePlan.UNDO_WAIT:
		return _miss("it did not end")
	return 0.0


func _wait_for_cast(leg: WasMovePlan.Leg) -> float:
	if wizard.casts_made > _made and leg.kind == "undo":
		return _see_it_end(leg)
	if wizard.casts_made > _made:
		_casts = 1
		_tell("cast")
		_t = 0.0
		_stage = "mount" if leg.casts[0].has("tip") else "go"
		_waited = 0.0
		if leg.hangs and leg.casts.size() == 1:
			return _done(leg)
		if leg.holds.is_empty() and not _moves(leg):
			return _done(leg)  # it has put something on itself: that is the leg
		return 0.0
	if wizard.casts_made == _made and (not wizard.pen.active() and _waited > 0.3 or _waited > CAST_WAIT):
		return _miss("the stroke did not go off")
	return 0.0


func _moves(leg: WasMovePlan.Leg) -> bool:
	return leg.to != _from


## In the air, or about to be.
func _fly(leg: WasMovePlan.Leg, delta: float) -> float:
	_t += delta
	var grounded := wizard.is_on_floor()
	if not grounded:
		_left = true
	if _t > LEG_LONGEST:
		if _leaping != 0:
			_distrust_lately()
		return _miss("the flight did not end")
	var hold: Dictionary = leg.holds[0] if not leg.holds.is_empty() else {}
	if hold.get("double", false) and _left and not grounded and wizard.air_jump_ready and wizard.velocity.y > -WasMovePlan.AT_THE_TOP:
		wizard.request_jump()
	if hold.has("climb") and not _climbed:
		wizard.pad.climb = true
		_hung = _hung + delta if wizard.vine.hanging() and absf(wizard.global_position.y - _climb_y) < 0.5 and _t > 0.5 else 0.0
		_climb_y = wizard.global_position.y
		var short: float = absf((leg.casts[0]["at"] as Vector2).x - wizard.global_position.x) if not leg.casts.is_empty() else 0.0
		var over := short * HIGHER_WHEN_SHORT if short > ON_THE_SPOT else 0.0  # (its vine stands off from where it was thought of, so there is farther to drift: it climbs higher before it lets go)
		if _from_y - wizard.global_position.y >= float(hold["climb"]) + over - 4.0 or _hung > 0.3:  # (or it goes up no further)
			wizard.pad.climb = false
			_climbed = true
			_tell("lets go")
			return float(hold["dir"]) * WasWizardBrain.WALK_SPEED
		if _t > 6.0:
			return _miss("the climb")
		if told and int(_t * 60.0) % 20 == 0:
			_tell("climbing (%s)" % wizard.vine.hanging())
		return 0.0
	if _casts < leg.casts.size() and not wizard.pen.active():  # a stroke in the air
		var cast := leg.casts[_casts]
		if wizard.casts_made > _made and _waited < 0.0:
			_casts += 1
			_tell("cast in the air")
			_waited = 0.0
			if _casts == leg.casts.size() and leg.hangs:
				return _done(leg)
		elif _t >= float(cast["when"]) - _lead(leg):
			if _t > float(cast["when"]) - _lead(leg) + AIR_TRIES:
				return _miss("no stroke in the air")
			if wizard.stamina < _dear(cast):
				return _miss("no strength for a stroke in the air")
			if _draw(cast):
				_waited = -1000.0  # (a stroke is in hand: the next time the pen is down it has gone off, or not)
	elif _casts < leg.casts.size() and _waited < 0.0 and wizard.casts_made > _made:
		_casts += 1
		_tell("cast in the air")
		_waited = 0.0
		if _casts == leg.casts.size() and leg.hangs:
			return _done(leg)
	if not leg.hangs and _left and grounded and _t > 0.1 and not _rising(leg) and wizard.velocity.y >= 0.0:  # (one still going up has only brushed a ledge)
		return _down(leg)
	if not _left and _t > 5.0:
		return _miss("it never left the ground")
	if hold.is_empty():
		return 0.0
	var dir: float = hold["dir"]
	if hold.has("rise") and not _leans(hold):
		return 0.0
	if not leg.hangs and wizard.velocity.y > 0.0:  # coming down: it makes for the middle of where it means to land
		var off := _spot(leg.to) - wizard.global_position.x  # (in from a drop: an edge is rounded off, and what comes down on it slides back)
		if off * dir < 0.0:
			dir = signf(off) if absf(off) > 8.0 else 0.0
	return dir * WasWizardBrain.WALK_SPEED


## How much of the leg's time was spent before the flight began (the stroke and the settling), for a leg that began with a cast.
func _lead(leg: WasMovePlan.Leg) -> float:
	if _leaps(leg) or leg.casts.is_empty():
		return 0.0
	return float(leg.holds[0].get("lead", 0.0)) if not leg.holds.is_empty() else 0.0


## Whether the height at which it was to lean over has been reached, or the top of the flight.
func _leans(hold: Dictionary) -> bool:
	if hold.get("leaning", false):
		return true
	var up := _from_y - wizard.global_position.y
	if up >= float(hold["rise"]) - 4.0 or (_left and wizard.velocity.y >= 0.0 and up > 24.0):
		_lean_from = _at
	return _lean_from == _at


var _lean_from := -1


func _rising(leg: WasMovePlan.Leg) -> bool:
	return wizard.rocket_time > 0.0 and leg.casts.size() > 0 and _t < 0.4


## It has come down.
func _down(leg: WasMovePlan.Leg) -> float:
	var here := _standing_on()
	if here == WorldNav.NONE:
		return _miss("it came down nowhere it knows")
	if _leaping != 0 and (here.x - _from.x) * _leaping > 1 and not harms(here):
		stop()  # it did not know where it would come down, and it has come down safe and farther on: it looks again from here
		return 0.0
	if absi(here.x - leg.to.x) > 1 or absi(here.y - leg.to.y) > 1:
		_distrust(leg)
		if _leaping != 0:  # the whole attempt came to nothing
			_distrust_lately()
		return _miss("it came down at %s and meant to at %s" % [here, leg.to])
	return _done(leg)


## The casts of a flight that went wrong are not trusted again.
func _distrust(leg: WasMovePlan.Leg) -> void:
	for cast: Dictionary in leg.casts:
		failed[WasMovePlan.cast_key(cast)] = true


func _done(leg: WasMovePlan.Leg) -> float:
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
		print("      %s at %s, %.2f s in, %s px/s" % [what, Vector2i(wizard.global_position), _t, Vector2i(wizard.velocity)])


## It did not go as it thought: it thinks again from where it is, or gives the place up.
func _miss(why: String) -> float:
	last_miss = why
	if told:
		print("      miss: %s" % why)
	MatchRecorder.event(wizard, "astray", {"id": wizard.get_instance_id(), "why": why})
	stop()
	fails += 1
	if fails >= MISSES:
		_no_way[goal] = FORGET
		fails = 0
		brain.goal = ""
		brain.goal_timer = 0.0
	return 0.0
