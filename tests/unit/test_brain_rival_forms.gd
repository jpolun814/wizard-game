extends "res://tests/support/form_test.gd"

## The AI's sums take a rival's bear or golem for the body it is, as far as it has seen it (#455).

func test_it_aims_at_the_middle_of_the_bear_and_the_golem_it_sees() -> void:
	await _sees_rival()
	for form: String in ["bear", "golem"]:
		_take(_rival, form)
		_looks()
		var middle := _rival.global_position.y - FormBody.height(form) * 0.5
		assert_eq(_brain.sight.seen_center(_rival).y, middle, form)
		assert_eq((_brain.picture.foes[0]["center"] as Vector2).y, middle, form)
		_rival.get(form).call("end")


func test_a_change_of_form_it_did_not_see_stays_unknown() -> void:
	for form: String in ["bear", "golem"]:
		var foe := await _sees_rival()
		assert_eq(FormBody.shown(foe), "")
		# (off its screen, where it was last seen at 200 px)
		_rival.global_position = _me.global_position + Vector2(9000.0, 0.0)
		var row := _looks()
		var middle := _brain.sight.seen_center(_rival)
		_brain.threat.refresh()
		var rate := _brain.threat.rate_from(row, _me.global_position)
		_take(_rival, form)
		row = _looks()
		assert_eq(_brain.sight.seen_center(_rival), middle, form)
		assert_eq(FormBody.shown(row), "", form)
		_brain.threat._harms.clear()
		assert_eq(_brain.threat.rate_from(row, _me.global_position), rate, form)
		_rival.free()
		_brain.sight.known.clear()


func test_the_form_it_last_saw_is_the_one_it_goes_by() -> void:
	await _sees_rival()
	_take(_rival, "golem")
	_looks()
	_rival.global_position = _me.global_position + Vector2(9000.0, 0.0)
	_looks()
	var middle := _brain.sight.seen_center(_rival)
	_rival.golem.end()
	_looks()
	assert_eq(_brain.sight.seen_center(_rival), middle)
	assert_eq(middle.y, _brain.sight.seen_feet(_rival).y - FormBody.height("golem") * 0.5)


## A spell thrown from the staff.
func _a_shot() -> Spell:
	return SpellData.spells.values().filter(func(spell: Spell) -> bool:
		return spell.strikes.get("by", "") == "shot" and spell.leaves != "body")[0]


func test_more_pieces_of_a_spread_find_a_wider_body() -> void:
	var foe := await _sees_rival()
	var spells: Array = SpellData.spells.values().filter(func(spell: Spell) -> bool:
		return spell.pellets > 1 and spell.spread > 0.0 and not spell.strikes.is_empty())
	assert_false(spells.is_empty())
	var spell: Spell = spells[0]
	var wide := foe.duplicate()
	wide["form"] = "golem"
	# (where the pieces lie a wizard's width apart)
	var dist := SpellFacts.BODY * (spell.pellets - 1) / spell.spread
	# (as a share of what all the pieces do, point blank: a golem takes less of each)
	var narrow := AttackModel.harm_to(spell, foe, dist) / AttackModel.harm_to(spell, foe, 1.0)
	var broad := AttackModel.harm_to(spell, wide, dist) / AttackModel.harm_to(spell, wide, 1.0)
	assert_gt(broad, narrow * 1.5)


func test_what_flies_level_takes_a_golem_over_a_wizards_head() -> void:
	var foe := await _sees_rival()
	var shot := _a_shot()
	var does := shot.strikes_at(1).duplicate()
	does["level"] = true
	does.erase("reach")
	does.erase("half")
	var row := foe.duplicate()
	row["shield"] = false
	var from: Vector2 = (row["center"] as Vector2) + Vector2(-100.0, -45.0 - 4.0)
	assert_true(_brain.attack._kept_off(shot, does, row, from, 100.0))
	row["form"] = "golem"
	assert_false(_brain.attack._kept_off(shot, does, row, from, 100.0))


func test_fire_finds_the_thorns_that_only_a_wider_body_is_in() -> void:
	var foe := await _sees_rival()
	var feet: Vector2 = foe["feet"]
	_brain.notice.worked()["thickets"] = [Rect2(feet + Vector2(20.0, -60.0), Vector2(30.0, 40.0))]
	assert_false(_brain.throws.catches(foe, feet))
	for form: String in ["bear", "golem"]:
		var wide := foe.duplicate()
		wide["form"] = form
		assert_true(_brain.throws.catches(wide, feet), form)


func test_a_spell_starts_where_it_would_for_the_wizard_it_changes_back_to() -> void:
	var spell: Spell = _a_shot()
	var as_wizard := BrainAim.lead(spell, _me, 1.0)
	for form: String in ["bear", "golem"]:
		_take(_me, form)
		var lead := BrainAim.lead(spell, _me, 1.0)
		assert_almost_eq(lead.x, as_wizard.x, 0.01, form)
		assert_almost_eq(lead.y, as_wizard.y, 0.01, form)
		_me.get(form).call("end")


func test_a_golem_still_rising_has_a_wizards_body_to_it() -> void:
	await _sees_rival()
	_rival.golem.begin()
	var row := _looks()
	assert_true(row["stone"], "its armor is on at once")
	assert_eq(FormBody.shown(row), "")
	assert_eq(_brain.sight.seen_center(_rival), _brain.sight.seen_feet(_rival)
		+ Vector2(0.0, -Wizard.BODY_HEIGHT * 0.5))
	_me.golem.begin()
	_brain.picture.refresh()
	assert_eq(FormBody.shown(_brain.picture.me), "")
