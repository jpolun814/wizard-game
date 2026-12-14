class_name BrainGoals
extends RefCounted

## What to set out for: every page it has seen, every portal and gate, every rival it knows of, a
## room's way out, and ground it has not seen. Each is scored as
## what it brings for the seconds it takes (the average-reward criterion for options of different
## length), less what would come at it there, and the best is
## taken. `rate` is that figure for the one taken: what a second of its way is worth. See
## docs/handoff/25_ai_decisions.md.

const EVERY := 1.0       # seconds between looks (a computing budget)
const BANDS_EVERY := 5.0
# what one search of the ground it has seen takes of the match's budget (see PlanBudget): a search
# was timed at 6 to 15 ms in a busy jungle, a unit of the budget at about 0.2 ms
# (60 units starved a wizard in the ocean soak: a search then needs the whole tick)
const SEARCH_UNITS := 30.0

var brain: WizardBrain
var wizard: Wizard
var rate := 0.0
var scored: Array[Dictionary] = []  # what was last weighed

# errand -> seconds spent on it that brought it no nearer (and what a failure of it cost)
var lost := {}
var _best := {}          # errand -> the least that has been left of its way
var _last_key: Variant = null
var _fails := {}         # errand -> tries of it that came to nothing
var _next := 0.0
var _shaking_in := 0     # the world (instance id) whose shaking it first felt
var _shaking_at := 0.0   # its clock when it first felt it
var _hunted := 0         # the rival (instance id) it last set out after
var _school := {}        # school -> what one more page of it is worth, as last worked out
var _school_at := {}      # school -> the clock it is next due to be worked out again
# spell name -> [sum, count] of what casting it was judged worth, in its fights
var _cast_worth := {}
## The same kind of page is worth the same, so `_sealed_value` keeps each kind's worth until the
## book
## changes (keyed by the kind, the biome, the familiar and the book's version).
var _sealed_cache := {}
var _future_cache := {}
var _others: Array = []
var _turn := -1
var _school_book := -1   # how many pages it held when that was worked out


var _blows := {}  # spell names -> what _kit_blow came to
var _credit := 0.0       # what it has been granted toward its next search
# page (instance id) or place -> the way last found to it: {"from", "to", "path"}
var _page_ways := {}
var _page_turn := 0      # which page it looks at first, so that none waits for ever


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Where its feet are bound, for places to be judged against: the next stretch of its way. INF with
## no way.
func next_point() -> Vector2:
	if brain.goal == "" or brain.route.done():
		return Vector2.INF
	for k in range(6, -1, -1):
		var tile: Vector2i = brain.route.ahead(k)
		if tile != WorldNav.NONE:
			return MoveMap.feet(tile)
	return Vector2.INF


## The points a second of fighting this rival from its best distance: what it can do to them less
## what they can do to it.
func fight_rate(foe: Dictionary = {}) -> float:
	if foe.is_empty():  # with none named, the one it would do best to fight
		if brain.picture.foes.is_empty():
			return unknown_trade()
		var most := -INF
		for each: Dictionary in brain.picture.foes:
			most = maxf(most, fight_rate(each))
		return most
	var best := -INF
	var theirs_at: Vector2 = foe["feet"]
	var bands := BrainPriors.distances()
	for gap: float in bands:
		var from := theirs_at + Vector2(signf(wizard.global_position.x - theirs_at.x) * gap, 0.0)
		best = maxf(best, brain.places.offense_from(from, true) - brain.threat.rate_from(foe, from))
	return best if best != -INF else 0.0


## The points a second of fighting a rival it knows nothing of: what its own spells would do at the
## distances fights are fought at, less what recorded play has
## a wizard in a fight take. (Its own max stamina is counted point for point.)
func unknown_trade() -> float:
	var held := []
	for name: String in SpellData.that_strike():
		if wizard.ledger.knows_spell(name):
			held.append(name)
	return (_kit_blow(held) * BrainPriors.num("cast_rate") * brain.threat.worth_now()
			- BrainPriors.num("harm_rate"))


## What going to fight this rival is worth: what the trade brings for as long as a fight lasts, but
## never more than all the strength they have.
func fight_value(foe: Dictionary) -> float:
	return minf(fight_rate(foe) * BrainPriors.num("fight_seconds"),
		float(foe["strength"]) * brain.threat.worth_of(foe))


## Looks again at what to set out for, when it is time or what it was bound for is gone.
func tick() -> void:
	if wizard.nav == null or brain.go.committed():
		return
	if (brain.clock >= _next or brain.travel.goal_lost()
			or (brain.goal != "" and brain.route.done() and not brain.go.thinking() and brain.goal in ["foe",
			"exit", "explore"])):
		PerfTimer.begin(&"goals")
		choose()
		PerfTimer.end(&"goals")


