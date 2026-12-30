extends GutTest

## Scene-level deterministic lag & packet-loss harness (`#475 Phase E`):
## Exercises real `WizardPredict.reconcile`, `NetSnapshot.Line` delta round-trip, and
## cast-rejection stamina rollback under 50, 100, and 150 ms simulated latency with 5% loss.

const NetLagSim := preload("res://tests/support/net_lag_sim.gd")


func test_wizard_predict_reconciles_under_lag_and_loss() -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(2)
	var wizard: Wizard = lab.player
	var start_pos := wizard.global_position
	var server_line := NetSnapshot.Line.new()
	var client_held := NetSnapshot.Held.new()

	for lag_ms: int in [50, 100, 150]:
		var snap_link := NetLagSim.new(300 + lag_ms, lag_ms, 0.05)
		var ack := 0
		for tick in range(1, 61):
			# simulate server moving the wizard deterministically and sending 20 Hz snapshots
			var server_pos := start_pos + Vector2(float(tick) * 2.0, 0.0)
			if tick % NetSnapshot.SEND_EVERY == 0:
				var own := WizardState.snapshot(wizard)
				own["position"] = server_pos
				own["velocity"] = Vector2(120.0, 0.0)
				var pkt := server_line.pack(NetSnapshot.plain(
					tick, tick, own, {}, PackedStringArray(), PackedStringArray(), [], {}, {}, {}))
				snap_link.send(pkt, tick * 16)
			for pkt: PackedByteArray in snap_link.poll(tick * 16):
				var snap: Variant = NetSnapshot.decode(pkt, client_held.snaps)
				if snap != null:
					client_held.keep(snap)
					server_line.ack(int(snap["tick"]))
					ack = int(snap["ack"])
					WizardPredict.reconcile(wizard, snap["own"], ack)
		# drain final snapshots
		for pkt: PackedByteArray in snap_link.poll(10000):
			var snap: Variant = NetSnapshot.decode(pkt, client_held.snaps)
			if snap != null:
				client_held.keep(snap)
				ack = int(snap["ack"])
				WizardPredict.reconcile(wizard, snap["own"], ack)
		assert_gt(ack, 40, "lag=%d ms: snapshots reconcile reliably (%d/60)" % [lag_ms, ack])
		assert_true(wizard.global_position.is_finite(), "reconciled position stays finite")
	TestStage.close(lab)


func test_cast_rejection_restores_stamina_under_reconcile() -> void:
	var lab := TestStage.open(self)
	await wait_physics_frames(2)
	var wizard: Wizard = lab.player
	var server_own := WizardState.snapshot(wizard)
	server_own["stamina"] = 80.0
	# client predicted a cast and spent stamina locally, then server rejects it
	wizard.stamina = 35.0
	WizardPredict.reconcile(wizard, server_own, 10)
	assert_almost_eq(wizard.stamina, 80.0, 0.5,
		"server snapshot overrides rejected client-predicted stamina spend")
	TestStage.close(lab)
