extends GdUnitTestSuite
## Layer: scene. A brain with a Water spellbook, in a real jungle world, walks to the Water bottle lying near it and bonds
## it, and leaves a Fire bottle lying farther off (docs/handoff/33b_familiars_build.md step 8, the done-when: "a brain walks
## to its strongest school's bottle and leaves a worse one"). The bottles lie on the floor under their x, as a
## dropped bottle does (see the laying below).
## The bond value comes only from the brain's own picture (BrainGoals._bond_value): nothing here sets it. Header limit: one
## seed; a red result here is a finding about the valuation, not a reason to change the test. Rival2 stands in view (2026-12-14).

const LOOK_FRAMES := 1800


func test_a_water_brain_bonds_the_water_bottle_and_leaves_the_fire_one() -> void:
	Net.dedicated = true  # the seats play themselves, as in the soak
	var state := MatchState.new()
	state.first_biome = "jungle"
	state.next_seed = 1
	state.level = BrainLevel.LEVELS
	state.random_start = false
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 2)
	var world := host.current as World
	var rival := world.get_node_or_null("Rival1") as Wizard
	assert_object(rival).override_failure_message("the jungle has no Rival1 to test").is_not_null()
	if rival == null:
		Net.dedicated = false
		return
	assert_bool(rival.brain != null and not rival.human).override_failure_message("Rival1 is not played by a brain").is_true()
	var water: Array = []
	for name: String in SpellData.spells:
		var spell: Spell = SpellData.spells[name]
		if spell.school == "Water" and not spell.strikes.is_empty() and water.size() < 3:
			water.append(name)
	assert_int(water.size()).override_failure_message("the table has no three Water attacks to test with").is_equal(3)
	rival.ledger = Ledger.of(water)
	# a second brain in view, as a real match has (owner's decision on issue #1, 2026-12-14): a state like slowed or
	# frozen has someone to land on, so the bond is a choice made among things that matter
	var foe := world.get_node_or_null("Rival2") as Wizard
	assert_object(foe).override_failure_message("the jungle has no Rival2 to put in view").is_not_null()
	if foe != null:
		foe.global_position = Vector2(rival.global_position.x + 220.0, rival.global_position.y)
	# on the floor under each x, found as a dropped bottle is (WorldPages.lay_bottle's spot starts from
	# world.floor_under, 8 px above, as _cluster_spots does). At the rival's height they hung in the air.
	var near := world.floor_under(Vector2(rival.global_position.x + 90.0, rival.global_position.y - 8.0))
	var far := world.floor_under(Vector2(rival.global_position.x - 500.0, rival.global_position.y - 8.0))
	world.pages.lay_bottle("TestWater", "Water", near, rival.name)
	world.pages.lay_bottle("TestFire", "Fire", far, rival.name)
	await SuiteRoom.frames(self, 2)
	var bonded := false
	for k in LOOK_FRAMES / 30:
		await SuiteRoom.frames(self, 30)
		if rival.ledger.familiar != "":
			bonded = true
			break
	assert_bool(bonded).override_failure_message("the Water brain never bonded a bottle in %d frames" % LOOK_FRAMES).is_true()
	assert_str(rival.ledger.familiar).override_failure_message("the Water brain bonded '%s', not Water" % rival.ledger.familiar).is_equal("Water")
	assert_bool(is_instance_valid(world.get_node_or_null("TestFire"))) \
		.override_failure_message("the Fire bottle the brain did not choose should still lie there").is_true()
	Net.dedicated = false