func choose() -> void:
	_next = brain.clock + EVERY
	brain.explore.sight_timer = 0.0
	brain.explore.note_sights(0.0)
	var start: Vector2i = wizard.nav.nearest(brain.tile_of(wizard.global_position), true)
	if brain.go.active() and not wizard.is_on_floor():
		# part way up or across: an errand is reckoned from where this leg sets it down
		start = brain.go.landing()
	if start == WorldNav.NONE:
		return
	scored = []
	brain.uses.erase("gate")
	brain.uses.erase("errand")
	PerfTimer.begin(&"goals_pages")
	_pages(start)
	PerfTimer.end(&"goals_pages")
	PerfTimer.begin(&"goals_portals")
	_portals(start)
	PerfTimer.end(&"goals_portals")
	PerfTimer.begin(&"goals_rivals")
	_rivals(start)
	PerfTimer.end(&"goals_rivals")
	PerfTimer.begin(&"goals_gates")
	_gates(start)
	PerfTimer.end(&"goals_gates")
	PerfTimer.begin(&"goals_way_out")
	_way_out(start)
	PerfTimer.end(&"goals_way_out")
	PerfTimer.begin(&"goals_unseen")
	_unseen()
	PerfTimer.end(&"goals_unseen")
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rate"] > b["rate"])
	for option: Dictionary in scored:
		if option["rate"] <= 0.0 and not (option["kind"] == "foe"
				and MoveQueries.can_go_by_spells(brain)):
			continue
		# still the best: it goes on along the way it worked out rather than work it out afresh
		if brain.go.active() and _is_current(option):
			rate = option["rate"]
			return
		# (one part a kind of errand: the spike is in one of them)
		var take_part := StringName("goals_take_%s" % option["kind"])
		PerfTimer.begin(take_part)
		var taken := _take(start, option)
		PerfTimer.end(take_part)
		if taken:
			rate = option["rate"]
			return
	brain.goal = ""
	rate = 0.0
	brain.route.clear()


## What an errand brings a second. One try at it is its own seconds and the time between casts. A
## hold-up under way adds as much as recorded hold-ups of that
## length went on to last. By the rule of succession, n failures and no success leave a try 2 / (n +
## 2) of the chance it was thought to have, so (n + 2) / 2
## times as many tries are expected. So an errand that gets nowhere is worth less and less until
## another is worth more: nothing gives up at a set time.
func _score(value: float, seconds: float, key: Variant = null) -> float:
	var world := wizard.get_parent() as World
	# (how long the shaking lasts is known only to one who has been through it in an earlier world)
	if (world != null and world.state.stage > 0 and world.stages.collapsing()
			and seconds > shaking_left()):
		return 0.0  # the world will have given way before it got there
	var tries := (float(_fails.get(key, 0)) + 2.0) / 2.0
	return (value
			/ ((seconds + 1.0 / BrainPriors.num("cast_rate")) * tries
			+ BrainMoves.held_left(float(lost.get(key, 0.0)))))


## Takes note of the moment the world first shakes under it, every tick: a person feels it begin.
func feel_the_shaking() -> void:
	var world := wizard.get_parent() as World
	if (world != null and world.stages.collapsing()
			and _shaking_in != world.get_instance_id()):
		_shaking_in = world.get_instance_id()
		_shaking_at = brain.clock


## How long a shaking world has left to it as far as it knows: how long a warning lasts it has
## learned in an earlier world, and it counts from the moment it felt this one begin to shake (never
## the world's own clock: a person has no such clock, docs/handoff/23_movement_planning.md 27a).
func shaking_left() -> float:
	feel_the_shaking()
	return maxf(MatchState.WARNING - (brain.clock - _shaking_at), 0.0)


## The name an errand is remembered by.
func key_of(option: Dictionary) -> Variant:
	match option["kind"]:
		"page":
			return (option["page"] as SeenPage).node_id
		"portal":
			return option["portal"]["id"]
		"foe":
			return "foe %d" % option["foe"]
		"gate":
			return brain.gates.gate_key(option["gate"])
	return option["kind"]


## The name of the errand it is on, or null with none.
func current_key() -> Variant:
	match brain.goal:
		"page":
			return (brain.travel.goal_page.node_id if brain.travel.goal_page != null
					and brain.travel.goal_page.believed else null)
		"portal":
			return brain.travel.goal_portal.get("id")
		"foe":
			return "foe %d" % _hunted
		"gate":
			return (brain.gates.gate_key(brain.gates.goal_gate) if not brain.gates.goal_gate.is_empty()
				else null)
		"explore":
			return (brain.explore.square_of(MoveMap.feet(brain.route.last())) if not brain.route.done()
					else "explore")
	# no goal at all reads as null, not as an empty string
	return null if brain.goal == "" else brain.goal


## One frame of its way: time that brings it no nearer than it has been is lost. `left` is how much
## of the way there is still, in any measure that falls
## as it goes; INF when there is no way to measure.
func note_progress(delta: float, left: float) -> void:
	var key: Variant = current_key()
	# (errands are named by numbers, words and tiles, which cannot be compared with each other)
	if typeof(key) != typeof(_last_key) or key != _last_key:
		if _last_key != null and float(lost.get(_last_key, 0.0)) > 0.0:
			# it turned to something else still held up
			MatchRecorder.event(wizard, "held",
				{"id": wizard.get_instance_id(), "lasted": snappedf(float(lost[_last_key]), 0.01),
				"left_it": true})
		_last_key = key
	if key == null:
		return
	if left < float(_best.get(key, INF)):
		if float(lost.get(key, 0.0)) > 0.0 and _best.has(key):
			MatchRecorder.event(wizard, "held",
				{"id": wizard.get_instance_id(), "lasted": snappedf(float(lost[key]), 0.01)})
		_best[key] = left
		lost.erase(key)
		_fails.erase(key)
		return
	lost[key] = float(lost.get(key, 0.0)) + delta


## Something it tried for this errand came to nothing (see `_score` for what that costs it).
func failed(key: Variant) -> void:
	_fails[key] = int(_fails.get(key, 0)) + 1


