class_name BrainPlaces
extends RefCounted

## Where the feet go: places are generated (here, weaving, steps to either side, leaps, on along the
## way it is bound, a way its spells make), each is scored,
## and the best is taken (Unreal's Environment Query System does the same). A place's score, over
## the time until the next cast is usually due:
## what it could do from there + how much nearer its goal it is - what would come at it there and on
## the way - what lies there - what is already coming
## + what the stamina that comes back is worth, for the time it would stand still there (the game
## gives none back to one who is walking)
## There is no range it keeps and no rule for when to back off: see docs/handoff/25_ai_decisions.md.

# how far to either side places are tried (a resolution, not a preference)
const STEPS := [48.0, 112.0, 192.0, 320.0]
# how finely a way there is looked over for what lies on it
const SAMPLE := 48.0
# tiles round a point past what blocks it that it looks for somewhere to stand
const PAST := 8

var brain: WizardBrain
var wizard: Wizard
var choice := {"kind": "stay"}
var scored: Array[Dictionary] = []          # the places last weighed (what the drills read)

var _until := 0.0
var _weave := 1.0
var _weave_until := 0.0
var _spell_there := Vector2.ZERO             # where the way by its spells it last weighed ends
var _spell_look := 0.0
var _spell_turn := 0
var _spell_pending := WorldNav.NONE
# what its attacks would do to each rival it knows of, for looking from other places
var _blows: Array = []


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body
	# Stagger initial place evaluation so 16-31 AI wizards don't all run choose() on tick 0.
	_until = float(body.get_index() % 16) * (0.25 / 16.0)


## The speed to walk at this frame; leaps as it must.
func step(delta: float) -> float:
	if brain.allow_slow and brain.clock >= _until:
		PerfTimer.begin(&"places_choose")
		choose()
		PerfTimer.end(&"places_choose")
		# no one changes their mind quicker than they can answer a thing
		_until = brain.clock + brain.reaction_time()
	PerfTimer.begin(&"places_carry")
	var carried := _carry_out(delta)
	PerfTimer.end(&"places_carry")
	return carried


func choose() -> void:
	PerfTimer.begin(&"places_threat")
	brain.threat.refresh()
	brain.breath.look()
	_note_blows()
	PerfTimer.end(&"places_threat")
	scored = []
	var here := wizard.global_position
	var horizon := 1.0 / BrainPriors.num("cast_rate")
	var paces := brain.picture.paces()
	var pace := paces.at()
	_add_place({"kind": "stay"}, here, 0.0, 0.0, horizon, false)
	if (WizardShow.shifted(wizard) or not brain.picture.foes.is_empty()
		or not brain.picture.mobs.is_empty()
			or not brain.picture.shots.is_empty() or brain.threat.hazard_at(here) > 0.0):
		_add_place({"kind": "weave"}, here, 0.0, pace, horizon, false)
		for side: float in [-1.0, 1.0]:
			for far: float in STEPS:
				var dx := side * far
				if not brain.ground.walkable(dx):
					continue
				var there: Vector2 = brain.ground.over_ground(dx) + Vector2(0.0, 10.0)
				_add_place({"kind": "walk", "x": there.x}, there, paces.seconds(far), 0.0, horizon, false)
		if wizard.is_on_floor() and wizard.stamina >= Wizard.JUMP_COST:
			for side: float in [-1.0, 0.0, 1.0]:
				var air := WizardMotion.air_time(wizard)
				var there := here + Vector2(side * paces.covered(air), 0.0)
				_add_place({"kind": "leap", "x": there.x, "side": side}, there, air, paces.at(air), horizon,
					true)
	# (with the Blessing of the Deep Breath its lungs are full when that ends: it has no need of air)
	if brain.breath.holding() and wizard.deep_breath_time <= 0.0:
		var up := brain.breath.up()
		_add_place({"kind": "air"}, up, BrainBreath.seconds(here, up), pace, horizon, false)
	PerfTimer.begin(&"places_spell_way")
	_add_spell_way(horizon)
	PerfTimer.end(&"places_spell_way")
	# (only while there is a way to go on with: a way that has run out leads nowhere, and is worth
	# nothing)
	if _way_on():
		PerfTimer.begin(&"places_route")
		_add_route(horizon)
		PerfTimer.end(&"places_route")
	brain.uses.erase("way")
	brain.uses.erase("leap")
	for place: Dictionary in scored:
		var gain: float = place["score"] - scored[0]["score"]  # (the first is staying where it is)
		var use := "way" if place["kind"] == "spells" else ("leap" if place["kind"] == "leap" else "")
		if use != "" and gain > 0.0 and (not brain.uses.has(use) or gain > float(brain.uses[use][1])):
			brain.uses[use] = [place["cost"] if use == "way" else Wizard.JUMP_COST, gain]
	var best: Dictionary = scored[0]
	for place: Dictionary in scored:
		if place["score"] > best["score"]:
			best = place
	if brain.go.active() and brain.go.fleeing and best["kind"] != "spells":
		brain.go.stop()  # something else is worth more now
	elif best["kind"] == "spells" and not brain.go.active():
		brain.go.set_out()
		brain.go.fleeing = true  # its feet are the way's from here
	choice = best


