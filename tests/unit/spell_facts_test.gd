extends GdUnitTestSuite
## What a spell is worth to the AI follows from the spell's own numbers: change a number and the worth moves, with nothing re-measured.


func test_damage_line_is_read_into_numbers() -> void:
	assert_float(SpellFacts.parse_damage("5 dmg + 6 dmg/sec")["direct"]).is_equal(5.0)
	assert_float(SpellFacts.parse_damage("5 dmg + 6 dmg/sec")["per_sec"]).is_equal(6.0)
	assert_float(SpellFacts.parse_damage("12 dmg/sec")["direct"]).is_equal(0.0)
	assert_float(SpellFacts.parse_damage("")["per_sec"]).is_equal(0.0)


func test_the_heal_figures_are_the_ones_mending_uses() -> void:
	assert_float(SpellData.SPELLS["Breathe"].span).is_equal(Mending.OVER_TIME["breathe"]["seconds"])
	assert_float(SpellData.SPELLS["Mud Mask"].span).is_equal(Mending.OVER_TIME["mud_mask"]["seconds"])
	assert_float(SpellFacts.parse_heal(SpellData.SPELLS["Breathe"].heal)["per_sec"]).is_equal(Mending.OVER_TIME["breathe"]["rate"])
	assert_float(SpellFacts.parse_heal(SpellData.SPELLS["Mud Mask"].heal)["per_sec"]).is_equal(Mending.OVER_TIME["mud_mask"]["rate"])
	assert_float(SpellFacts.parse_heal(SpellData.SPELLS["Cauterize"].heal)["at_once"]).is_equal(SelfMending.CAUTERIZE_GIVES)
	assert_float(SpellFacts.parse_heal(SpellData.SPELLS["Healing Spring"].heal)["per_sec"]).is_equal(HealingSpring.GIVES)


## The figures in a spell's resource are copies of constants in its effect script. Where one can be set against the other, they must agree, or the AI would judge the spell by a number the game no longer uses.
func test_the_numbers_in_the_data_are_the_ones_the_scripts_use() -> void:
	assert_int(SpellData.SPELLS["Barbs"].pellets).is_equal(Barbs.COUNT)
	assert_float(SpellData.SPELLS["Barbs"].spread).is_equal(Barbs.FAN)
	assert_float(SpellData.SPELLS["Hemorrhage"].span).is_equal(Hemorrhage.SECONDS)
	assert_float(SpellData.SPELLS["Firewall"].span).is_equal(Firewall.LIFE)
	assert_float(SpellData.SPELLS["Fire Breath"].span).is_equal(FireBreath.LIFE)
	# the damage text against the script's blows
	var per_sec := func(spell_name: String) -> float: return SpellFacts.parse_damage(SpellData.SPELLS[spell_name].damage)["per_sec"]
	var direct := func(spell_name: String) -> float: return SpellFacts.parse_damage(SpellData.SPELLS[spell_name].damage)["direct"]
	assert_float(direct.call("Ignite")).is_equal(float(Fireball.HARM))
	assert_float(direct.call("Frostbolt")).is_equal(float(IceSpear.HARM))
	assert_float(direct.call("Barbs")).is_equal(float(Thorn.HARM))
	assert_float(direct.call("Pebble")).is_equal(float(Pebble.HARM))
	assert_float(direct.call("Eldritch Blast")).is_equal(float(EldritchBlast.HARM))
	assert_float(direct.call("Jolt")).is_equal(float(Jolt.HARM))
	assert_float(direct.call("Scythe")).is_equal(float(Scythe.HARM))
	assert_float(direct.call("Spark")).is_equal(float(SparkStrike.DAMAGE))
	assert_float(direct.call("Thorn Whip")).is_equal(float(ThornWhip.HARM))
	assert_float(per_sec.call("Spore Puff")).is_equal(float(SporePuff.DAMAGE) / SporePuff.TICK)
	assert_float(per_sec.call("Stalagmite")).is_equal(float(Stalagmite.DAMAGE) / Stalagmite.TICK)
	assert_float(per_sec.call("Hemorrhage")).is_equal(float(Hemorrhage.HARM) / Hemorrhage.TICK)


func test_the_hold_in_the_data_is_the_one_the_scripts_use() -> void:
	var held := func(spell_name: String, state: String) -> float: return SpellData.SPELLS[spell_name].strikes["states"][state]
	assert_float(held.call("Ice Prison", "frozen")).is_equal(IcePrison.FREEZE_SECONDS)
	assert_float(held.call("Faint", "unconscious")).is_equal(Wizard.FAINT_TIME)
	assert_float(held.call("Silence", "silenced")).is_equal(Silence.LIFE)
	assert_float(held.call("Thunderclap", "dazed")).is_equal(Thunderclap.DAZE)
	assert_float(held.call("Flytrap", "swallowed")).is_equal(Flytrap.HOLD_SECONDS)
	assert_float(SpellData.SPELLS["Sinkhole"].strikes["after"]).is_equal(Sinkhole.WARNING)


func test_the_defense_figures_are_the_scripts() -> void:
	assert_int(SpellData.SPELLS["Crimson Veil"].blows).is_equal(Wizard.VEIL_BLOWS)
	assert_float(SpellData.SPELLS["Obsidian Armor"].lasts).is_equal(Wizard.OBSIDIAN_SECONDS)
	assert_float(SpellData.SPELLS["Obsidian Armor"].absorbs).is_equal(1.0 - Wizard.OBSIDIAN_SHOTS)
	assert_float(SpellData.SPELLS["Decoy"].lasts).is_equal(Decoy.SECONDS)
	assert_float(SpellData.SPELLS["Headwind"].lasts).is_equal(Headwind.SECONDS)


func test_the_cheapest_way_is_taken_first() -> void:
	var order := SpellFacts.cheapest_first(["Shadow Step", "chant:double_jump", "Obsidian Armor"])
	assert_str(order[0]).is_equal("chant:double_jump")  # costs no stamina
	var costs := []
	for name: String in SpellFacts.cheapest_first(Pages.CROSSERS["wall"]):
		costs.append(SpellData.SPELLS[name].cost)
	var sorted := costs.duplicate()
	sorted.sort()
	assert_array(costs).is_equal(sorted)
	# a change of cost changes the order
	var dear: Spell = SpellData.SPELLS["Geyser"]
	var before: String = SpellFacts.cheapest_first(["Geyser", "Push"]).front()
	dear.cost += 100.0
	var after: String = SpellFacts.cheapest_first(["Geyser", "Push"]).front()
	dear.cost -= 100.0
	assert_str(after).is_equal("Push")
	assert_str(before).is_not_equal("")
