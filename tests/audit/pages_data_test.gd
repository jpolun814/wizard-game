extends GdUnitTestSuite
## Layer: audit (a loop over every healing page a wizard can start with, and every spell that heals).
## Here: each starting heal in Pages.HEALS is a real healing thing, a spell with a `heal` line or a chant that heals, and every spell that has a
## `heal` line is one a wizard can start with (or it is a finding: a heal that is never dealt). Rules, not numbers.

const CHANT_HEALS := ["heal", "heal_rate", "gives_back", "per_hit"]  # the keys a chant's `helps` uses to heal (see RitualInput and Mending)


func _heal_spells() -> Array[String]:
	var names: Array[String] = []
	for spell_name: String in SpellData.spells:
		if (SpellData.spells[spell_name] as Spell).heal != "":
			names.append(spell_name)
	return names


func test_every_starting_heal_is_a_healing_spell_or_chant() -> void:
	var problems := PackedStringArray()
	for page in Pages.HEALS:
		if page.begins_with("chant:"):
			var id: String = page.trim_prefix("chant:")
			if not RitualInput.RITUALS.has(id):
				problems.append("%s: no chant '%s' in RitualInput.RITUALS" % [page, id])
				continue
			var helps: Dictionary = RitualInput.RITUALS[id].get("helps", {})
			var heals := false
			for key in CHANT_HEALS:
				heals = heals or helps.has(key)
			if not heals:
				problems.append("%s: the chant does not heal (its helps has none of %s)" % [page, CHANT_HEALS])
		else:
			if not SpellData.spells.has(page):
				problems.append("%s: no spell of that name" % page)
			elif (SpellData.spells[page] as Spell).heal == "":
				problems.append("%s: the spell has no heal line" % page)
	assert_array(problems).override_failure_message("%d starting heals are not healing:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_healing_spell_is_one_a_wizard_can_start_with() -> void:
	var problems := PackedStringArray()
	for spell_name in _heal_spells():
		if not Pages.HEALS.has(spell_name):
			problems.append("%s has a heal line but is never dealt as a starting heal (add it to Pages.HEALS, or say here why it is not)" % spell_name)
	assert_array(problems).override_failure_message("%d healing spells are never dealt:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()