## Its attacks against each rival, as they are, ready to be looked at from any distance.
func _note_blows() -> void:
	_blows = []
	if WizardShow.shifted(wizard):
		return
	var ready := SpellData.that_strike().filter(brain.ready_to_cast)
	for foe: Dictionary in brain.picture.foes:
		var rows := []
		var w: float = brain.threat.worth_of(foe)
		var theirs := brain.threat.rate_from(foe, wizard.global_position)
		var over: Dictionary = brain.ground.overhead(foe["center"])
		for name: String in ready:
			var spell: Spell = SpellData.spells[name]
			if AttackModel.digs(spell) and not brain.ground.on_rock(foe["feet"]):
				continue
			var level := wizard.ledger.level(name)
			var worth := (AttackModel.harm_to(spell, foe, foe["dist"], level) * w
				+ AttackModel.states_worth(spell, foe, theirs, brain.threat.my_rate * w, level))
			var does := ThrowPrice.does_of(spell, level)
			var thrown := ThrowPrice.matters(does, spell.made_of, foe)
			if worth > 0.0 or thrown:
				rows.append({"spell": spell, "does": does,
					"worth": worth, "made_of": spell.made_of, "thrown": thrown,
					"draw": brain.draw_time(name)})
		_blows.append({"foe": foe, "rows": rows, "over": over, "w": w, "theirs": theirs})


## What it would give up by staying where it is instead of making for the best place it last found.
## Breath is left out of it: what a stop takes of that is reckoned on its own (see
## BrainBreath.lost_by_stopping).
func lost_by_standing() -> float:
	var best := 0.0
	var staying := 0.0
	for place: Dictionary in scored:
		var score: float = place["score"] + place["breath"]
		best = maxf(best, score) if best != 0.0 else score
		if place["kind"] == "stay":
			staying = score
	return maxf(best - staying, 0.0)


