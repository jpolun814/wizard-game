extends GutTest

## Unit tests for #468: soft cap, overload curve, Sacrifice removal, VoidPortal queueing/clearing,
## and familiar odds bump.


func test_familiar_odds_bumped() -> void:
	assert_eq(Pages.FAMILIAR_ODDS, 0.5)


func test_soft_cap_counts_unique_only_and_ignores_lobby() -> void:
	var ledger := Ledger.new()
	ledger.learn("Ignite")
	ledger.learn("Ignite")
	ledger.learn("Ignite")
	ledger.learn("chant:rift")
	ledger.learn("chant:mending")
	assert_eq(SpellbookCap.unique_count(ledger), 3)
	assert_eq(ledger.copies("Ignite"), 3)
	assert_eq(SpellbookCap.over_cap(ledger), 0)
	assert_eq(SpellbookCap.overload_px(ledger), 0.0)

	var lobby := Ledger.complete()
	assert_eq(SpellbookCap.unique_count(lobby), 0)
	assert_eq(SpellbookCap.over_cap(lobby), 0)
	assert_eq(SpellbookCap.overload_px(lobby), 0.0)


func test_overload_scales_past_soft_cap() -> void:
	assert_eq(SpellbookCap.overload_for(0), 0.0)
	var at_plus_one := SpellbookCap.overload_for(1)
	var at_plus_five := SpellbookCap.overload_for(5)
	var at_far_over := SpellbookCap.overload_for(13)
	assert_gt(at_plus_one, 0.0)
	assert_lt(at_plus_one, 1.5)
	assert_gt(at_plus_five, at_plus_one)
	assert_gt(at_far_over, 12.0)


func test_sacrifice_removes_all_copies_and_allows_last_spell() -> void:
	var ledger := Ledger.new()
	ledger.learn("Ignite")
	ledger.learn("Ignite")
	ledger.learn("Ignite")
	ledger.learn("Ignite")
	var v0 := ledger.version
	var removed := SpellbookCap.sacrifice(ledger, "Ignite")
	assert_eq(removed, 4)
	assert_false(ledger.knows("Ignite"))
	assert_eq(SpellbookCap.unique_count(ledger), 0)
	assert_gt(ledger.version, v0)
	assert_eq(SpellbookCap.sacrifice(ledger, "Ignite"), 0)


func test_void_portal_merges_and_clears() -> void:
	var vp := VoidPortal.new(null)
	assert_eq(vp.state, VoidPortal.IDLE)
	assert_eq(vp.stack_count(), 0)

	vp.add_to_void("Ignite", 4)
	assert_eq(vp.state, VoidPortal.WAITING)
	assert_eq(vp.timer, VoidPortal.WAIT_SECONDS)
	assert_eq(vp.stack_count(), 1)

	vp.add_to_void("Ignite", 2)
	assert_eq(vp.stack_count(), 1)

	vp.state = VoidPortal.OPEN
	vp.timer = 7.5
	vp.add_to_void("chant:rift", 1)
	assert_eq(vp.stack_count(), 2)
	assert_eq(vp.timer, 7.5)

	vp.clear()
	assert_eq(vp.state, VoidPortal.IDLE)
	assert_eq(vp.stack_count(), 0)
	vp.free()


func test_void_portal_open_stays_in_arrow_group() -> void:
	var vp := VoidPortal.new(null)
	add_child_autofree(vp)
	vp.open_at(Vector2(120.0, 240.0))
	assert_eq(vp.state, VoidPortal.OPEN)
	assert_true(vp.is_in_group(&"void_portals"),
		"open portal must stay in void_portals for EdgeArrows")
	vp.clear()
	assert_false(vp.is_in_group(&"void_portals"))


func test_chant_short_covers_every_ritual() -> void:
	for id: String in RitualInput.RITUALS:
		assert_true(SpellStrip.CHANT_SHORT.has(id), "missing CHANT_SHORT for %s" % id)
		assert_false(String(SpellStrip.CHANT_SHORT[id]).contains(" "),
			"CHANT_SHORT for %s should be one word" % id)


func test_spell_strip_grid_matches_soft_cap() -> void:
	assert_eq(SpellStrip.GRID_COLS, 4)
	assert_eq(Ledger.SOFT_CAP, 12)


func test_wobble_at_is_deterministic_and_zero_under_cap() -> void:
	var under := Ledger.new()
	under.learn("Ignite")
	assert_eq(SpellbookCap.wobble_at(under, 100, 0), Vector2.ZERO)

	var over := Ledger.new()
	for i in Ledger.SOFT_CAP + 4:
		over.learn("spell_%d" % i)
	var a := SpellbookCap.wobble_at(over, 120, 3)
	var b := SpellbookCap.wobble_at(over, 120, 3)
	var c := SpellbookCap.wobble_at(over, 121, 3)
	assert_eq(a, b, "same tick and sample must produce identical server/client wobble")
	assert_ne(a, Vector2.ZERO)
	assert_ne(a, c)
	assert_eq(ceili(float(Ledger.SOFT_CAP) / float(SpellStrip.GRID_COLS)), 3)

