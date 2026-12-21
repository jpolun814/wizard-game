extends GutTest


func test_ritual_accuracy_power_and_grade() -> void:
	var exact := RitualInput.grade("terram ostende")
	assert_eq(exact["id"], "minimap")
	assert_almost_eq(float(exact["accuracy"]), 1.0, 0.001)
	assert_false(bool(exact["unfinished"]))
	assert_almost_eq(RitualInput.power_for(1.0), 1.0, 0.001)

	# Minor typo stays above backfire bar but below full power.
	var typo_acc := RitualInput.accuracy("terram ostend", "terram ostende")
	assert_gt(typo_acc, RitualInput.BACKFIRE_BELOW)
	assert_gt(RitualInput.power_for(typo_acc), 0.0)
	var mid_acc := (RitualInput.BACKFIRE_BELOW + RitualInput.FULL_POWER_AT) * 0.5
	assert_gt(RitualInput.power_for(mid_acc), 0.0)
	assert_lt(RitualInput.power_for(mid_acc), 1.0)

	# Garbled text produces zero power (backfires).
	assert_eq(RitualInput.power_for(0.2), 0.0)
	assert_gt(RitualInput.levenshtein("abc", "xyz"), 0)
	assert_eq(RitualInput.levenshtein("sana me", "sana me"), 0)

	# Prefix of a multi-word chant grades as unfinished, not garbled.
	var partial := RitualInput.grade("terram ")
	assert_true(bool(partial["unfinished"]))
	assert_eq(partial["id"], "minimap")


func test_caster_charged_and_level_for() -> void:
	var need := int(Caster.CHARGE_SECONDS * Engine.physics_ticks_per_second)
	assert_false(Caster.charged({}))
	assert_false(Caster.charged({"held": need - 1}))
	assert_eq(Caster.level_for(2, {"held": need - 1}), 2)
	assert_true(Caster.charged({"held": need}))
	assert_eq(Caster.level_for(2, {"held": need}), 3)
	var spell: Spell = SpellData.spells["Ignite"]
	var base_cost := spell.cost_at({}, 1)
	var charged_level := Caster.level_for(1, {"held": need})
	assert_eq(charged_level, 2)
	assert_almost_eq(spell.cost_at({}, charged_level), spell.cost_at({}, 2), 0.001)
	assert_ne(spell.cost_at({}, charged_level), base_cost, "Charged level cost differs from level 1")


func test_caster_glimpse_updates_as_stroke_grows() -> void:
	var caster := Caster.new()
	add_child(caster)
	var spell: Spell = SpellData.spells["Flare"]
	var pts := GestureTemplates.preview_points(spell.gesture)
	var half := pts.slice(0, maxi(4, pts.size() / 2))
	var first := caster.glimpse(spell.buttons, half)
	var full := caster.glimpse(spell.buttons, pts)
	assert_true(first is Dictionary)
	assert_true(full is Dictionary)
	assert_eq(String(full.get("spell", "")), "Flare")
	remove_child(caster)
	caster.free()
