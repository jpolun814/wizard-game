extends GdUnitTestSuite
## Layer: scene. A person's wizard on the dedicated server learns a page it reads standing under it, from the records the person sent
## (WizardHand.serve -> read_underfoot -> Arena.read_page), so that what the person is dealt in a match is in the ledger the server casts from.

const PEER := 7


func test_a_person_the_server_plays_learns_a_page_it_reads() -> void:
	var state := MatchState.new()
	state.first_biome = "graveyard"
	var host := await SuiteRoom.open(self, "res://scenes/world.tscn", state)
	await SuiteRoom.frames(self, 60)
	var wizard: Wizard = null
	for each: Wizard in SpellTargets.wizards(get_tree()):
		if WizardNet.is_person(each):
			wizard = each
	assert_object(wizard).override_failure_message("no person in the world").is_not_null()
	var pages := get_tree().get_nodes_in_group("pages")
	var page: PagePickup = null
	for each in pages:
		if is_instance_valid(each) and each.gives(wizard.ledger):
			page = each
			break
	assert_object(page).override_failure_message("no page lies there that the book lacks").is_not_null()
	wizard.global_position = page.global_position + Vector2(0.0, -20.0)
	await SuiteRoom.frames(self, 30)  # (it falls onto the page)
	Net.netserver = true
	wizard.peer = PEER
	var before := wizard.ledger.count()
	var reading := InputRecord.new()
	reading.read = true
	for tick in 3:
		reading.tick = tick + 1
		NetInput.queue_in(Net.queues, PEER).add([reading.duplicate()])
		await SuiteRoom.frames(self, 1)
	Net.netserver = false
	Net.queues.erase(PEER)
	assert_int(wizard.ledger.count()).override_failure_message("the server's wizard held %d pages before reading and %d after" % [before, wizard.ledger.count()]).is_greater(before)