## The points a second it could expect to do from a place (feet), casting as often as is usual.
## `once_there` for a place it would first have to travel to: what
## is on its screen now says nothing of what would be on it there.
func offense_from(feet: Vector2, once_there := false) -> float:
	var best := 0.0
	if WizardShow.shifted(wizard):
		var hit := (float(GolemForm.SLAM_DAMAGE) / GolemForm.SLAM_COOLDOWN if wizard.golem.on
				else float(WildShape.CLAW_DAMAGE) / WildShape.CLAW_COOLDOWN)
		var world := wizard.get_world_2d()
		for foe: Dictionary in brain.picture.foes:
			# (turned to them: it can be, with a step)
			var facing := 1.0 if foe["feet"].x >= feet.x else -1.0
			var blow := (GolemForm.blow("release", facing) if wizard.golem.on
					else WildShape.swing(facing))
			if Fist.meets(world, feet, facing, blow,
					SupposedWizard.wizard_at(foe["feet"], FormBody.shown(foe)), FormBody.of(wizard)):
				best = maxf(best,
					hit * brain.threat.worth_of(foe) * float(BrainPriors.data()["hit"]["all"]["aim"]))
		return best
	var from := feet + WizardShow.center_offset(wizard)
	for entry: Dictionary in _blows:
		var foe: Dictionary = entry["foe"]
		if not is_instance_valid(foe["w"]):  # gone since it was noted
			continue
		var to: Vector2 = foe["center"]
		var dist := from.distance_to(to)
		var in_view := once_there or wizard.eyes.on_screen(to)
		var clear := false
		if in_view:
			clear = brain.danger.clear_line(from, to)
		var stakes: ThrowPrice.Stakes = null  # (made when a row first throws)
		for row: Dictionary in entry["rows"]:
			var does: Dictionary = row["does"]
			var by: String = does["by"]
			if not clear and (by in ThreatModel.NEEDS_SIGHT or by == "around" or does.get("sight",
				false)) or by == "sky" and not BrainGround.falls_on(does,
				entry["over"]):
				continue
			var reach: float = does.get("reach", does.get("half", 0.0) if by in ["front", "around"] else INF)
			# (a reach is measured from where the spell starts)
			var lead := brain.threat.leads.lead((row["spell"] as Spell).leaves, wizard,
				signf(to.x - from.x))
			if dist > reach and (from + lead).distance_to(to) > reach:
				continue
			var worth := float(row["worth"])
			if row["thrown"]:  # thrown from there, not from where it stands now
				if stakes == null:
					stakes = _stakes_from(entry, feet)
				worth += brain.throws.worth(does, row["made_of"], foe, foe["feet"], feet, stakes)
			best = maxf(best,
				worth * AttackModel.landing(does, AttackModel.warning(does, dist, row["draw"]),
				foe) * brain.belief.hit_factor(foe["w"], by))
	return best * BrainPriors.num("cast_rate")


## What a throw from those feet stands to win against a rival of `_blows`. What they could do it
## from there, and from where they would land, is what they can do it now, more or less often as
## fights are at those distances: asked of the threat model at every place, it would be a new sum
## over their spells each time.
func _stakes_from(entry: Dictionary, feet: Vector2) -> ThrowPrice.Stakes:
	var foe: Dictionary = entry["foe"]
	var now := brain.threat.in_reach(wizard.global_position.distance_to(foe["feet"]))
	var rate: float = entry["theirs"] / now if now > 0.0 else 0.0
	var back := func(there: Vector2) -> float:
		return rate * brain.threat.in_reach(there.distance_to(feet))
	return ThrowPrice.Stakes.new(brain.threat.my_rate * float(entry["w"]), back.call(foe["feet"]),
		back, entry["w"])


func _add_place(place: Dictionary, there: Vector2, seconds: float, pace_after: float,
	horizon: float, leaping: bool) -> void:
	var here := wizard.global_position
	var travel := minf(seconds, horizon)
	var stay := horizon - travel
	var harm := 0.0
	PerfTimer.begin(&"places_harm")
	if travel > 0.0:
		var mid := here.lerp(there, 0.5)
		harm += brain.threat.rate_at(mid, brain.picture.paces().at()) * travel
		if not leaping and absf(there.x - here.x) > 64.0:
			harm += brain.threat.hazard_at(mid) * travel
	harm += (brain.threat.rate_at(there, pace_after) + brain.threat.hazard_at(there)) * stay
	harm += brain.threat.still_hit(there, maxf(travel, 0.0), leaping)
	place["breath"] = brain.breath.lost(there, horizon)
	harm += place["breath"]
	PerfTimer.end(&"places_harm")
	PerfTimer.begin(&"places_offense")
	var offense := offense_from(there)
	PerfTimer.end(&"places_offense")
	var score: float = offense * stay - harm
	score += _toward_goal(there)
	if place["kind"] != "stay":
		score -= BrainHeld.lost_by_moving(brain)
	if pace_after <= 0.0 and not leaping and wizard.is_on_floor():
		var back := minf(wizard.stamina
				+ Wizard.STAMINA_REGEN * maxf(stay - WizardMotion.regen_wait(wizard), 0.0),
			wizard.max_stamina)
		score += brain.stamina_value.value(back) - brain.stamina_value.value(wizard.stamina)
	if leaping:
		score -= brain.stamina_value.price(Wizard.JUMP_COST)
	if wizard.is_burning() and _water_at(there):
		score += (wizard.burning_time * Substances.BURN_DAMAGE / Substances.BURN_GAP - travel
				* Substances.BURN_DAMAGE / Substances.BURN_GAP)
	place["score"] = score
	place["there"] = there
	scored.append(place)


