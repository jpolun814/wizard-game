extends GdUnitTestSuite
## Layer: audit (a loop over every spell's facts).
## Here: the spell facts the AI reads (`strikes`, `drawn`, `helps`) hold only the keys that scripts/core/spell.gd documents, in the comment above each
## field. A key nobody reads is a finding: the facts are the data, and a fact the AI never reads is a fact that has drifted out of the data. Rules,
## not numbers: nothing pins a figure, only which keys may be written.

const STRIKES_KEYS := ["by", "speed", "reach", "half", "after", "lasts", "every", "harm", "states", "freezes_after", "throw", "way", "pull",
	"shares_cost", "waits", "steps", "kept_up", "follows", "level", "sight", "hits_caster", "fall"]
const DRAWN_KEYS := ["at", "off", "flip", "mirror", "size", "lead", "end", "tall", "part"]
const HELPS_KEYS := ["light", "reach", "follows", "at_them", "everywhere", "self", "washes", "haste", "hides", "finds", "slows_near", "claws", "wall",
	"hit_ends", "stays", "draw", "deals", "takes"]


func _unknown_keys(facts: Dictionary, allowed: Array) -> Array:
	var extra := []
	for key in facts:
		if not allowed.has(key):
			extra.append(key)
	return extra


func test_every_strike_fact_is_a_documented_key() -> void:
	var problems := PackedStringArray()
	for spell_name: String in SpellData.spells:
		for key in _unknown_keys((SpellData.spells[spell_name] as Spell).strikes, STRIKES_KEYS):
			problems.append("%s: strikes has the key '%s', which the spell's comment does not list" % [spell_name, key])
	assert_array(problems).override_failure_message("%d strike facts are undocumented:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_drawn_fact_is_a_documented_key() -> void:
	var problems := PackedStringArray()
	for spell_name: String in SpellData.spells:
		for key in _unknown_keys((SpellData.spells[spell_name] as Spell).drawn, DRAWN_KEYS):
			problems.append("%s: drawn has the key '%s', which the spell's comment does not list" % [spell_name, key])
	assert_array(problems).override_failure_message("%d drawn facts are undocumented:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_helps_fact_is_a_documented_key() -> void:
	var problems := PackedStringArray()
	for spell_name: String in SpellData.spells:
		for key in _unknown_keys((SpellData.spells[spell_name] as Spell).helps, HELPS_KEYS):
			problems.append("%s: helps has the key '%s', which the spell's comment does not list" % [spell_name, key])
	assert_array(problems).override_failure_message("%d helps facts are undocumented:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()