## The ground has changed: what could not be done may be done now.
func forget_failures() -> void:
	lost.clear()
	_best.clear()
	_fails.clear()


## What it has lost on the errand it is on.
func lost_now() -> float:
	var key: Variant = current_key()
	return float(lost.get(key, 0.0)) + float(_fails.get(key,
		0)) / 2.0 / BrainPriors.num("cast_rate") if key != null else 0.0


## A use there is for stamina on an errand: the dearest value of its kind is kept.
func _want_for(use: String, stamina: float, points: float) -> void:
	if (stamina > 0.0 and points > 0.0
			and (not brain.uses.has(use) or points > float(brain.uses[use][1]))):
		brain.uses[use] = [stamina, points]


func _seconds(tiles: float) -> float:
	var pace := Wizard.SPEED * (BodyStates.pace("hasted") if wizard.haste_time > 0.0 else 1.0)
	return tiles * WizardRoute.TILE / pace


## What would be lost by being at a place.
func _risk(feet: Vector2) -> float:
	return (brain.threat.rate_at(feet) + brain.threat.hazard_at(feet)) / BrainPriors.num("cast_rate")


## The way to a page (or a place to look at) over the ground it has seen. A search is paid for
## out of the match's budget, as
## planning is, so a busy world does not have every brain search for every page in one tick (time
## slicing): when it has not been granted enough it goes on with the way it last found (null when it
## has found none).
func paid_path(start: Vector2i, stand: Vector2i, id: Variant) -> Variant:
	var kept: Dictionary = _page_ways.get(id, {})
	if not kept.is_empty() and kept["from"] == start and kept["to"] == stand:
		return kept["path"]
	_credit += brain.plan_budget.take(brain, SEARCH_UNITS - _credit)
	if _credit >= SEARCH_UNITS:
		_credit -= SEARCH_UNITS
		if _page_ways.size() > 64:
			_page_ways.clear()
		var found: Array[Vector2i] = brain.travel.known_path(start, stand)
		_page_ways[id] = {"from": start, "to": stand, "path": found}
		return found
	return kept.get("path")


func _pages(start: Vector2i) -> void:
	# a bottle is a bond, scored as a page is (see _bond_value), and is read the same way
	var pages: Array = brain.notice.known(&"pages") + brain.notice.known(&"bottles")
	_page_turn += 1
	for k in pages.size():
		var pickup: SeenPage = pages[(k + _page_turn) % pages.size()]
		if (not pickup.gives(wizard.ledger) or (pickup.mirage() and brain.wise_to_mirages)
				or not brain.seen_pages.has(pickup.node_id)):
			continue
		var tile := brain.tile_of(pickup.global_position)
		var stand: Vector2i = wizard.nav.nearest(tile)
		var path: Array[Vector2i] = []
		if brain.travel.takes_from(stand, pickup):
			var searched: Variant = paid_path(start, stand, pickup.node_id)
			if searched == null:
				continue  # (not searched for yet: it is weighed when the budget allows)
			path = searched
			if path.is_empty() and stand == start:
				path = [start]
		var known := not path.is_empty()
		# (nothing is known of the harm or the leaps over ground it has not seen)
		var seen_way: Array[Vector2i] = path if known else brain.travel.no_path()
		var tiles := WorldNav.length(path) if known else Vector2(stand - start).length()
		# a page of spells it does not hold is worth what they would do (by school); a copy of one
		# it holds is worth the level it adds
		var value := 0.0
		if pickup.bottle() != "":
			value = _bond_value(pickup.bottle())
			# worth nothing or less: not walked to (the read refuses it: BrainTravel._worth_reading)
			if value <= 0.0:
				continue
		elif pickup.sealed() != "":
			value = _sealed_value(pickup)  # what it may hold, by the draw's odds (see _sealed_value)
		elif not pickup.new_pages(wizard.ledger).is_empty():
			for school: String in pickup.schools():
				value += school_value(school)
			if pickup.schools().is_empty():
				value = _chant_value() * pickup.new_pages(wizard.ledger).size()
			else:
				value *= maxf(float(pickup.new_pages(wizard.ledger).size()) / pickup.schools().size(), 1.0)
		value += _level_gain(pickup) if pickup.sealed() == "" else 0.0
		value -= _risk(pickup.global_position)
		var harm := _walk_harm(seen_way)
		var spent := _leap_price(seen_way)
		var key := pickup.node_id
		if not path.is_empty():
			scored.append({"kind": "page", "page": pickup, "stand": stand, "path": seen_way, "spells": false,
				"value": value - harm - spent, "gross": value, "harm": harm,
				"rate": _score(value - harm - spent, _seconds(tiles), key)})
		# a way by its spells is another way to the same page, with its own price
		if path.is_empty() or (harm > 0.0 and MoveQueries.can_go_by_spells(brain)):
			_page_by_spells(pickup, stand, value, _seconds(tiles), not path.is_empty())


