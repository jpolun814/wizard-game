extends GdUnitTestSuite
## Layer: scene. What a familiar does to the world when its wizard falls, or is swapped for another (33_familiars.md,
## the world's side: WorldPages.drop and Arena._bonded). Each test opens a real world and drives the same functions a
## fall or a Tab reaches. Header limit: this covers the bottles' names, schools and places, not how a player sees them.
## Stays on a real world: the subject is the world's own bottles and pages (world.pages.drop, world.pages.lay_bottle).

const PAGE_CLEAR := 48.0  # three tiles of 16 px (the spot a fallen bottle is laid at keeps this far from any page)


func test_a_death_lays_the_familiars_bottle_apart_from_the_book_and_clears_the_familiar() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	state.next_seed = 1
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := _world()
	var fallen: Wizard = world.player
	fallen.ledger = Ledger.new()
	fallen.ledger.learn("Fireball")
	fallen.ledger.set_familiar("Fire")
	world.pages.drop(fallen)

	assert_str(fallen.ledger.familiar) \
		.override_failure_message("the fallen wizard still has the familiar '%s'" % fallen.ledger.familiar) \
		.is_empty()
	var bottle := _bottle_of(world, "Bottle" + String(fallen.name) + "_fallen")
	assert_object(bottle).override_failure_message("the fallen familiar left no bottle").is_not_null()
	assert_str(bottle.school).is_equal("Fire")
	var pile := _node_named(world, "Spoils" + String(fallen.name))
	assert_object(pile).override_failure_message("the fallen wizard left no book to set the bottle apart from").is_not_null()
	var apart := bottle.global_position.distance_to(pile.global_position)
	assert_float(apart) \
		.override_failure_message("the bottle lies %.0f px from the book, not %.0f or more: a player cannot tell them apart" % [apart, PAGE_CLEAR]) \
		.is_greater_equal(PAGE_CLEAR)


func test_every_school_bottle_lands_clear_of_every_page() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	state.next_seed = 1
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := _world()
	var fallen: Wizard = world.player
	var worst := []
	for school: String in Pages.SCHOOLS:
		fallen.ledger = Ledger.new()
		fallen.ledger.learn("Fireball")
		fallen.ledger.set_familiar(school)
		world.pages.drop(fallen)
		var bottle := _bottle_of(world, "Bottle" + String(fallen.name) + "_fallen")
		assert_object(bottle).override_failure_message("no bottle for %s" % school).is_not_null()
		for pickup: Node in get_tree().get_nodes_in_group("pages"):
			if pickup.get_parent() != world or not is_instance_valid(bottle):
				continue
			var gap := bottle.global_position.distance_to(pickup.global_position)
			if gap < PAGE_CLEAR:
				worst.append("%s bottle %.0f px from %s" % [school, gap, pickup.name])
		# take the bottle away again, so the next school's bottle has the same name and no clash
		bottle.queue_free()
		await SuiteRoom.frames(self, 1)
	assert_array(worst) \
		.override_failure_message("bottles lie within %d px of a page: %s" % [PAGE_CLEAR, str(worst)]) \
		.is_empty()


func test_a_swap_leaves_the_old_familiar_in_a_bottle_named_for_the_new_one() -> void:
	var state := MatchState.new()
	state.first_biome = "jungle"
	state.next_seed = 1
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := _world()
	var wizard: Wizard = world.player
	wizard.ledger = Ledger.new()
	var at := wizard.global_position + Vector2(40.0, 0.0)
	# (laying a bottle clears its fallen wizard's familiar, so the wizard holds Water only after it is laid)
	world.pages.lay_bottle("TestFire", "Fire", at, String(wizard.name))
	wizard.ledger.set_familiar("Water")
	var bottle := _bottle_of(world, "TestFire")
	assert_object(bottle).override_failure_message("the test bottle was not laid").is_not_null()
	world.read_page(bottle, wizard)

	assert_str(wizard.ledger.familiar) \
		.override_failure_message("after the swap the familiar is '%s', not Fire" % wizard.ledger.familiar) \
		.is_equal("Fire")
	var old := _bottle_of(world, "TestFire_old")
	assert_object(old).override_failure_message("the familiar put aside left no bottle named TestFire_old").is_not_null()
	assert_str(old.school).is_equal("Water")


## The host's own world (not the first "world" in the tree, as in the page draw test).
func _world() -> World:
	var host := get_tree().get_first_node_in_group(&"match_host") as MatchHost
	return host.current as World


func _bottle_of(world: World, bottle_name: String) -> FamiliarBottle:
	return _node_named(world, bottle_name) as FamiliarBottle


func _node_named(world: World, node_name: String) -> Node:
	for node: Node in world.get_children():
		if String(node.name) == node_name:
			return node
	return null
