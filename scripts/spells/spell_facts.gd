class_name SpellFacts
extends RefCounted

## What a spell is worth to a wizard who has to choose one, worked out from the spell's own numbers
## (its `Spell` resource: cost, damage, speed, warning, span, pellets) and nothing else,
## so that changing a spell's cost or damage changes the AI's choices with no new measurement. The
## AI's temperament (how fast a rival gets out of the way, how much it minds spending)
## is the only thing assumed, and it is written here, once, as figures about the rival and the
## wizard, never about a spell.

## Seconds in which a rival who can move has got out of the way of what is coming at them: the
## chance that a thing which needs `t` seconds to land still lands is e^(-t / REACTION).
## (Measured on the AI's own play: single shots at 0.3 to 0.5 seconds' flight landed on 55 to 60% of
## the wizards they were thrown at.)
# (the owner's own play, 33 matches: from a shot coming within 400 px to a turn or a jump, median
# 0.88 s, quartiles 0.52 to 1.37; `tools/measure_people.py`, 2026-11-24)
const REACTION := 0.8
## A rival standing still is at least this likely to be struck, whatever the delay.
const STANDING_FLOOR := 0.75
## How wide a body is for a spread of pieces to catch it, in pixels.
const BODY := 48.0
## Seconds one attack takes a wizard from the start of its stroke to the next: what a held rival
## could be made to take in each second of it.
const CYCLE := 1.5
## A blow that comes at a wizard in a fight does about this much, and one comes this many seconds
## apart at the most pressing (what a rival's shots have done, taken from the spells).
const TYPICAL_BLOW := 14.0
const BLOW_GAP := 1.5
## How often an attack lands on a rival who is free to move (the figure measured on the AI's own
## shots, 55 to 60%): holding a rival only wins what the attacks would have missed.
# (measured again, 2026-11-24, `tools/measure_people.py`: shots at an AI wizard land 49% moving and
# 66% standing, 1,745 shots; at the owner only 16% and 23%, 503 shots: a person is about three times
# harder to hit)
const FREE_LANDING := 0.6

static var _cache := {}


## The parts of a damage line: {"direct": 5.0, "per_sec": 6.0} from "5 dmg + 6 dmg/sec", or zeros
## for a spell that deals none ("Kills" counts as a great deal, 200).
static func parse_damage(text: String) -> Dictionary:
	var out := {"direct": 0.0, "per_sec": 0.0}
	if text == "":
		return out
	if text == "Kills":
		out["direct"] = 200.0
		return out
	for part in text.split("+"):
		var words := part.strip_edges().split(" ")
		if words.size() >= 2 and words[0].is_valid_float():
			if words[1].begins_with("dmg/sec"):
				out["per_sec"] += words[0].to_float()
			elif words[1].begins_with("dmg"):
				out["direct"] += words[0].to_float()
	return out


## The parts of a heal line ("+55 max stamina", "+3 max stamina/sec"): {"at_once": 55.0, "per_sec":
## 0.0}.
static func parse_heal(text: String) -> Dictionary:
	var out := {"at_once": 0.0, "per_sec": 0.0}
	var words := text.strip_edges().replace("+", "").split(" ")
	if words.size() >= 3 and words[0].is_valid_float():
		if words[-1].ends_with("/sec"):
			out["per_sec"] = words[0].to_float()
		else:
			out["at_once"] = words[0].to_float()
	return out


## What a heal costs the one who takes it besides the stamina paid, in maximum stamina, from the
## states it leaves on them: a burn does its bites for its seconds (the law of fire, `Substances`).
static func harm_after(spell_name: String, wet: bool) -> float:
	var spell: Spell = SpellData.spells[spell_name]
	if "burning" in spell.applies and not wet:
		return float(Substances.BURN_DAMAGE) / Substances.BURN_GAP * Substances.BURN_SECONDS
	return 0.0


## What a heal leaves a wizard with, in maximum stamina, who is missing `missing` of it: what is
## mended at once and over the span (never more than was missing), less
## what burns off afterwards (twice over if oiled). Below nothing when it costs more than there was
## to mend. Zero for a spell that does not heal.
## `level` is the spell's level in the book that casts it: its healing grows as `Spell.heal_at`
## says.
static func net_heal(spell_name: String, wet: bool, missing: float, oiled := false,
		level := 1) -> float:
	var spell: Spell = SpellData.spells[spell_name]
	var parts := parse_heal(spell.heal)
	var given: float = parts["at_once"] + parts["per_sec"] * spell.span
	if level > 1 and spell.heal_base() > 0.0:
		given *= spell.heal_at(level) / spell.heal_base()
	return minf(given, missing) - harm_after(spell_name, wet) * (2.0 if oiled else 1.0)


## The spells (and chants, which cost no stamina, and a plain leap) in the order of what they cost,
## the cheapest first, those that cost alike in the order given. When several do the
## same job (open a gate, get across a pit, screen a shooter) the wizard takes the cheapest that it
## knows: the order is the spells' own cost, so a change of cost moves it.
static func cheapest_first(names: Array) -> Array:
	var order := []
	for index in names.size():
		var name: String = names[index]
		var spell: Spell = SpellData.spells.get(name)
		order.append([spell.cost if spell != null else 0.0, index, name])
	order.sort_custom(func(a: Array,
		b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	return order.map(func(entry: Array) -> String: return entry[2])