## What one more level of the spells a page holds is worth to this wizard: the blow the spells
## it knows would do at one level up, less the blow they do now, in the same picture a page of
## new spells is valued in (`school_value`), so a copy of a known spell is weighed by what it adds.
## What bonding with a familiar of `school` is worth (33_familiars.md step 8): the three levels it
## adds to
## the spells this wizard knows of that school, less what the familiar it has now gives up if it is
## swapped. Both are the same level gain the page scoring uses, counted over the three levels.
func _bond_value(school: String) -> float:
	# `_level_gain_of(names, bonus)` is the gain from a spell's level now to its level plus bonus
	# plus one. The school it bonds gains FAMILIAR_LEVELS levels: bonus FAMILIAR_LEVELS - 1. The
	# familiar it gives up takes those levels away: a negative bonus of FAMILIAR_LEVELS + 1, whose
	# gain is negative.
	var gain := _level_gain_of(_known_of(school), Ledger.FAMILIAR_LEVELS - 1)
	var current: String = wizard.ledger.familiar
	if current != "":
		gain += _level_gain_of(_known_of(current), -Ledger.FAMILIAR_LEVELS - 1)
	# the pages still to come, drawn with a lean to the school (one worth per familiar: antisymmetric)
	return gain + _future_worth(school) - _future_worth(current)


## The pages still to come, each worth its draw with that lean (estimate_priors "future_pages").
func _future_worth(familiar: String) -> float:
	var key := str([familiar, _biome(), wizard.ledger.version])
	if not _future_cache.has(key):
		var pages := BrainPriors.num("future_pages")
		_future_cache[key] = pages * _expected_lean(_usable_pages(), familiar, true)
	return _future_cache[key]


## _expected_lean, where a familiar adds its levels to every spell of its school.
## The made-up rival a kit and its states are worked against: the picture of itself, nothing on it.
func _work_body() -> Dictionary:
	var target: Dictionary = brain.picture.me.duplicate()
	target.merge({"wet": false, "oiled": false, "burn_left": 0.0, "burning": false, "frozen": false,
		"held": false, "held_for": 0.0, "hexed": false, "stone": false, "bear": false, "veil": 0,
		"submerged": false, "drawing": false, "chanting": false, "dazed": false, "slowed": false,
		"strength": Wizard.MAX_STAMINA, "left": {}, "vel": Vector2(Wizard.SPEED, 0.0)}, true)
	return target


## The spells this wizard knows of a school, by name.
func _known_of(school: String) -> Array:
	var out := []
	for name: String in SpellData.spells:
		if wizard.ledger.knows_spell(name) and SpellData.spells[name].school == school:
			out.append(name)
	return out


func _level_gain(pickup: SeenPage) -> float:
	return _level_gain_of(pickup.spells_on())


## The same for any spells by their names: what each known one would gain from a level more.
func _level_gain_of(names: Array, bonus := 0, new := false) -> float:
	var known := []
	var up := {}
	var gain := 0.0
	var missing := Wizard.MAX_STAMINA - wizard.max_stamina
	for name: String in names:
		# (a spell not held is worked at level 1 when `new` asks for it, as it would be learned)
		if not wizard.ledger.knows_spell(name) and not new:
			continue
		var spell: Spell = SpellData.spells[name]
		var held := wizard.ledger.knows_spell(name)
		var level := (wizard.ledger.level(name) if held else 1) + bonus  # (a familiar's levels)
		if not spell.strikes.is_empty():
			known.append(name)
			up[name] = level + 1
		elif spell.heals():
			# (a heal is worth what it gives, raw, as in `school_value`)
			gain += (maxf(SpellFacts.net_heal(name, false, missing, false, level + 1), 0.0)
				- maxf(SpellFacts.net_heal(name, false, missing, false, level), 0.0))
	# a level takes 2% off a spell's stamina cost (Spell.cost_at), priced as the brain prices a cast
	for name: String in names:
		if not wizard.ledger.knows_spell(name) and not new:
			continue
		var spell_c: Spell = SpellData.spells[name]
		var base := wizard.ledger.level(name) if wizard.ledger.knows_spell(name) else 1
		var casts_c := BrainPriors.casts_per_fight(name) * BrainPriors.num("fights")
		gain += (brain.stamina_value.price(spell_c.cost_at({}, base))
			- brain.stamina_value.price(spell_c.cost_at({}, base + bonus + 1))) * casts_c
	# a level changes what a spell's states last (slow, freeze, throw): AttackModel.states_worth
	for name: String in known:
		var spell_s: Spell = SpellData.spells[name]
		var body := _work_body()
		var rate := BrainPriors.num("harm_rate")
		var base_s := wizard.ledger.level(name) if wizard.ledger.knows_spell(name) else 1
		var casts_s := BrainPriors.casts_per_fight(name) * BrainPriors.num("fights")
		gain += (AttackModel.states_worth(spell_s, body, rate, rate, base_s + bonus + 1)
			- AttackModel.states_worth(spell_s, body, rate, rate, base_s)) * casts_s
	if not known.is_empty():
		var blows := _kit_blow(known, up) - _kit_blow(known)
		gain += (blows * BrainPriors.num("cast_rate") * brain.threat.worth_now()
			* BrainPriors.num("fight_seconds") * BrainPriors.num("fights"))
	return gain


## What a sealed page is worth to this wizard (33_familiars.md step 8; the picture's sources are
## 23 s.27 and 27a: a page's worth is what the picture gives, with no figure of its own). A sealed
## page
## does not say what it holds, so it is worth the expectation over what it may hold: the spells the
## world can use for a copy or a stack, and every page the world can use for any other. A starting
## pile holds one starter of each kind. Each candidate is worth what that page would be to this
## wizard
## (`_page_worth`). A familiar leans the draw to its school (Pages.FAMILIAR_ODDS), as it does the
## draw.
func _sealed_value(pickup: SeenPage) -> float:
	var kind := pickup.sealed()
	var key := [kind, _biome(), wizard.ledger.familiar, wizard.ledger.version]
	if _sealed_cache.has(str(key)):
		var cached: float = _sealed_cache[str(key)]
		return cached * pickup.count() if kind == "stack" else cached
	var worth := _worth_of_sealed(kind)
	_sealed_cache[str(key)] = worth
	return worth * pickup.count() if kind == "stack" else worth


