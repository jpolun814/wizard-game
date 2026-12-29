extends CreatureStage

## A correction from the dedicated server plays ticks over (WizardPredict.reconcile): what was seen
## and heard when they were first played is not seen or heard again.


## Makes a wizard the person's own, as their machine under the server has it: theirs, and driven
## elsewhere.
func _predicted(wizard: Wizard) -> void:
	wizard.peer = Net.my_id()
	wizard.set_multiplayer_authority(2)


## Corrects the person's wizard and replays `ticks` records, `press` setting what one of them asks.
## Gives how many more nodes there are (a sound and a burst of particles are each a node).
func _replay(wizard: Wizard, ticks: int, press := Callable()) -> int:
	_predicted(wizard)
	wizard.predicted.clear()
	wizard.unacked.clear()
	wizard.predicted[1] = WizardState.kept(wizard)
	var told := WizardState.snapshot(wizard)
	told["position"] = wizard.global_position + Vector2(8.0, 0.0)
	for tick in range(1, ticks + 2):
		var record := InputRecord.new()
		record.tick = tick
		if tick == 2 and press.is_valid():
			press.call(record)
		wizard.unacked.append(record)
	# (a restore makes the timer of each condition the first time: not something anyone sees)
	WizardState.restore(wizard, told)
	var before := get_tree().get_node_count()
	WizardPredict.reconcile(wizard, told, 1)
	wizard.unacked.clear()
	wizard.predicted.clear()
	return get_tree().get_node_count() - before


func _standing() -> Wizard:
	var wizard := _wizard(Vector2.ZERO)
	wizard.human = true
	for k in 10:
		WizardStep.tick(wizard, InputRecord.new(), WizardPredict.DELTA)
	return wizard


func test_a_punch_that_lands() -> void:
	var rival := _wizard(Vector2(30.0, 0.0))
	var wizard := _standing()
	var punch := func(record: InputRecord) -> void: record.punch = true
	assert_eq(_replay(wizard, 20, punch), 0)
	wizard.free()
	rival.free()


func test_a_bears_swipe_that_lands() -> void:
	var rival := _wizard(Vector2(30.0, 0.0))
	var wizard := _standing()
	wizard.bear.begin()
	await wait_physics_frames(2)
	var swipe := func(record: InputRecord) -> void: record.buttons = SpellData.LEFT
	assert_eq(_replay(wizard, 40, swipe), 0)
	assert_eq(wizard.releasing, 0.0, "no rearing up again")
	wizard.free()
	rival.free()


func test_the_stone_rising() -> void:
	var wizard := _standing()
	wizard.golem.begin()
	await wait_physics_frames(2)
	assert_eq(_replay(wizard, roundi(GolemForm.RISE_TIME / WizardPredict.DELTA) + 5), 0)
	wizard.free()


func test_the_drips_of_a_wet_oiled_body() -> void:
	var wizard := _standing()
	wizard.wet_time = 5.0
	wizard.oiled_time = 5.0
	wizard.marks = Wizard.WET | Wizard.OILED  # (which a likeness answers by)
	assert_eq(_replay(wizard, 40), 0)
	wizard.free()


func test_the_ice_giving_way() -> void:
	var wizard := _standing()
	wizard.frozen_time = 0.05
	assert_eq(_replay(wizard, 10), 0)
	assert_false(wizard.is_frozen(), "the time still ran out")
	wizard.free()


func test_a_predicted_tick_ticks_the_coat_once() -> void:
	var wizard := _standing()
	_predicted(wizard)
	wizard.coat.set_timers({"burn_in": 0.0, "show_in": 1.0, "rain": 1.0})
	var peer := ENetMultiplayerPeer.new()
	assert_eq(peer.create_client("127.0.0.1", 1), OK)
	multiplayer.multiplayer_peer = peer
	wizard.call(&"_physics_process", WizardPredict.DELTA)
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	assert_almost_eq(float(wizard.coat.timers()["show_in"]), 1.0 - WizardPredict.DELTA, 0.0001)
	wizard.free()


## A stroke held on a tick holds that tick's stamina back when it is played over, whatever the hand
## does now.
func test_a_tick_is_replayed_with_the_hand_it_had() -> void:
	var wizard := _standing()
	_predicted(wizard)
	wizard.since_spend = 5.0
	wizard.predicted.clear()
	wizard.unacked.clear()
	wizard.predicted[1] = WizardState.kept(wizard)
	wizard.casting = true
	wizard.predicted[2] = WizardState.kept(wizard)
	wizard.casting = false
	var record := InputRecord.new()
	record.tick = 2
	wizard.unacked.append(record)
	var told := WizardState.snapshot(wizard)
	told["position"] = wizard.global_position + Vector2(8.0, 0.0)
	WizardPredict.reconcile(wizard, told, 1)
	assert_almost_eq(wizard.since_spend, WizardPredict.DELTA, 0.0001, "held back from that tick")
	assert_false(wizard.casting, "and the hand is as it is now")
	wizard.free()
