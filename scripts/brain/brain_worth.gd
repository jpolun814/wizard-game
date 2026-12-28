class_name BrainWorth
extends RefCounted

## What things are worth to this wizard's brain: a spell's worth, a page's, a familiar's bond, the
## school of a page, and the blows a kit does. Moved out of BrainGoals (issue #45) so that each job
## has its own script; the numbers are the same, only where they are written has changed.

var brain: WizardBrain
var wizard: Wizard

# spell name -> [sum, count, sum of what a level more would have added, sum of the levels judged at]
# of what casting it was judged worth, in its fights
var cast_worth := {}

var _school := {}        # school -> what one more page of it is worth, as last worked out
var _school_at := {}      # school -> the clock it is next due to be worked out again
## The same kind of page is worth the same, so `sealed_value` keeps each kind's worth until the
## book
## changes (keyed by the kind, the biome, the familiar and the book's version).
var _sealed_cache := {}
var _future_cache := {}
var _others: Array = []
var _turn := -1
var _school_book := -1   # how many pages it held when that was worked out
var _blows := {}  # spell names -> what kit_blow came to
var _at := {}     # "name|level" -> its blow at each distance (see _blows_at)
# The made-up rival is the same at every asking (all that is read of it, `work_body` sets), so what
# a cast comes to against it hangs on the spell, its level and the distance alone, and is kept.
var _rival := {}       # that body, for the sums that only read it
var _states := {}      # "name|level" -> what its states are worth on it (see _states_by_share)
var _lands := {}       # "name|level" -> {distance: the chance a cast finds it, thrown as it is}
var _spell_worth_cache := {}  # "name|level" -> cached spell_worth (cleared on book/clock)
var _bond_cache := {}         # [school, biome, familiar, version] -> cached bond_value
var _worth_book := -1
var _worth_until := -1.0


