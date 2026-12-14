extends GdUnitTestSuite
## Layer: scene. Copies of a page are picked up and raise levels (docs/handoff/32b_levels_build.md step 4).
## Checks: a fan of copies of a known spell raises it by all of them; a known page no longer stops the
## pickup; a fallen wizard's pile holds every copy; a read that arrives where the pickup is not yet
## still counts every copy (the other machine's view); a known spell's new level floats over the reader.
## Two machines are simulated in one process: the same read message is applied to two ledgers.
## Proves the counts. It does not prove how the float text looks or how the pile feels to pick up.


func _world() -> World:
	return get_tree().get_first_node_in_group(&"world") as World


func _spell() -> String:
	return SpellData.spells.keys()[0]


func _other_spell() -> String:
	return SpellData.spells.keys()[1]


func test_a_fan_of_copies_of_a_known_spell_raises_its_level_by_every_copy() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := _world()
	assert_object(world).override_failure_message("no world is running").is_not_null()
	var player := world.player
	var spell := _spell()
	player.ledger = Ledger.of([spell])
	var pickup := PagePickup.new()
	pickup.page = spell
	pickup.spoils.assign([spell, spell, spell])
	pickup.fan = true
	pickup.position = player.global_position + Vector2(0.0, -10.0)
	world.add_child(pickup)
	world.read_page(pickup, player)
	assert_int(player.ledger.level(spell)) \
		.override_failure_message("a fan of 3 copies of %s, read by a book holding one, made level %d, not 4" % [spell, player.ledger.level(spell)]) \
		.is_equal(4)
	assert_bool(pickup.is_queued_for_deletion()) \
		.override_failure_message("a known page stopped the pickup: it still lies on the ground") \
		.is_true()


func test_a_read_that_arrives_before_the_pickup_is_there_still_counts_every_copy() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := _world()
	var rival := world.player
	for each: Wizard in SpellTargets.wizards(get_tree()):
		if each != world.player:
			rival = each
			break
	var spell := _other_spell()
	rival.ledger = Ledger.new()
	# this machine has no pickup of that name yet: the read carries its copies, so the book still counts them
	world._page_read("NoPickupHere", String(rival.name), [spell, spell, spell])
	assert_int(rival.ledger.copies(spell)) \
		.override_failure_message("a read of 3 copies with no pickup here left %d copies in the book" % rival.ledger.copies(spell)) \
		.is_equal(3)


func test_a_fallen_wizards_pile_holds_every_copy_and_the_next_reader_gets_them_all() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := _world()
	var fallen: Wizard = world.player
	var spell := _spell()
	fallen.ledger = Ledger.new()
	for _i in 4:
		fallen.ledger.learn(spell)
	world.pages.drop(fallen)
	var pile: PagePickup = null
	for each in world.get_children():
		if each is PagePickup and String(each.name) == "Spoils" + String(fallen.name):
			pile = each
	assert_object(pile).override_failure_message("the fallen wizard left no pile").is_not_null()
	var copies := pile.spoils.count(spell)
	assert_int(copies) \
		.override_failure_message("the pile holds %d copies of %s, not the 4 the fallen wizard had" % [copies, spell]) \
		.is_equal(4)
	var reader: Wizard = null
	for each: Wizard in SpellTargets.wizards(get_tree()):
		if each != fallen:
			reader = each
			break
	reader.ledger = Ledger.new()
	world.read_page(pile, reader)
	assert_int(reader.ledger.copies(spell)) \
		.override_failure_message("the reader took %d copies of %s from the pile, not 4" % [reader.ledger.copies(spell), spell]) \
		.is_equal(4)


func test_a_known_spells_new_level_floats_over_the_reader_once() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := _world()
	var player := world.player
	var spell := _spell()
	player.ledger = Ledger.of([spell])
	var pickup := PagePickup.new()
	pickup.page = spell
	pickup.spoils.assign([spell, spell])
	pickup.fan = true
	pickup.position = player.global_position + Vector2(0.0, -10.0)
	world.add_child(pickup)
	world.read_page(pickup, player)
	var lines := []
	for each in world.get_children():
		if each is FloatText and (each as FloatText).text.begins_with(spell):
			lines.append((each as FloatText).text)
	assert_int(lines.size()) \
		.override_failure_message("a known spell raised by two copies showed %d lines (expected one): %s" % [lines.size(), str(lines)]) \
		.is_equal(1)
	assert_str(lines[0] if not lines.is_empty() else "") \
		.override_failure_message("the line over the reader did not show the new level (expected \"%s 3\")" % spell) \
		.is_equal("%s 3" % spell)


func test_a_mirage_of_a_known_spell_tempts_but_never_raises_a_level() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := _world()
	var player := world.player
	var spell := _spell()
	player.ledger = Ledger.of([spell])
	var mirage := Mirage.new()
	mirage.page = spell
	mirage.position = player.global_position + Vector2(0.0, -10.0)
	world.add_child(mirage)
	world.read_page(mirage, player)
	assert_int(player.ledger.level(spell)) \
		.override_failure_message("a Mirage of %s raised the level to %d: a fake must never give a level" % [spell, player.ledger.level(spell)]) \
		.is_equal(1)


func test_a_mirage_read_carries_no_pages_to_a_machine_without_it() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := _world()
	var rival := world.player
	for each: Wizard in SpellTargets.wizards(get_tree()):
		if each != world.player:
			rival = each
			break
	var spell := _other_spell()
	rival.ledger = Ledger.new()
	var mirage := Mirage.new()
	mirage.page = spell
	# the other machines are sent what a Mirage carries: nothing
	world._page_read("NoMirageHere", String(rival.name), mirage.pages_here())
	mirage.free()  # (never put in the tree, so nothing else frees it)
	assert_int(rival.ledger.count()) \
		.override_failure_message("a Mirage read taught a machine without it %d pages: a fake must never give one" % rival.ledger.count()) \
		.is_equal(0)


func test_a_read_is_counted_once_even_when_it_arrives_twice() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 30)
	var world := _world()
	var player := world.player
	var spell := _spell()
	player.ledger = Ledger.new()
	var pickup := PagePickup.new()
	pickup.page = spell
	pickup.spoils.assign([spell, spell])
	pickup.fan = true
	pickup.position = player.global_position + Vector2(0.0, -10.0)
	world.add_child(pickup)
	var pickup_name := String(pickup.name)
	world.read_page(pickup, player)
	world._page_read(pickup_name, String(player.name), [spell, spell])
	assert_int(player.ledger.copies(spell)) \
		.override_failure_message("a read of 2 copies that arrived twice made %d copies, not 2" % player.ledger.copies(spell)) \
		.is_equal(2)
