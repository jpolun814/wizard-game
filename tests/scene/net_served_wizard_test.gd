extends GdUnitTestSuite
## Layer: scene. A person's wizard on the dedicated server runs on their records (WizardHand.serve). However fast the records come, the wizard
## takes no more ticks than time has passed, plus the one burst a late client is owed. Otherwise a changed client would move faster than anyone.

const PEER := 7
const FRAMES := 120


func test_records_sent_four_times_too_fast_do_not_speed_the_wizard_up() -> void:
	var host := await SuiteRoom.open(self, "res://tests/support/suite_stage.tscn")
	await SuiteRoom.frames(self, 60)
	var wizard := (host.current as Arena).player
	var was_peer := wizard.peer
	Net.netserver = true
	wizard.peer = PEER
	var before := wizard.input_tick
	var sent := 0
	for frame in FRAMES:
		var records: Array = []
		for i in NetInput.RECORDS_PER_PACKET:
			sent += 1
			var rec := InputRecord.new()
			rec.tick = sent
			rec.walk = 1.0
			records.append(rec)
		NetInput.queue_in(Net.queues, PEER).add(records)
		await SuiteRoom.frames(self, 1)
	var ran := wizard.input_tick - before
	Net.netserver = false
	wizard.peer = was_peer
	Net.queues.erase(PEER)
	assert_int(ran).override_failure_message("the wizard did not run on the records").is_greater(FRAMES / 2)
	assert_int(ran).override_failure_message("%d ticks run in %d frames" % [ran, FRAMES]).is_less_equal(FRAMES + 1 + Engine.max_physics_steps_per_frame)