## The worth of one sealed page of this kind (see `_sealed_value`; a stack is one page of its
## three).
## Cached by `_sealed_value`: the same for every page of a kind until the book changes.
func _worth_of_sealed(kind: String) -> float:
	var banned := Pages.unusable_in(_biome())
	var usable := _usable_pages()
	if kind == "start":
		var total := 0.0
		for list: Array in [Pages.RANGED, Pages.MOVES, Pages.DEFENCES, Pages.HEALS]:
			var starters: Array = []
			for name in list:
				if not banned.has(name):
					starters.append(name)
			total += _expected_of(starters)
		return total
	if kind == "copy" or kind == "stack":
		return _expected_of(usable.filter(func(name: String) -> bool: return SpellData.spells.has(name)))
	return _expected_of(usable)


## The worth of a page drawn from these candidates, by the familiar's lean (see `_sealed_value`).
func _expected_of(pool: Array) -> float:
	return _expected_lean(pool, wizard.ledger.familiar)


## Every page this world can lay for this wizard's biome (the biome bans some).
func _usable_pages() -> Array:
	var banned := Pages.unusable_in(_biome())
	var out: Array = []
	for name in Pages.every():
		if not banned.has(name):
			out.append(name)
	return out


## The worth of a page drawn from `pool` with a familiar of `familiar` ("" for none): the draw leans
## to its school with Pages.FAMILIAR_ODDS.
func _expected_lean(pool: Array, familiar: String, levels := false) -> float:
	var own: Array = []
	var rest: Array = []
	for name: String in pool:
		if familiar != "" and PagePickup.schools_of(name, []).has(familiar):
			own.append(name)
		else:
			rest.append(name)
	if own.is_empty():
		return _mean_worth(rest)
	if rest.is_empty():
		return _mean_worth(own, levels)
	var own_mean := _mean_worth(own, levels)
	return Pages.FAMILIAR_ODDS * own_mean + (1.0 - Pages.FAMILIAR_ODDS) * _mean_worth(rest)


func _mean_worth(names: Array, levels := false) -> float:
	if names.is_empty():
		return 0.0
	var total := 0.0
	for name: String in names:
		var worth := _page_worth(name)
		if levels and not name.begins_with("chant:"):
			# a familiar adds its levels to the spell, held or not: held, it gains them; unheld, it is
			# worth its school plus them from level 1
			var gain := _level_gain_of([name], Ledger.FAMILIAR_LEVELS - 1, true)
			worth = gain if wizard.ledger.knows(name) else worth + gain
		total += worth
	return total / names.size()


## What one page would be worth to this wizard: a new spell is its school's worth; a spell held is
## what a
## level more gains; a chant is its worth when not yet said, and nothing once it is held (chants do
## not
## level).
func _page_worth(name: String) -> float:
	if name.begins_with("chant:"):
		if wizard.ledger.knows(name):
			return 0.0
		return maxf(brain.self_model.chant_value(name.trim_prefix("chant:")), 0.0)
	if wizard.ledger.knows(name):
		return _level_gain_of([name])
	return school_value(SpellData.spells[name].school)


## The biome of the world this wizard is in ("" when there is none).
func _biome() -> String:
	var arena := wizard.get_parent() as Arena
	if arena == null or arena.state == null:
		return ""
	return arena.state.current_biome()


## The page by a way its spells make. Until the way has been thought out its price is not known, and
## it is weighed as costing nothing, so that it gets thought of;
## after that, its stamina and the blood it takes are counted against the page.
func _page_by_spells(pickup: SeenPage, stand: Vector2i, value: float, seconds: float,
	walkable: bool) -> void:
	var tile := MoveQueries.stand_near(brain, pickup.global_position,
		ceili(PagePickup.REACH_X / WizardRoute.TILE))
	if tile != WorldNav.NONE and brain.go.ask_before(tile):
		return
	var cost := 0.0
	if tile != WorldNav.NONE and brain.go.has_thought(tile):
		if walkable and not brain.go.by_spells():
			return  # (the way it thought of is the walk, which is weighed already)
		var legs := brain.go.way_legs()
		cost = brain.stamina_value.price(MoveQueries.stamina_of_way(legs)) + MoveQueries.max_of_way(legs)
		seconds = MoveQueries.seconds_of_way(brain.go.way_legs())
	scored.append({"kind": "page", "page": pickup, "stand": stand, "path": brain.travel.no_path(),
		"spells": true, "value": value, "cost": cost,
		"rate": _score(value - cost, seconds, pickup.node_id)})


