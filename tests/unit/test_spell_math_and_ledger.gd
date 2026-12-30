extends GutTest


func test_spell_cost_drops_with_level_and_hits_zero_at_26() -> void:
	var ignite: Spell = SpellData.spells["Ignite"]
	var info := {"scale": 1.0}
	var c1 := ignite.cost_at(info, 1)
	var c5 := ignite.cost_at(info, 5)
	var c25 := ignite.cost_at(info, 25)
	var c26 := ignite.cost_at(info, 26)
	var c30 := ignite.cost_at(info, 30)
	assert_gt(c1, 0.0)
	assert_lt(c5, c1)
	assert_gt(c25, 0.0)
	# Intentional owner design: stamina cost reaches 0 at level 26+.
	assert_eq(c26, 0.0)
	assert_eq(c30, 0.0)


func test_spell_growth_and_fact_scaling() -> void:
	var problems: Array[String] = []
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		var s1 := spell.strikes_at(1)
		var s4 := spell.strikes_at(4)
		var h1 := spell.helps_at(1)
		var h4 := spell.helps_at(4)
		if s1.size() != s4.size():
			problems.append("%s: strikes_at changed key count" % spell_name)
		if h1.size() != h4.size():
			problems.append("%s: helps_at changed key count" % spell_name)
		if spell.heals() and spell.heal_at(1) <= 0.0:
			problems.append("%s: healing spell returned non-positive heal_at(1)" % spell_name)
	assert_eq(problems.size(), 0, "\n".join(problems))


func test_ledger_copies_familiar_bonus_and_tracking() -> void:
	var ledger := Ledger.of(["Ignite", "Frostbolt", "chant:rift"])
	assert_true(ledger.knows_spell("Ignite"))
	assert_true(ledger.knows_chant("rift"))
	assert_eq(ledger.copies("Ignite"), 1)
	assert_eq(ledger.level("Ignite"), 1)

	ledger.learn("Ignite")
	assert_eq(ledger.copies("Ignite"), 2)
	assert_eq(ledger.level("Ignite"), 2)

	ledger.set_familiar("Fire")
	assert_eq(ledger.level("Ignite"), 2 + Ledger.FAMILIAR_LEVELS)
	assert_eq(ledger.level("Frostbolt"), 1)

	ledger.settle("minimap")
	assert_true(ledger.is_settled("minimap"))
	ledger.mark_cast("Ignite")
	assert_true(ledger.has_cast("Ignite"))


func test_pages_deal_is_deterministic_and_gives_heals() -> void:
	var first := Pages.deal(101, 8)
	var second := Pages.deal(101, 8)
	assert_eq(first.size(), 8)
	assert_eq(second.size(), 8)
	var dealt_chants := {}
	for seat in 8:
		assert_eq(first[seat].count(), second[seat].count())
		assert_eq(first[seat].pages, second[seat].pages)
		var has_heal := false
		for heal_page: String in Pages.HEALS:
			if first[seat].knows(heal_page):
				has_heal = true
				break
		assert_true(has_heal, "Seat %d must start with a heal page" % seat)
		var chants: Array = first[seat].pages.keys().filter(
			func(p: String) -> bool: return Pages.CHANTS.has(p))
		assert_eq(chants.size(), 1, "Seat %d must start with one non-healing chant" % seat)
		assert_false(dealt_chants.has(chants[0]), "Duplicate starting chant %s" % chants[0])
		dealt_chants[chants[0]] = true


func test_pages_familiar_school_weight_exists() -> void:
	assert_gt(Pages.FAMILIAR_ODDS, 0.0)
	assert_lt(Pages.FAMILIAR_ODDS, 1.0)
	var all_pages := Pages.every()
	assert_gt(all_pages.size(), SpellData.spells.size())


func test_blizzard_freeze_scales_with_level_using_still_share() -> void:
	var share := BrainPriors.num("still_share")
	assert_gt(share, 0.0)
	assert_lt(share, 1.0)
	var blizzard: Spell = SpellData.spells["Blizzard"]
	var moving := {"wet": false, "oiled": false, "burn_left": 0.0, "burning": false,
		"frozen": false, "held": false, "held_for": 0.0, "hexed": false, "stone": false,
		"bear": false, "veil": 0, "submerged": false, "drawing": false, "chanting": false,
		"dazed": false, "pace": Wizard.SPEED, "strength": Wizard.MAX_STAMINA, "left": {},
		"vel": Vector2(Wizard.SPEED, 0.0)}
	var still := moving.duplicate()
	still["vel"] = Vector2.ZERO
	var rate := BrainPriors.num("harm_rate")
	var w1 := (share * AttackModel.states_worth(blizzard, still, rate, rate, 1)
		+ (1.0 - share) * AttackModel.states_worth(blizzard, moving, rate, rate, 1))
	var w4 := (share * AttackModel.states_worth(blizzard, still, rate, rate, 4)
		+ (1.0 - share) * AttackModel.states_worth(blizzard, moving, rate, rate, 4))
	assert_gt(w4, w1)


## The book's damage line grows the figure the level really grows, in the unit it is written in.
func test_damage_line_grows_with_level() -> void:
	var at_four := {
		"Supernova": "6 dmg/sec + 69 dmg", "Flaming Sphere": "16 dmg + 6 dmg/sec",
		"Flytrap": "13.4 dmg/sec", "Icicles": "18 dmg/sec", "Stalagmite": "18 dmg/sec",
		"Firewall": "13 dmg/sec",
	}
	for name: String in at_four:
		var spell: Spell = SpellData.spells[name]
		assert_eq(spell.damage_line(4), at_four[name], name)
		assert_eq(spell.damage_line(1), spell.damage, name)


## A spell's facts at a level are worked out once and shared, so nobody who asks may write on them.
func test_the_facts_at_a_level_are_shared_and_cannot_be_written_on() -> void:
	for spell_name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[spell_name]
		for level in [1, 4]:
			var facts := spell.strikes_at(level)
			assert_true(is_same(facts, spell.strikes_at(level)), spell_name + " asked twice")
			assert_true(facts.is_read_only(), spell_name)
			if facts.has("states"):
				assert_true((facts["states"] as Dictionary).is_read_only(), spell_name + " states")
