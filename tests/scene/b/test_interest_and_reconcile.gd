extends GutTest

const WIZARD_SCENE := preload("res://scenes/wizard.tscn")

var _lab: Lab


func before_all() -> void:
	_lab = TestStage.open(self)
	await wait_physics_frames(3)


func after_all() -> void:
	TestStage.close(_lab)


func _make_shared(name_str: String, pos: Vector2) -> Wizard:
	var w: Wizard = WIZARD_SCENE.instantiate()
	w.name = name_str
	w.human = false
	var sync := Node.new()
	sync.name = "Sync"
	w.add_child(sync)
	_lab.add_child(w)
	w.global_position = pos
	return w


func test_interest_filters_distance_sneak_and_secret_spells() -> void:
	var spot := TestStage.floor_spot(_lab, -10)
	var own := _lab.player
	TestStage.reset_wizard(own, spot)
	var own_sync := Node.new()
	own_sync.name = "Sync"
	own.add_child(own_sync)

	var near_rival := _make_shared("NearRival", spot + Vector2(150.0, 0.0))
	var far_rival := _make_shared("FarRival", spot + Vector2(2500.0, 0.0))
	var sneak_rival := _make_shared("SneakRival", spot + Vector2(120.0, 0.0))
	sneak_rival.fade_time = 5.0
	await wait_physics_frames(2)

	var interest := Interest.new()
	interest.active = true
	interest.refresh(_lab, {2: own})
	assert_true(interest.tells(2, own))
	assert_true(interest.tells(2, near_rival))
	assert_false(interest.tells(2, far_rival))
	assert_false(interest.tells(2, sneak_rival))

	# Secret spell goes only to caster; persistent spell goes to all peers.
	var people := {2: own, 3: far_rival}
	var hex_aud := interest.audience(_lab, SpellData.spells["Hex"], own.center(), 2, [2, 3], people)
	assert_eq(hex_aud, [2])
	var wall_aud := interest.audience(
		_lab, SpellData.spells["Stone Wall"], own.center(), 2, [2, 3], people
	)
	assert_eq(wall_aud, [2, 3])

	# Interest.apply marks missing likenesses hidden and fallen ones dead.
	near_rival.peer = 3
	Interest.apply(_lab, PackedStringArray([String(own.name)]), PackedStringArray(["NearRival"]))
	assert_true(near_rival.out_of_sight)
	assert_true(near_rival.dead)

	for extra: Node in [own_sync, near_rival, far_rival, sneak_rival]:
		extra.queue_free()
	await wait_physics_frames(1)


func test_wizard_predict_reconcile_replays_and_preserves_timers() -> void:
	var spot := TestStage.floor_spot(_lab, -10)
	var w := _lab.player
	TestStage.reset_wizard(w, spot)
	await wait_physics_frames(2)
	var old_x := w.global_position.x
	w.predicted.clear()
	w.unacked.clear()
	var kept_at_1 := WizardState.kept(w)
	kept_at_1["lungs.air"] = 4.0
	w.predicted[1] = kept_at_1
	for tick in [1, 2, 3]:
		var rec := InputRecord.new()
		rec.tick = tick
		rec.walk = 1.0
		w.unacked.append(rec)

	var server_own := WizardState.snapshot(w)
	server_own["position"] = Vector2(old_x + 60.0, w.global_position.y)
	server_own["wet_time"] = 2.5
	w.lungs.air = 8.0
	WizardPredict.reconcile(w, server_own, 1)

	assert_eq(w.unacked.size(), 2)
	assert_gt(w.global_position.x, old_x + 40.0)
	assert_almost_eq(w.wet_time, 2.5, 0.1)
	# Replay runs ticks 2 and 3, recovering a couple frames of air from the restored 4.0s.
	assert_between(w.lungs.air, 4.0, 5.0)
	assert_true(w.global_position.is_finite())
	w.unacked.clear()
	w.predicted.clear()
