class_name WasStaminaPrice
extends RefCounted

## What spending stamina now is likely to cost later, in the currency of what spells are worth (points of maximum stamina). Stamina is kept for three things: answering the
## rival, punishing them when they are open, and a better attack than this one a moment from now. A cast is worth making only if it gets more than this (bid-price control: take an offer only when it pays for what it uses up).
##
## Either need may come at any moment, and is taken to come at random at the rate seen so far (a Poisson process). A cast loses something only if the need comes while
## the stamina is short because of it: after it could have been met without the cast, and before it can be met with it.

var brain: WasWizardBrain
var wizard: Wizard
var openings: Array = []  # [cost, worth] of each attack, were the rival open (WasAttackValue keeps this)
var chances: Array = []   # [cost, worth] of each attack as things stand (the same)
var _met := {}       # rival instance id -> the clock when it was first in mind
var _opened := {}    # rival instance id -> how many times they have been seen to fall open
var _was_open := {}  # rival instance id -> whether they were open when last looked at


func _init(owner: WasWizardBrain, body: Wizard) -> void:
	brain = owner
	wizard = body


## Notes when a rival falls open, for how often that happens.
func watch(foe: Wizard) -> void:
	var id := foe.get_instance_id()
	_met.get_or_add(id, brain.clock)
	var open_now := open(foe)
	if open_now and not _was_open.get(id, false):
		_opened[id] = int(_opened.get(id, 0)) + 1
	_was_open[id] = open_now


## Whether a rival cannot answer well just now, as anyone watching would see.
func open(foe: Wizard) -> bool:
	return foe.is_frozen() or WizardStatus.is_rooted(foe) or foe.fainted or foe.daze_time > 0.0 or brain.profile.chanting(foe) or brain.profile.recovering(foe)


## What is likely to be lost later by casting this now.
func of(spell: Spell) -> float:
	var foe: Wizard = brain.opponent
	if foe == null or not is_instance_valid(foe) or spell.pays_max():  # (nobody to answer or punish; blood is not paid in stamina)
		return 0.0
	var cost := spell.cost
	var lost := 0.0
	for need: Dictionary in needs(foe):
		lost += _lost(need["ways"], cost, need["rate"], need.get("soonest", 0.0))
	return lost


## What stamina may be wanted for: each with the [cost, worth] ways to meet it and how often it is taken to come, a second. Everything the brain knows that bears on
## saving stamina enters here, as a need, its rate or its worth (docs/handoff/23_movement_planning.md section 27).
func needs(foe: Wizard) -> Array[Dictionary]:
	var id := foe.get_instance_id()
	var watched: float = brain.clock - float(_met.get(id, brain.clock)) + WasSpellFacts.CYCLE
	var attacks := 1  # a rival is taken to attack before one is seen: this belief counts as one attack in one cycle, and what is seen soon outweighs it (Gamma-Poisson)
	for seen_spell: String in brain.profile.seen.get(id, {}):
		if SpellData.spells.has(seen_spell) and not SpellData.spells[seen_spell].strikes.is_empty():
			attacks += int(brain.profile.seen[id][seen_spell]["n"])
	var theirs := possible(_mine(), brain.profile.seen.get(id, {}))
	var out: Array[Dictionary] = [
		{"for": "answer", "ways": _answers(share_thrown(theirs)), "rate": attacks / watched, "soonest": wait_for(brain.profile.likely_stamina(foe), cheapest(theirs))},
		{"for": "attack", "ways": chances, "rate": 1.0 / WasSpellFacts.CYCLE},  # (in a fight the next chance to attack comes about once a cycle)
	]
	if not open(foe):  # (open now, this is the very chance the stamina was kept for)
		out.append({"for": "opening", "ways": openings, "rate": int(_opened.get(id, 0)) / watched})
	return out