## The way on foot over ground it has seen; empty with none.
func _known_way(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	return brain.travel.known_path(from, to)


## How far it is along a way, in tiles; as the crow flies where it knows none.
func _way_tiles(way: Array[Vector2i], from: Vector2i, to: Vector2i) -> float:
	return WorldNav.length(way) if not way.is_empty() else Vector2(to - from).length()


## What the stamina its leaps spend is worth. (Stamina comes back; the maximum stamina that harm
## takes does not, and is counted by `_walk_harm`.)
func _leap_price(path: Array) -> float:
	var leaps := 0
	for k in range(1, path.size()):
		leaps += 1 if WorldNav.leaps(path[k - 1], path[k]) else 0
	return brain.stamina_value.price(Wizard.JUMP_COST * leaps) if leaps > 0 else 0.0


## The points walking a way would take. A way that would take all it has is no way at all.
func _walk_harm(path: Array[Vector2i]) -> float:
	var harm: float = brain.threat.walk_harm(path)
	return INF if harm >= wizard.max_stamina else harm


func _portals(start: Vector2i) -> void:
	var found: Dictionary = brain.explore.nearest_portal(start)
	if found.has("portal"):
		var harm := _walk_harm(found["path"])
		var gross := explore_rate() * BrainPriors.num("fight_seconds")  # new ground to look over
		var value := gross - harm - _leap_price(found["path"])
		scored.append({"kind": "portal", "portal": found["portal"], "path": found["path"], "value": value,
			"gross": gross, "harm": harm,
			"rate": _score(value, _seconds(WorldNav.length(found["path"])), found["portal"]["id"])})


func _rivals(start: Vector2i) -> void:
	for foe: Dictionary in brain.picture.foes:
		var to: Vector2i = wizard.nav.nearest(brain.tile_of(foe["feet"]))
		var way := _known_way(start, to)
		var harm := _walk_harm(way)
		var gross := fight_value(foe)
		if gross <= 0.0:
			continue
		# (a rival past a walk that costs too much is still an errand: a way by spells may be had to them)
		var value := gross - harm - _leap_price(way)
		scored.append({"kind": "foe", "to": to, "value": value, "harm": harm, "gross": gross,
			"foe": (foe["w"] as Wizard).get_instance_id(),
			"rate": _score(value, _seconds(_way_tiles(way, start, to)),
			"foe %d" % (foe["w"] as Wizard).get_instance_id())})


func _gates(start: Vector2i) -> void:
	for gate: Dictionary in brain.notice.gates():
		if brain.gates.clearing_spell(gate["kind"]) == "" or brain.gates.gate_open(gate["entry"]):
			continue
		var floor_tile: Vector2i = gate["outside"] + Vector2i(0, -1)
		var stand: Vector2i = wizard.nav.nearest(floor_tile)
		var spell_name: String = brain.gates.clearing_spell(gate["kind"])
		if Vector2(stand - floor_tile).length() > SpellData.spells[spell_name].strike_reach:
			continue
		var way := _known_way(start, stand)
		var harm := _walk_harm(way)
		var cost: float = SpellData.spells[spell_name].cost_at({}, wizard.ledger.level(spell_name))
		var gross: float = _mean_page_value() - brain.stamina_value.price(cost)
		var value := gross - harm - _leap_price(way)
		_want_for("gate", cost, _mean_page_value())
		scored.append({"kind": "gate", "gate": gate, "stand": stand, "value": value, "gross": gross,
			"harm": harm,
			"rate": _score(value, _seconds(_way_tiles(way, start, stand)) + brain.draw_time(spell_name),
			brain.gates.gate_key(gate))})


## A room's way out: what lies past it is as unknown as any page, and it is the only way on.
func _way_out(start: Vector2i) -> void:
	for exit: Sighting in brain.notice.known(&"exit_points").slice(0, 1):
		var to: Vector2i = wizard.nav.nearest(brain.tile_of(exit.global_position))
		var way := _known_way(start, to)
		var harm := _walk_harm(way)
		var gross := _mean_page_value()
		var value := gross - harm - _leap_price(way)
		scored.append({"kind": "exit", "to": to, "value": value, "gross": gross, "harm": harm,
			"rate": _score(value, _seconds(_way_tiles(way, start, to)), "exit")})


func _unseen() -> void:
	scored.append({"kind": "explore", "rate": explore_rate()})


## Points a second that going looking brings: pages and rivals are each come upon at the rate
## recorded play found them. Pages lie only on ground not yet looked
## at; rivals move, so there is always a rival to come upon. As pages are worth less to it, or the
## ground runs out, looking becomes hunting.
func explore_rate() -> float:
	# (in the sky pages go on rising)
	var pages := (BrainPriors.num("page_rate") * _mean_page_value() if wizard.flying
			or brain.explore.ground_left() else 0.0)
	# a fight it would come off worse in it need not take up, so one met is never worth less than
	# nothing; nor more than a whole rival's strength
	var meeting := clampf(unknown_trade() * BrainPriors.num("fight_seconds"), 0.0,
		Wizard.MAX_STAMINA * brain.threat.worth_now())
	return pages + BrainPriors.num("meet_rate") * meeting


## Takes up the option by its kind: walks to it, or starts the thinking it needs first.
func _take(start: Vector2i, option: Dictionary) -> bool:
	match option["kind"]:
		"page":
			return _take_page(start, option)
		"portal":
			brain.goal = "portal"
			brain.travel.goal_portal = option["portal"]
			_follow(option["path"])
			return true
		"foe":
			return _take_foe(start, option)
		_:
			return _take_gate_or_explore(start, option)


## A page: by a way on foot, or by a way worked out with its spells when there is none on foot.
func _take_page(start: Vector2i, option: Dictionary) -> bool:
	if option["spells"]:  # no way there on foot: a way by its spells
		var tile := MoveQueries.stand_near(brain, (option["page"] as SeenPage).global_position,
			ceili(PagePickup.REACH_X / WizardRoute.TILE))
		if tile == WorldNav.NONE or brain.go.ask_before(tile):
			failed(key_of(option))
			return false
		var said := brain.go.ask(tile)
		if said == "none":
			return false
		if said == "found":
			_want_for("errand", MoveQueries.stamina_of_way(brain.go.way_legs()), option["value"])
		brain.goal = "page"
		brain.travel.goal_page = option["page"]
		# while it works the way out it stands: wandering off would set the working out going again from
		# wherever it had got to
		brain.route.clear()
		if said == "found":
			brain.go.set_out()
		return true
	var path: Array[Vector2i] = []
	path.assign(option["path"])
	if path.is_empty():
		path = brain.explore.toward_known(start, option["stand"])
	if path.is_empty():
		failed(key_of(option))
		return false
	brain.goal = "page"
	brain.travel.goal_page = option["page"]
	_follow(path)
	return true

## A wizard to hunt: by a way on foot, or by a way worked out with its spells.
func _take_foe(start: Vector2i, option: Dictionary) -> bool:
	var hunt: Array[Vector2i] = brain.travel.find_path(start, option["to"])
	_hunted = option["foe"]
	var near := MoveQueries.stand_near(brain, MoveMap.feet(option["to"]), 2)
	# a way by its spells: over a wall, up to a ledge
	if near != WorldNav.NONE and MoveQueries.can_go_by_spells(brain) and not brain.go.ask_before(near):
		var value: float = option["gross"]
		var on_foot := _score(option["value"], _seconds(WorldNav.length(hunt)),
			"foe %d" % _hunted) if not hunt.is_empty() else -INF
		if brain.go.has_thought(near):
			if brain.go.by_spells():
				_want_for("errand", MoveQueries.stamina_of_way(brain.go.way_legs()), value)
			var by := _score(
				value - brain.stamina_value.price(MoveQueries.stamina_of_way(brain.go.way_legs()))
						- MoveQueries.max_of_way(brain.go.way_legs()),
				MoveQueries.seconds_of_way(brain.go.way_legs())
			)
			if brain.go.by_spells() and by > maxf(on_foot, 0.0):
				# (if it has moved since it thought, it thinks again from where it stands)
				var said := brain.go.ask(near)
				if said != "none":
					brain.goal = "foe"
					brain.route.clear()
					if said == "found":
						brain.go.set_out()
					return true
		var asked := ""
		if not brain.go.has_thought(near):
			asked = brain.go.ask(near)  # it begins to think of it, and walks meanwhile
		# (in the air it cannot begin yet: it keeps the errand, and thinks once it is down)
		if hunt.is_empty() and asked == "thinking":
			brain.goal = "foe"
			brain.route.clear()  # with no way on foot it stands while it works one out
			return true
	if hunt.is_empty() or float(option["value"]) <= 0.0:
		return false
	brain.goal = "foe"
	_follow(hunt)
	return true

## A gate to go through, a way out of the place, or somewhere to explore.
func _take_gate_or_explore(start: Vector2i, option: Dictionary) -> bool:
	match option["kind"]:
		"gate":
			var way: Array[Vector2i] = brain.travel.find_path(start, option["stand"])
			if way.is_empty():
				failed(key_of(option))
				return false
			if brain.goal != "gate" or brain.gates.goal_gate != option["gate"]:
				brain.gates.gate_gone = 0
			brain.goal = "gate"
			brain.gates.goal_gate = option["gate"]
			_follow(way)
			return true
		"exit":
			return brain.travel.make_for(start, option["to"])
		"explore":
			if (brain.goal == "explore" and not brain.route.done()
					and lost_now() <= _seconds(brain.route.remaining())):
				return true
			return brain.explore.choose_explore(start)
	return false

## What the way it is on is for, in points: what the errand brings, before anything the way takes.
## Looking about has no one thing at its end, so it is what the
## seconds still to walk are worth.
func worth_of_way() -> float:
	for option: Dictionary in scored:
		if option["kind"] == brain.goal and option.has("gross") and _is_current(option):
			return float(option["gross"])
	return maxf(rate, explore_rate()) * _seconds(brain.route.remaining())


## What giving up the way it is on would lose: what it is for, less what the next best errand would
## bring in the time it would have taken (the marginal value
## theorem's comparison of rates, Charnov 1976).
func lost_by_giving_up() -> float:
	var other := 0.0
	for option: Dictionary in scored:
		if not _is_current(option):
			other = maxf(other, float(option["rate"]))
	return maxf(worth_of_way() - other * _seconds(brain.route.remaining()), 0.0)


## Whether an errand is the one it is on.
func _is_current(option: Dictionary) -> bool:
	if option["kind"] != brain.goal:
		return false
	match brain.goal:
		"page":
			return brain.travel.goal_page == option["page"]
		"foe":
			return option["foe"] == _hunted
		"portal":
			return option["portal"]["id"] == brain.travel.goal_portal.get("id")
		"gate":
			return option["gate"] == brain.gates.goal_gate
	return true


## Takes a way, unless it is already on its way to the same place: a way set afresh at every look
## would forget how long it has been held up on it.
func _follow(path: Array) -> void:
	if not brain.route.done() and not path.is_empty() and brain.route.last() == path.back():
		return
	var way: Array[Vector2i] = []
	way.assign(path)
	brain.route.set_path(way)


## What one more page of a school is worth: over the spells of it that it does not hold, how much
## more its best blow would do, at the distances fights are
## fought at, for the fights a world usually brings; what a heal in it would give back; and for the
## rest, what it has judged casting each to be worth in its fights, times the casts a fight those
## who hold it make.


func school_value(school: String) -> float:
	if wizard.ledger.version != _school_book:
		# a page was read: each school is worked out again, one after another a second apart (all
		# at once was a 9 ms tick), and what it had is what it goes on with until its turn
		_school_book = wizard.ledger.version
		var turn := 0
		for known: String in SpellData.SCHOOL_BUTTONS:
			_school_at[known] = minf(float(_school_at.get(known, 0.0)), brain.clock + float(turn))
			turn += 1
	if _school.has(school) and brain.clock < float(_school_at.get(school, 0.0)):
		return _school[school]
	var held := []
	for name: String in SpellData.that_strike():
		if wizard.ledger.knows_spell(name):
			held.append(name)
	var now := _kit_blow(held)
	var gain := 0.0
	var count := 0
	for name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[name]
		if spell.school != school or wizard.ledger.knows_spell(name):
			continue
		count += 1
		if not spell.strikes.is_empty():
			var with := held.duplicate()
			with.append(name)
			gain += ((_kit_blow(with) - now) * BrainPriors.num("cast_rate") * brain.threat.worth_now()
					* BrainPriors.num("fight_seconds") * BrainPriors.num("fights"))
		elif spell.heals():
			# (a page need not be cast: it is never worth less than nothing)
			gain += maxf(SpellFacts.net_heal(name, false, Wizard.MAX_STAMINA - wizard.max_stamina), 0.0)
		else:
			# (none yet: what it would be worth this moment)
			# (worked out only when it has not been judged in a fight: `get` with the sum as its
			# default worked it out every time)
			var seen: Array = _cast_worth.get(name, [])
			if seen.is_empty():
				seen = [maxf(brain.self_model.spell_value(name) - brain.hands.cost_of(name), 0.0), 1]
			gain += (float(seen[0]) / float(seen[1]) * BrainPriors.casts_per_fight(name)
					* BrainPriors.num("fights"))
	_school[school] = gain / count if count > 0 else 0.0
	# (each school is due at its own time, one after another through the span, so that a look
	# works out one or two, not all seven at once: that was a 9 ms tick every few seconds)
	var turn := float(SpellData.SCHOOL_BUTTONS.keys().find(school)) / SpellData.SCHOOL_BUTTONS.size()
	_school_at[school] = brain.clock + BANDS_EVERY * (1.0 + turn) * 0.5
	return _school[school]


## Looks at what casting one of the spells that neither strike nor heal would gain now, over its
## stamina and time, held or not, each in turn (one a look: a computing budget), so that
## what a page of one is worth is the mean of what it has judged in its own fights, by the same
## reckoning it casts by.
func sample_casting() -> void:
	if _others.is_empty():
		_others = (SpellData.spells.keys().filter(func(name: String) -> bool:
				return SpellData.spells[name].strikes.is_empty() and not SpellData.spells[name].heals()))
	_turn = (_turn + 1) % _others.size()
	var name: String = _others[_turn]
	var row: Array = _cast_worth.get(name, [0.0, 0])
	var gain: float = brain.self_model.spell_value(name) - brain.hands.cost_of(name)
	if gain > 0.0:  # (what it is worth when it would be cast: it is not cast otherwise)
		_cast_worth[name] = [float(row[0]) + gain, int(row[1]) + 1]


## What the best blow of a kit does on average against a whole rival at the distances fights are
## fought at.
func _kit_blow(names: Array, levels := {}) -> float:
	# (the names, the levels and the book's version go into the key: the body it is worked against is a
	# made-up one, and a copy of a page changes the levels)
	var key := ",".join(PackedStringArray(names)) + str(levels) + "|%d" % wizard.ledger.version
	if not _blows.has(key):
		if _blows.size() > 512:
			_blows.clear()
		_blows[key] = _work_kit_blow(names, levels)
	return _blows[key]


func _work_kit_blow(names: Array, levels: Dictionary) -> float:
	var target := _work_body()
	var bands := BrainPriors.distances()
	var total := 0.0
	for gap: float in bands:
		var best := 0.0
		for name: String in names:
			var spell: Spell = SpellData.spells[name]
			# (a spell not yet known is worked at level 1, as it would be learned)
			var level := int(levels.get(name, maxi(1, wizard.ledger.level(name))))
			var does := spell.strikes_at(level)
			if gap > float(does.get("reach",
				does.get("half", 0.0) if does["by"] in ["front", "around"] else INF)):
				continue
			best = maxf(best,
				AttackModel.harm_to(spell, target, gap, level) * AttackModel.landing(does,
				AttackModel.warning(does, gap, BrainStrokes.usual_stroke(name, 1.0)), target))
		total += best * float(bands[gap])
	return total


func _mean_page_value() -> float:
	var total := 0.0
	for school: String in SpellData.SCHOOL_BUTTONS:
		total += school_value(school)
	return total / SpellData.SCHOOL_BUTTONS.size()


## What one more chant would be worth: the mean over those it does not hold of what saying each
## would do for it as it stands.
func _chant_value() -> float:
	var total := 0.0
	var count := 0
	for id: String in RitualInput.RITUALS:
		if not wizard.ledger.knows_chant(id):
			count += 1
			total += maxf(brain.self_model.chant_value(id), 0.0)
	return total / count if count > 0 else 0.0
