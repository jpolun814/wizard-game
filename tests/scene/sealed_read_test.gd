extends GdUnitTestSuite
## Layer: scene. A sealed starting pile is read the way the player reads it: a wizard stands over it and Tab is pressed
## (WizardHand.read_underfoot), and its book gains pages. Done in a ground world and in the sky. This proves only that
## the read gives pages from a pile. It does NOT cover the brain's belief in a freed pile: that path is
## brain_travel.read_page_underfoot, and the sky soak (soak/biome_soak_test[sky]) is what fails when it breaks (a
## mutation check with forget_thing disabled: the soak went red, this test stayed green). Nor the look of the flight.
## Stays on a real world: a sealed pile is drawn from the world's own starting bags (Arena.read_page calls the world's
## WorldPages.draw, which the stage does not have), so the world is the subject here.


func test_tab_on_a_starting_pile_on_the_ground_gives_pages() -> void:
	await _read_a_start_pile("jungle")


func test_tab_on_a_starting_pile_in_the_sky_gives_pages() -> void:
	await _read_a_start_pile("sky")


func _read_a_start_pile(biome: String) -> void:
	var state := MatchState.new()
	state.first_biome = biome
	state.next_seed = 1
	state.level = BrainLevel.LEVELS
	state.random_start = false
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 2)
	var world := host.current as World
	assert_object(world).override_failure_message("no %s world is running" % biome).is_not_null()
	var wizard: Wizard = world.player
	wizard.infinite_time = 1.0e9
	wizard.ledger = Ledger.of([])
	var pile: PagePickup = null
	for pickup: PagePickup in get_tree().get_nodes_in_group("pages"):
		if pickup.get_parent() == world and pickup.sealed == "start":
			pile = pickup
			break
	assert_object(pile).override_failure_message("the %s world laid no starting pile" % biome).is_not_null()
	if pile == null:
		return
	wizard.global_position = pile.global_position + Vector2(0.0, -20.0)  # just above it, as a walk onto it ends
	await SuiteRoom.frames(self, 3)
	var pile_id := pile.get_instance_id()
	WizardHand.read_underfoot(wizard)
	await SuiteRoom.frames(self, 3)
	assert_int(wizard.ledger.count()) \
		.override_failure_message("Tab on a starting pile in the %s world gave no pages: the book has %d" % [biome, wizard.ledger.count()]) \
		.is_greater(0)