## Places its feet cannot walk to that its spells can take it to: past a wall or a drop to either
## side, or up to a rival. Each is a place like any other,
## with the stamina the way takes against it. One is worked out at a look, in turn.
func _add_spell_way(horizon: float) -> void:
	var here := wizard.global_position
	if brain.go.active():
		if brain.go.fleeing:
			_score_spell_way(_spell_there, horizon)
		return
	if _spell_pending != WorldNav.NONE:
		_think_on(horizon)
		return
	if (brain.clock < _spell_look or brain.picture.foes.is_empty()
			or not MoveQueries.can_go_by_spells(brain)
			or brain.go.thinking()):
		# (working a way out costs: it is looked for no oftener than errands are; and not while its
		# planner is busy with one)
		return
	_spell_look = brain.clock + BrainGoals.EVERY
	var targets: Array[Vector2] = []
	for step: float in STEPS:
		targets.append(here + Vector2(step, 0.0))
		targets.append(here - Vector2(step, 0.0))
	for foe: Dictionary in brain.picture.foes:
		targets.append(foe["feet"])
	var start: Vector2i = wizard.nav.nearest(brain.tile_of(here))
	# Probe at most 2 targets per refresh so spell-way checks never burst many A* calls on one tick.
	for k in mini(targets.size(), 2):
		_spell_turn = (_spell_turn + 1) % targets.size()
		var tile := MoveQueries.stand_near(brain, targets[_spell_turn], PAST)
		if (tile == WorldNav.NONE or brain.go.ask_before(tile) or start == WorldNav.NONE
				or not brain.travel.find_path(start, tile).is_empty()):
			continue  # (where its feet take it is weighed as a walk already)
		_spell_pending = tile
		_think_on(horizon)
		return


## Asks after the way it is thinking out; it takes as many frames as any thought does.
func _think_on(horizon: float) -> void:
	var said := brain.go.ask(_spell_pending)
	if said == "thinking":
		return
	if said == "found" and brain.go.by_spells():
		_spell_there = MoveMap.feet(_spell_pending)
		_score_spell_way(_spell_there, horizon)
	_spell_pending = WorldNav.NONE


func _score_spell_way(there: Vector2, horizon: float) -> void:
	var here := wizard.global_position
	# strokes and waits included
	var seconds := minf(MoveQueries.seconds_of_way(brain.go.way_legs()), horizon)
	var harm := brain.threat.rate_at(here.lerp(there, 0.5),
		brain.picture.paces().at()) * seconds + (brain.threat.rate_at(there)
		+ brain.threat.hazard_at(there)) * (horizon - seconds)
	var cost := MoveQueries.stamina_of_way(brain.go.way_legs())
	var breath := brain.breath.lost(there, horizon)
	var score: float = (offense_from(there) * (horizon - seconds) - harm
		- brain.threat.still_hit(there, seconds) - breath
		- brain.stamina_value.price(cost)
		- MoveQueries.max_of_way(brain.go.way_legs()) + _toward_goal(there)
		- BrainHeld.lost_by_moving(brain) - BrainHeld.lost_by_casting(brain))
	scored.append({"kind": "spells", "there": there, "score": score, "cost": cost, "breath": breath})


## How much being there brings it toward what it is bound for: the seconds of the way it saves, at
## what a second of that way is worth.
func _toward_goal(there: Vector2) -> float:
	var target: Vector2 = brain.goals.next_point()
	if target == Vector2.INF:
		return 0.0
	var paces := brain.picture.paces()
	var saved := (paces.seconds(wizard.global_position.distance_to(target))
		- paces.seconds(there.distance_to(target)))
	return brain.goals.rate * saved


func _add_route(horizon: float) -> void:
	var here := wizard.global_position
	var there := here
	var paces := brain.picture.paces()
	var tiles := int(paces.covered(horizon) / WizardRoute.TILE)
	for k in range(tiles, -1, -1):
		var tile: Vector2i = brain.route.ahead(k)
		if tile != WorldNav.NONE:
			there = MoveMap.feet(tile)
			break
	var harm: float = (brain.threat.rate_at(here.lerp(there, 0.5),
		paces.at()) + brain.threat.rate_at(there, paces.at())) * 0.5 * horizon
	harm += brain.threat.still_hit(there, horizon * 0.5)
	# (swimming its way it goes up for air in time, see BrainTravel.swim; a way by its spells does not)
	var breath := (brain.breath.lost(there, horizon) if brain.go.active()
		else brain.breath.lost_going_up())
	harm += breath
	var score: float = brain.goals.rate * horizon + offense_from(here.lerp(there,
		0.5)) * horizon - harm
	scored.append({"kind": "route", "score": score, "there": there, "breath": breath})


