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


## One tick of a hand: the buttons held, with the cursor's positions while they are down.
func _hand_tick(caster: Caster, buttons: int, x: float) -> void:
	var record := InputRecord.new()
	record.buttons = buttons
	if buttons != 0:
		record.cursor = PackedVector2Array([Vector2(x, 0.0), Vector2(x + 10.0, 0.0)])
	caster.read(record)


## A stroke put out under a held button stays out until the button is let go, however often it is
## put out again (the arena does every frame while casting is off).
func test_put_out_stroke_waits_for_release() -> void:
	var caster := Caster.new()
	add_child_autofree(caster)
	_hand_tick(caster, 1, 0.0)
	caster.set_casting_enabled(false)
	caster.set_casting_enabled(false)
	_hand_tick(caster, 0, 0.0)  # (a pause menu reports no buttons while one is held: not believed)
	caster.set_casting_enabled(true)
	_hand_tick(caster, 1, 20.0)
	assert_false(caster.is_drawing(), "the same press must not begin again")
	_hand_tick(caster, 0, 0.0)
	_hand_tick(caster, 1, 0.0)
	assert_true(caster.is_drawing(), "a new press draws")
	# (the server's person, interrupted: the pen and the hand each put it out)
	caster.clear_stroke()
	caster.clear_stroke()
	_hand_tick(caster, 1, 20.0)
	assert_false(caster.is_drawing(), "put out twice, still the same press")


func test_clearing_an_idle_caster_does_not_delay_a_stroke() -> void:
	var caster := Caster.new()
	add_child_autofree(caster)
	caster.set_casting_enabled(false)
	caster.set_casting_enabled(false)
	caster.set_casting_enabled(true)
	_hand_tick(caster, 1, 0.0)
	assert_true(caster.is_drawing())
	_hand_tick(caster, 0, 0.0)
	caster.cast_stroke(1, PackedVector2Array([Vector2.ZERO, Vector2(40.0, 0.0)]))
	caster.clear_stroke()  # (as the fade's tween does)
	_hand_tick(caster, 1, 0.0)
	assert_true(caster.is_drawing())


## The ticks a stroke was held for, told of a server's late records, which come all at once.
func _held_when_late(ticks: int, after_msec: int) -> int:
	var caster := Caster.new()
	add_child_autofree(caster)
	var held := [-1]
	caster.cast_resolved.connect(func(_spell: String, _targeting: String, _origin: Vector2,
		_aim: float, info: Dictionary) -> void: held[0] = info["held"])
	var line := GestureTemplates.preview_points(SpellData.spells["Ignite"].gesture)
	var mask: int = SpellData.spells["Ignite"].buttons
	_hand_tick(caster, 0, 0.0)
	OS.delay_msec(after_msec)
	for k in ticks:
		var record := InputRecord.new()
		record.late = true
		record.buttons = mask
		record.cursor = PackedVector2Array([line[mini(k, line.size() - 1)] * 3.0])
		caster.read(record)
	var up := InputRecord.new()
	up.late = true
	caster.read(up)
	return held[0]


## #440: a late record's held tick counts toward the charge, as far as real time has gone by. More
## records than that (a client sending faster than time passes) charge nothing.
func test_late_records_charge_no_faster_than_time_passes() -> void:
	var line := GestureTemplates.preview_points(SpellData.spells["Ignite"].gesture)
	assert_eq(_held_when_late(line.size(), 1000), line.size(), "a stall's records are all counted")
	var flood := int(Caster.CHARGE_SECONDS * Engine.physics_ticks_per_second) * 2
	assert_false(Caster.charged({"held": _held_when_late(flood, 100)}))