func _init(owner: WizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## What one more level of the spells a page holds is worth to this wizard: the blow the spells
## it knows would do at one level up, less the blow they do now, in the same picture a page of
## new spells is valued in (`school_value`), so a copy of a known spell is weighed by what it adds.
## What bonding with a familiar of `school` is worth (33_familiars.md step 8): the three levels it
## adds to
## the spells this wizard knows of that school, less what the familiar it has now gives up if it is
## swapped. Both are the same level gain the page scoring uses, counted over the three levels.
func _sync_worth_cache() -> void:
	if wizard.ledger.version != _worth_book or brain.clock >= _worth_until:
		_worth_book = wizard.ledger.version
		_worth_until = brain.clock + BrainGoals.BANDS_EVERY
		_spell_worth_cache.clear()
		_bond_cache.clear()
		_sealed_cache.clear()
		_future_cache.clear()


func bond_value(school: String) -> float:
	_sync_worth_cache()
	var current: String = wizard.ledger.familiar
	var key := "%s|%s|%s|%d" % [school, _biome(), current, wizard.ledger.version]
	if _bond_cache.has(key):
		return _bond_cache[key]
	# `level_gain_of(names, bonus)` is the gain from a spell's level now to its level plus bonus
	# plus one. The school it bonds gains FAMILIAR_LEVELS levels: bonus FAMILIAR_LEVELS - 1. The
	# familiar it gives up takes those levels away: a negative bonus of FAMILIAR_LEVELS + 1, whose
	# gain is negative.
	var gain := level_gain_of(known_of(school), Ledger.FAMILIAR_LEVELS - 1)
	if current != "":
		gain += level_gain_of(known_of(current), -Ledger.FAMILIAR_LEVELS - 1)
	# the pages still to come, drawn with a lean to the school (one worth per familiar: antisymmetric)
	var result := gain + future_worth(school) - future_worth(current)
	_bond_cache[key] = result
	return result


## The pages still to come, each worth its draw with that lean (estimate_priors "future_pages").
func future_worth(familiar: String) -> float:
	_sync_worth_cache()
	var key := str([familiar, _biome(), wizard.ledger.version])
	if not _future_cache.has(key):
		var pages := BrainPriors.num("future_pages")
		_future_cache[key] = pages * expected_lean(usable_pages(), familiar, true)
	return _future_cache[key]


## expected_lean, where a familiar adds its levels to every spell of its school.
## The made-up rival a kit and its states are worked against: the picture of itself, nothing on it.
func work_body() -> Dictionary:
	var target: Dictionary = brain.picture.me.duplicate()
	target.merge({"wet": false, "oiled": false, "burn_left": 0.0, "burning": false, "frozen": false,
		"held": false, "held_for": 0.0, "hexed": false, "stone": false, "bear": false, "form": "",
		"veil": 0,
		"submerged": false, "drawing": false, "chanting": false, "dazed": false, "pace": Wizard.SPEED,
		"strength": Wizard.MAX_STAMINA, "left": {}, "vel": Vector2(Wizard.SPEED, 0.0)}, true)
	return target


## The spells this wizard knows of a school, by name.
func known_of(school: String) -> Array:
	var out := []
	for name: String in SpellData.spells:
		if wizard.ledger.knows_spell(name) and SpellData.spells[name].school == school:
			out.append(name)
	return out


func level_gain(pickup: SeenPage) -> float:
	return level_gain_of(pickup.spells_on())


## The same for any spells by their names: what each known one would gain from a level more.
func level_gain_of(names: Array, bonus := 0, new := false) -> float:
	var gain := 0.0
	for name: String in names:
		# (a spell not held is worked at level 1 when `new` asks for it, as it would be learned)
		var held := wizard.ledger.knows_spell(name)
		if not held and not new:
			continue
		var base := wizard.ledger.level(name) if held else 1
		gain += spell_worth(name, base + bonus + 1) - spell_worth(name, base)
	return gain


## What a spell is worth to hold at `level`, over the casts it gets in the fights: what one cast
## does (its blow against the made-up rival, and the states it puts on a body, in the caster's
## points), less what the cast costs, times the casts. It is judged where the choice to cast is
## made, at each distance fights are fought at: a cast that would lose by it there is not made, and
## brings nothing. The kit-max (kit_blow over the whole kit) is not used here: a spell is worth
## what it does, not what it adds to the blows already held.
func spell_worth(name: String, level: int) -> float:
	_sync_worth_cache()
	var cache_key := "%s|%d" % [name, level]
	if _spell_worth_cache.has(cache_key):
		return _spell_worth_cache[cache_key]
	var spell: Spell = SpellData.spells[name]
	var casts := BrainPriors.casts_per_fight(name) * BrainPriors.num("fights")
	if spell.strikes.is_empty():
		# (not an attack: what casting it was judged to gain)
		var non_attack := _gain_judged(name, level) * casts
		_spell_worth_cache[cache_key] = non_attack
		return non_attack
	var price: float = brain.hands.price_at(spell, level)
	var states := _states_by_share(spell, level)
	var blows := _blows_at(name, level)
	var bands := BrainPriors.distances()
	var comes_out := brain.hand.slips.chance_at_level(spell)  # (and only if its hand draws it)
	var per_cast := 0.0
	for gap: float in blows:  # (out of its reach there is no cast to make)
		var blow: float = blows[gap] * brain.threat.worth_now()
		for thrown: Array in _throws_by_share(name, level, gap):
			for row: Array in states:
				per_cast += (float(bands[gap]) * float(row[0]) * float(thrown[0])
					* maxf((blow + float(row[1]) + float(thrown[1])) * comes_out - price, 0.0))
	var result := per_cast * casts
	_spell_worth_cache[cache_key] = result
	return result


## What a cast's throw is worth against the made-up rival `gap` pixels off, as [share of casts,
## worth]. No place is known, so it is the average over the places it knows of in this world: those
## from which it carries them into lava and those from which it does not (`ThrowPrice.page_odds`).
func _throws_by_share(name: String, level: int, gap: float) -> Array:
	var spell: Spell = SpellData.spells[name]
	var does := ThrowPrice.does_of(spell, level)
	if _rival.is_empty():
		_rival = work_body()
		_rival["w"] = wizard  # (asked before its first look, the picture of itself has no one in it)
	var body := _rival
	if not ThrowPrice.matters(does, spell.made_of, body):
		return [[1.0, 0.0]]
	var rate := BrainPriors.num("harm_rate")
	var from := Vector2.ZERO
	var feet := Vector2(gap, 0.0)
	var back := func(there: Vector2) -> float:
		return rate * brain.threat.in_reach(there.distance_to(from))
	var stakes := ThrowPrice.Stakes.new(rate, back.call(feet), back, brain.threat.worth_now())
	var lands := _lands_at(name, level, does, gap)
	var lava: Array = brain.throws.page_odds(does)
	return [
		[lava[0], brain.throws.moved(does, body, feet, from, lava[1], stakes) * lands],
		[1.0 - float(lava[0]), brain.throws.moved(does, body, feet, from, 0.0, stakes) * lands],
	]


## The chance that a cast of a spell finds the made-up rival `gap` pixels off.
func _lands_at(name: String, level: int, does: Dictionary, gap: float) -> float:
	var key := "%s|%d" % [name, level]
	if not _lands.has(key):
		_lands[key] = {}
	var at: Dictionary = _lands[key]
	if not at.has(gap):
		at[gap] = AttackModel.landing(does,
			AttackModel.warning(does, gap, BrainStrokes.usual_stroke(name, 1.0)), _rival)
	return at[gap]


## What a cast of a spell that does not strike gains at `level`: the mean of what it was judged to
## in its fights, and what each level more would have added in those same looks (every level adds
## the same step to what a spell does, see `Spell.grown`), or with no look yet, what it would gain
## now.
func _gain_judged(name: String, level: int) -> float:
	var seen: Array = cast_worth.get(name, [])
	if seen.is_empty():
		return maxf(_cast_gain(name, level), 0.0)
	var looks := float(seen[1])
	var levels_more := level - float(seen[3]) / looks
	return maxf((float(seen[0]) + float(seen[2]) * levels_more) / looks, 0.0)


## What casting a spell for itself would gain it now at `level`, over its stamina and time.
func _cast_gain(name: String, level: int) -> float:
	return brain.self_model.spell_value(name, level) - brain.hands.cost_of(name, level)


## What the states a cast puts on the made-up rival are worth, as [share of casts, worth]: one that
## freezes whoever stays in it is worked for a still and a moving rival, by the measured share of
## engaged seconds spent still.
func _states_by_share(spell: Spell, level: int) -> Array:
	var key := "%s|%d" % [spell.spell_name, level]
	if not _states.has(key):
		_states[key] = _work_states(spell, level)
	return _states[key]


func _work_states(spell: Spell, level: int) -> Array:
	var rate := BrainPriors.num("harm_rate")
	var body := work_body()
	var moving := AttackModel.states_worth(spell, body, rate, rate, level)
	if not spell.strikes_at(level).has("freezes_after"):
		return [[1.0, moving]]
	var share := clampf(BrainPriors.num("still_share"), 0.0, 1.0)
	body["vel"] = Vector2.ZERO
	return [[share, AttackModel.states_worth(spell, body, rate, rate, level)], [1.0 - share, moving]]


## What a sealed page is worth to this wizard (33_familiars.md step 8; the picture's sources are
## 23 s.27 and 27a: a page's worth is what the picture gives, with no figure of its own). A sealed
## page
## does not say what it holds, so it is worth the expectation over what it may hold: the spells the
## world can use for a copy or a stack, and every page the world can use for any other. A starting
## pile holds one starter of each kind. Each candidate is worth what that page would be to this
## wizard
## (`page_worth`). A familiar leans the draw to its school (Pages.FAMILIAR_ODDS), as it does the
## draw.
func sealed_value(pickup: SeenPage) -> float:
	_sync_worth_cache()
	var kind := pickup.sealed()
	var key := [kind, _biome(), wizard.ledger.familiar, wizard.ledger.version]
	if _sealed_cache.has(str(key)):
		var cached: float = _sealed_cache[str(key)]
		return cached * pickup.count() if kind == "stack" else cached
	var worth := worth_of_sealed(kind)
	_sealed_cache[str(key)] = worth
	return worth * pickup.count() if kind == "stack" else worth


## The worth of one sealed page of this kind (see `sealed_value`; a stack is one page of its
## three).
## Cached by `sealed_value`: the same for every page of a kind until the book changes.
func worth_of_sealed(kind: String) -> float:
	var banned := Pages.unusable_in(_biome())
	var usable := usable_pages()
	if kind == "start":
		var total := 0.0
		for list: Array in [Pages.RANGED, Pages.MOVES, Pages.DEFENCES, Pages.HEALS]:
			var starters: Array = []
			for name in list:
				if not banned.has(name):
					starters.append(name)
			total += expected_of(starters)
		return total
	if kind == "copy" or kind == "stack":
		return expected_of(usable.filter(func(name: String) -> bool: return SpellData.spells.has(name)))
	return expected_of(usable)


## The worth of a page drawn from these candidates, by the familiar's lean (see `sealed_value`).
func expected_of(pool: Array) -> float:
	return expected_lean(pool, wizard.ledger.familiar)


## Every page this world can lay for this wizard's biome (the biome bans some).
func usable_pages() -> Array:
	var banned := Pages.unusable_in(_biome())
	var out: Array = []
	for name in Pages.every():
		if not banned.has(name):
			out.append(name)
	return out


## The worth of a page drawn from `pool` with a familiar of `familiar` ("" for none): the draw leans
## to its school with Pages.FAMILIAR_ODDS.
func expected_lean(pool: Array, familiar: String, levels := false) -> float:
	var own: Array = []
	var rest: Array = []
	for name: String in pool:
		if familiar != "" and PagePickup.schools_of(name, []).has(familiar):
			own.append(name)
		else:
			rest.append(name)
	if own.is_empty():
		return mean_worth(rest)
	if rest.is_empty():
		return mean_worth(own, levels)
	var own_mean := mean_worth(own, levels)
	return Pages.FAMILIAR_ODDS * own_mean + (1.0 - Pages.FAMILIAR_ODDS) * mean_worth(rest)


func mean_worth(names: Array, levels := false) -> float:
	if names.is_empty():
		return 0.0
	var total := 0.0
	for name: String in names:
		var worth := page_worth(name)
		if levels and not name.begins_with("chant:"):
			# a familiar adds its levels to the spell, held or not: held, it gains them; unheld, it is
			# worth its school plus them from level 1
			var gain := level_gain_of([name], Ledger.FAMILIAR_LEVELS - 1, true)
			worth = gain if wizard.ledger.knows(name) else worth + gain
		total += worth
	return total / names.size()


## What one page would be worth to this wizard: a new spell is its school's worth; a spell held is
## what a
## level more gains; a chant is its worth when not yet said, and nothing once it is held (chants do
## not
## level).
func page_worth(name: String) -> float:
	if name.begins_with("chant:"):
		if wizard.ledger.knows(name):
			return 0.0
		return maxf(brain.self_model.chant_value(name.trim_prefix("chant:")), 0.0)
	if wizard.ledger.knows(name):
		return level_gain_of([name])
	return school_value(SpellData.spells[name].school)


## The biome of the world this wizard is in ("" when there is none).
func _biome() -> String:
	var arena := wizard.get_parent() as Arena
	if arena == null or arena.state == null:
		return ""
	return arena.state.current_biome()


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
	# A spell may itself be worth what pages are worth (a fetched page), and so ask for this school
	# again before it is worked out: it is answered with the last figure for it (0 the first time),
	# one step of value iteration, set before the sum so the asking ends there.
	# (each school is due at its own time, one after another through the span, so that a look
	# works out one or two, not all seven at once: that was a 9 ms tick every few seconds)
	var turn := float(SpellData.SCHOOL_BUTTONS.keys().find(school)) / SpellData.SCHOOL_BUTTONS.size()
	_school[school] = _school.get(school, 0.0)
	_school_at[school] = brain.clock + BrainGoals.BANDS_EVERY * (1.0 + turn) * 0.5
	var gain := 0.0
	var count := 0
	for name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[name]
		if spell.school != school or wizard.ledger.knows_spell(name):
			continue
		count += 1
		gain += spell_worth(name, 1)  # (an unheld spell is worked at level 1, as it would be learned)
	_school[school] = gain / count if count > 0 else 0.0
	return _school[school]


## Looks at what casting one of the spells that neither strike nor heal would gain now, over its
## stamina and time, held or not, each in turn (one a look: a computing budget), so that
## what a page of one is worth is the mean of what it has judged in its own fights, by the same
## reckoning it casts by.
func sample_casting() -> void:
	brain.throws.look_over_places()  # (for what a page of a spell that throws is worth)
	if _others.is_empty():
		_others = (SpellData.spells.keys().filter(func(name: String) -> bool:
				return SpellData.spells[name].strikes.is_empty() and not SpellData.spells[name].heals()))
	_turn = (_turn + 1) % _others.size()
	var name: String = _others[_turn]
	var row: Array = cast_worth.get(name, [0.0, 0, 0.0, 0])
	var level := maxi(wizard.ledger.level(name), 1)
	var gain := _cast_gain(name, level)
	if gain > 0.0:  # (what it is worth when it would be cast: it is not cast otherwise)
		cast_worth[name] = [float(row[0]) + gain, int(row[1]) + 1,
			float(row[2]) + _cast_gain(name, level + 1) - gain, int(row[3]) + level]


## What the best blow of a kit does on average against a whole rival at the distances fights are
## fought at.
func kit_blow(names: Array, levels := {}) -> float:
	# (the names, the levels and the book's version go into the key: the body it is worked against is a
	# made-up one, and a copy of a page changes the levels)
	var key := ",".join(PackedStringArray(names)) + str(levels) + "|%d" % wizard.ledger.version
	if not _blows.has(key):
		if _blows.size() > 512:
			_blows.clear()
		_blows[key] = work_kit_blow(names, levels)
	return _blows[key]


func work_kit_blow(names: Array, levels: Dictionary) -> float:
	var bands := BrainPriors.distances()
	var best := {}
	for name: String in names:
		# (a spell not yet known is worked at level 1, as it would be learned)
		var level := int(levels.get(name, maxi(1, wizard.ledger.level(name))))
		var blows := _blows_at(name, level)
		for gap: float in blows:
			best[gap] = maxf(best.get(gap, 0.0), blows[gap])
	var total := 0.0
	for gap: float in best:
		total += float(best[gap]) * float(bands[gap])
	return total


## What one cast's blow comes to at each of the distances fights are fought at: distance -> points,
## with those it does not reach left out, its reach measured from where the spell starts. (It hangs
## on nothing but the spell and its level: the body it is worked against is a made-up one.)
func _blows_at(name: String, level: int) -> Dictionary:
	var key := "%s|%d" % [name, level]
	if _at.has(key):
		return _at[key]
	var spell: Spell = SpellData.spells[name]
	var does := spell.strikes_at(level)
	var target := work_body()
	var out := {}
	var reach := float(does.get("reach",
		does.get("half", 0.0) if does["by"] in ["front", "around"] else INF))
	var lead := BrainAim.lead(spell, wizard, 1.0)
	for gap: float in BrainPriors.distances():
		if minf(gap, lead.distance_to(Vector2(gap, 0.0))) > reach:
			continue
		out[gap] = AttackModel.harm_to(spell, target, gap, level) * AttackModel.landing(does,
			AttackModel.warning(does, gap, BrainStrokes.usual_stroke(name, 1.0)), target)
	_at[key] = out
	return out


func mean_page_value() -> float:
	var total := 0.0
	for school: String in SpellData.SCHOOL_BUTTONS:
		total += school_value(school)
	return total / SpellData.SCHOOL_BUTTONS.size()