## The attacks a rival may hold, each with how likely it is to be the next one (the weights add to 1): no page is in two books, so none that is in its own, and of the
## rest any may be theirs, until what they are seen to cast outweighs it (the same starting belief as for how often: one cast's worth, spread over them all).
static func possible(mine: Array, seen: Dictionary) -> Dictionary:
	var pool := SpellData.that_strike().filter(func(n: String) -> bool: return not n in mine)
	var out := {}
	for spell_name: String in pool:
		out[spell_name] = 1.0 / pool.size()
	for spell_name: String in seen:
		if SpellData.spells.has(spell_name) and not SpellData.spells[spell_name].strikes.is_empty():
			out[spell_name] = float(out.get(spell_name, 0.0)) + float(seen[spell_name]["n"])
	var total := 0.0
	for spell_name: String in out:
		total += out[spell_name]
	for spell_name: String in out:
		out[spell_name] /= total
	return out


## The part of what they may throw that is a shot, which is all that turning shots keeps off.
static func share_thrown(theirs: Dictionary) -> float:
	var thrown := SpellData.that_are_thrown()
	var share := 0.0
	for spell_name: String in theirs:
		if spell_name in thrown:
			share += theirs[spell_name]
	return share


## The least stamina any attack of theirs takes (0 when one of them is paid in blood, or they have none).
static func cheapest(theirs: Dictionary) -> float:
	var least := INF
	for spell_name: String in theirs:
		var spell: Spell = SpellData.spells[spell_name]
		least = minf(least, 0.0 if spell.pays_max() else spell.cost)
	return 0.0 if least == INF else least


## Seconds before one who has `have` stamina can pay `cost`, standing from now.
static func wait_for(have: float, cost: float) -> float:
	return 0.0 if have >= cost else Wizard.REGEN_DELAY + (cost - have) / Wizard.STAMINA_REGEN


func _mine() -> Array:
	return [] if wizard.ledger.everything else wizard.ledger.pages.keys()  # (where every page is held by all, holding one says nothing)


## The stamina its cheapest way of keeping a blow off takes, or 0 with none.
func answer_cost() -> float:
	var ways := _answers()
	return 0.0 if ways.is_empty() else float(ways.map(func(way: Array) -> float: return way[0]).min())


## [cost, worth] of each way it holds to keep a blow off with stamina.
func _answers(thrown := 1.0) -> Array:
	var out: Array = []
	for spell_name: String in SpellData.that_shield() + SpellData.that_turn_shots() + SpellData.that_carry():
		var spell: Spell = SpellData.spells[spell_name]
		if brain.knows(spell_name) and not spell.pays_max():
			var share := thrown if spell_name in SpellData.that_turn_shots() else 1.0
			out.append([spell.cost, WasSpellFacts.TYPICAL_BLOW * (spell.absorbs if spell.absorbs > 0.0 else 1.0) * share])
	return out


## What of a need is likely to go unmet because `cost` is spent now. `ways` are [cost, worth] of the ways to meet it: the best one that can be paid for is used.
func _lost(ways: Array, cost: float, rate: float, soonest := 0.0) -> float:
	if rate <= 0.0 or ways.is_empty():
		return 0.0
	var by_cost := ways.duplicate()
	by_cost.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var have := wizard.stamina
	var after := have - cost
	var best := 0.0
	var lost := 0.0
	for way: Array in by_cost:
		var need: float = way[0]
		var more: float = float(way[1]) - best  # what being able to pay for this one adds over the cheaper ones
		if more <= 0.0 or need > wizard.max_stamina:
			continue
		best += more
		if after >= need:
			continue
		var from := maxf(need - have, 0.0) / Wizard.STAMINA_REGEN
		var until := Wizard.REGEN_DELAY + (need - after) / Wizard.STAMINA_REGEN
		from = maxf(from, soonest)  # (the need cannot come before they can pay for what brings it)
		if until > from:
			lost += more * (exp(-rate * from) - exp(-rate * until))
	return lost
