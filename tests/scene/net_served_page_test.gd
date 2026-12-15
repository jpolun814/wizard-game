extends GdUnitTestSuite
## Layer: scene, on the stage (a designed page under the caster). A person's wizard on the dedicated server learns a page it reads standing under it, from the records the person sent
## (WizardHand.serve -> read_underfoot -> Arena.read_page), so that what the person is dealt in a match is in the ledger the server casts from.

const PEER := 7


func test_a_person_the_server_plays_learns_a_page_it_reads() -> void:
	var stage: SuiteStage = load("res://tests/support/suite_stage.tscn").instantiate()
	var host := await SuiteRoom.open_node(self, stage)
	await SuiteRoom.frames(self, 60)
	var arena := host.current as Arena
	var wizard: Wizard = arena.player  # the caster is the person (no brain)
	assert_bool(WizardNet.is_person(wizard)).override_failure_message("the stage's caster is not a person").is_true()
	wizard.ledger = Ledger.of([])
	var spell := String(SpellData.spells.keys()[0])
	var page := PagePickup.new()
	page.page = spell
	page.spoils.assign([spell])
	var spot := arena.ground_below(Vector2(wizard.global_position.x + 60.0, 0.0))
	page.position = spot
	arena.add_child(page)
	assert_bool(page.gives(wizard.ledger)).override_failure_message("the page on the stage is one the book already has").is_true()
	wizard.global_position = spot + Vector2(0.0, -20.0)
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
