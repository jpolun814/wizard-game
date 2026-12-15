extends GdUnitTestSuite
## Layer: scene. The bond value is antisymmetric: swapping S for C is worth exactly what the swap back is worth
## the other way (value(S holding C) == -value(C holding S)), for every pair of schools and for "no familiar".
## The read gate (BrainTravel._worth_reading) relies on this: a swap back must never be worth reading when the
## swap out was. A break here is the way issue #27 (the swap loop) comes back. Deterministic: a fixed ledger
## on the stage with one AI rival (SuiteStage.rivals): an identity over the bond's numbers, not a property of the jungle.

const EPS := 0.0001
const SCHOOLS := ["Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood"]


func test_the_bond_value_is_antisymmetric_for_every_pair_of_schools() -> void:
	Net.dedicated = true  # the seats play themselves, as in the soak
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	stage.rivals = 1
	var host := await SuiteRoom.open_node(self, stage)
	await SuiteRoom.frames(self, 2)
	var arena := host.current as Arena
	var rival: Wizard = null
	for wizard: Wizard in SpellTargets.wizards(arena.get_tree()):
		if wizard != arena.player:
			rival = wizard
	assert_object(rival).override_failure_message("the stage has no AI rival to test").is_not_null()
	if rival == null:
		Net.dedicated = false
		return
	rival.brain.set_level(BrainLevel.LEVELS)  # (the top level, as the world's own run was set)
	# two attacks of each school the wizard knows, so every school has a level to gain
	var known: Array = []
	for school: String in SCHOOLS:
		var taken := 0
		for name: String in SpellData.spells:
			var spell: Spell = SpellData.spells[name]
			if spell.school == school and not spell.strikes.is_empty() and taken < 2:
				known.append(name)
				taken += 1
	rival.ledger = Ledger.of(known)
	var goals: BrainGoals = rival.brain.goals
	var broken: Array[String] = []
	var checked := 0
	for held: String in [""] + SCHOOLS:
		for school: String in SCHOOLS:
			if school == held:
				continue
			rival.ledger.set_familiar(held)
			var gain := goals._bond_value(school)
			rival.ledger.set_familiar(school)
			var back := goals._bond_value(held) if held != "" else goals._bond_value("")
			checked += 1
			if absf(gain + back) > EPS:
				broken.append("%s holding %s = %.4f, %s holding %s = %.4f" % [school, held if held != "" else "none", gain, held if held != "" else "none", school, back])
	assert_int(checked).override_failure_message("no pairs were checked").is_greater(0)
	assert_array(broken).override_failure_message("bond values are not antisymmetric (#27): %s" % str(broken)).is_empty()
	Net.dedicated = false