## Whether there is something its way still asks of its feet: a route with steps left, a way by its
## spells, or a portal to be dealt with where it
## stands, or a page a few steps off.
func _way_on() -> bool:
	if brain.goal == "":
		return false
	if not brain.route.done() or brain.go.active() or brain.goal == "portal":
		return true
	return (brain.goal == "page" and brain.travel.goal_page != null
			and brain.travel.goal_page.believed
			and wizard.eyes.on_screen(brain.travel.goal_page.global_position))


## Whether water would be on it where it would stand: a place in plain sight shows its water, and a
## pond it has seen is remembered where it was (water that came and went while it looked away is not
## known). Asked with its hitbox stood there, as the water itself asks.
func _water_at(feet: Vector2) -> bool:
	var stood := SupposedWizard.wizard_at(feet, FormBody.of(wizard))
	if wizard.eyes.sees_point(stood.bounds.get_center()):
		return Elements.washed(wizard.get_tree(), stood)
	for row: BrainNotice.Remembered in brain.notice.perils_known():
		if (row.water and row.box.end.y > row.level
				and stood.meets_box(Rect2(row.box.position.x, row.level, row.box.size.x,
					row.box.end.y - row.level))):
			return true
	return false


## Whether its feet stop while a stroke is drawn: for one the screen would drag, whatever they are
## at, and on its route for any (BrainTravel._held_up). Going up for air they swim on.
func stops_for(dragged: bool) -> bool:
	return dragged or choice.get("kind", "") == "route"


func _carry_out(delta: float) -> float:
	if wizard.pen.active() and not brain.hand.drag_ok(brain.hand.drawing, brain.hand.drawing_time,
		brain.hand.drawing_way):
		return 0.0
	match choice["kind"]:
		"route":
			PerfTimer.begin(&"places_route_go")
			var went := brain.travel.travel(delta)
			PerfTimer.end(&"places_route_go")
			return went
		"weave":
			PerfTimer.begin(&"places_weave")
			# as often as it can answer, even odds of turning: the mixed strategy of matching pennies
			# (https://en.wikipedia.org/wiki/Matching_pennies), which nothing can be read from
			if brain.clock >= _weave_until:
				if brain.rng.randf() < 0.5:
					_weave = -_weave
				_weave_until = brain.clock + brain.reaction_time()
			var step := brain.flat_out() * brain.reaction_time()
			if (brain.ground.bad_drop(_weave * step)
					or brain.threat.hazard_at(wizard.global_position + Vector2(_weave * step,
					0.0)) > brain.threat.hazard_at(wizard.global_position - Vector2(_weave * step, 0.0))):
				_weave = -_weave
			PerfTimer.end(&"places_weave")
			return _weave * brain.flat_out()
	return _carry_on_foot(delta)


## The rest of carrying out a choice: walking and leaping, or swimming when nothing else applies.
func _carry_on_foot(delta: float) -> float:
	match choice["kind"]:
		"air":
			brain.travel.for_air = true
			return brain.travel.swim(delta)
		"walk":
			var off: float = float(choice["x"]) - wizard.global_position.x
			if absf(off) < 12.0:
				return 0.0
			if wizard.is_on_wall() and wizard.is_on_floor():
				wizard.pad.jump()
			return signf(off) * brain.flat_out()
		"leap":
			if wizard.is_on_floor() and brain.jump_cooldown <= 0.0:
				wizard.pad.jump()
				brain.jump_cooldown = WizardMotion.air_time(wizard)
				choice = {"kind": "walk", "x": choice["x"]}
			return float(choice.get("side", 0.0)) * brain.flat_out()
	if wizard.is_on_floor() or wizard.swim_time <= 0.0:
		return 0.0
	return brain.travel.swim(delta)
