extends GdUnitTestSuite
## Layer: audit (a loop over every spell's sounds).
## Here: every sound a spell names is a sound the game has (`Sfx.has_sound`, the game's own list of its files), so the cue is never asked for in vain.
## A spell with no sounds at all is reported as a finding (CLAUDE.md: every cast is heard). Rules, not numbers.


func test_every_sound_a_spell_names_exists() -> void:
	var problems := PackedStringArray()
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		for event: String in spell.sounds:
			var sound: String = spell.sounds[event]
			if not Sfx.has_sound(sound):
				problems.append("%s: its '%s' sound '%s' is not a sound the game has" % [spell_name, event, sound])
	assert_array(problems).override_failure_message("%d spell sounds are missing:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()


func test_every_spell_has_at_least_one_sound() -> void:
	var problems := PackedStringArray()
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		if spell.sounds.is_empty():
			problems.append("%s: no sounds at all" % spell_name)
	assert_array(problems).override_failure_message("%d spells make no sound:\n  %s" % [problems.size(), "\n  ".join(problems)]).is_empty()
