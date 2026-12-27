extends "res://tests/support/brain_test.gd"

## What an AI wizard makes of a stroke it watches a rival draw, and the reading of it begun ahead.


func test_a_rivals_stroke_is_read_only_when_a_spell_of_its_buttons_is_known() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(100.0, 0.0))
	var spell: Spell = SpellData.spells["Jolt"]
	var stroke := _brain.hand.strike_stroke("Jolt", _rival.center())
	_me.ledger = Ledger.of([])
	assert_eq(_brain.trails._shape_of(_rival, 1, spell.buttons, stroke), "")
	assert_true(_me.caster._glimpsed_key.is_empty(), "nothing was read")
	_brain.belief.record(_rival)["casts"]["Jolt"] = 1
	assert_eq(_brain.trails._shape_of(_rival, 1, spell.buttons, stroke), "Jolt",
		"seen cast since: the same points are read now")


func test_a_glimpse_begun_on_a_worker_is_the_glimpse_read_on_the_spot() -> void:
	var spell: Spell = SpellData.spells["Jolt"]
	var stroke := _brain.hand.strike_stroke("Jolt", _me.center() + Vector2(100.0, 0.0))
	var read := _me.caster.glimpse(spell.buttons, stroke)
	_me.caster._glimpsed_key = []
	_me.caster.begin_glimpse(spell.buttons, stroke)
	assert_eq(_me.caster._ahead.size(), 1)
	assert_eq(_me.caster.glimpse(spell.buttons, stroke), read)
	assert_eq(_me.caster._ahead.size(), 0, "the one begun was taken")


func test_a_trail_begun_is_looked_at_as_it_was_only_on_the_tick_after() -> void:
	_rival = _wizard_at(_me.global_position + Vector2(100.0, 0.0))
	var spell: Spell = SpellData.spells["Jolt"]
	var stroke := _brain.hand.strike_stroke("Jolt", _rival.center())
	var shorter := stroke.slice(0, stroke.size() - 1)
	_me.ledger = Ledger.of(["Jolt"])
	for later: int in [1, 2]:
		_brain.trails._glimpses.clear()
		_brain.trails._begun = {later: shorter}
		_brain.trails._begun_at = _me.input_tick - later
		_brain.trails._shape_of(_rival, later, spell.buttons, stroke)
		assert_eq(_brain.trails._glimpses[later]["points"].size(),
			shorter.size() if later == 1 else stroke.size(), "%d ticks after" % later)
