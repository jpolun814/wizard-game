class_name SpellFacts
extends RefCounted

## Figures read off a spell's own data for the AI: its heal line, and what a heal leaves a wizard
## with once what it does to them has run its course. Worked out from the `Spell` resource, so that
## changing a spell's numbers changes what the AI makes of it.

## How wide a body is for a spread of pieces to catch it, in pixels.
const BODY := 48.0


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
		return float(Substances.BURN_DAMAGE) / Substances.BURN_GAP * Damage.burn_seconds_for(spell_name)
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
