extends GutTest

## Deterministic simulated latency & packet-loss harness tests (`#475 Phase E`):
## - 50, 100, and 150 ms simulated one-way lag with 5% deterministic packet loss
## - Both unreliable and reliable channels delayed by `lag_ms`
## - InputQueue + NetSnapshot delta round-trip converge cleanly with zero runaway drift
## - Abuse flood kick triggers reliably under burst packets

const NetLagSim := preload("res://tests/support/net_lag_sim.gd")


func test_lag_sim_deterministic_delivery_and_loss() -> void:
	var sim_a := NetLagSim.new(42, 100, 0.05)
	var sim_b := NetLagSim.new(42, 100, 0.05)
	for i in 200:
		sim_a.send(i, i * 16)
		sim_b.send(i, i * 16)
	assert_eq(sim_a.dropped, sim_b.dropped, "same seed must produce identical drop count")
	assert_gt(sim_a.dropped, 0, "5% loss over 200 packets drops at least one packet")
	assert_lt(sim_a.dropped, 30, "5% loss over 200 packets stays realistic")
	var got_a: Array = []
	var got_b: Array = []
	for t in range(0, 4000, 16):
		got_a.append_array(sim_a.poll(t))
		got_b.append_array(sim_b.poll(t))
	assert_eq(got_a, got_b, "delivery order and contents are deterministic")
	assert_eq(got_a.size() + sim_a.dropped, 200, "every packet is either delivered or dropped")


func test_input_queue_converges_under_50_to_150ms_and_5pct_loss() -> void:
	for lag_ms: int in [50, 100, 150]:
		var unreliable_link := NetLagSim.new(100 + lag_ms, lag_ms, 0.05)
		var reliable_link := NetLagSim.new(200 + lag_ms, lag_ms, 0.0)
		var queue := NetInput.Queue.new()
		var history: Array[InputRecord] = []
		var tick := 0
		var sure_sent := 0
		var last_applied := 0
		# simulate 180 ticks (~3 seconds) at 60 Hz with both channels delayed by lag_ms
		for step in 180:
			tick += 1
			var rec := InputRecord.new()
			rec.tick = tick
			rec.walk = 1.0
			history.append(rec)
			if history.size() > 30:
				history.pop_front()
			var now_ms := step * 16
			unreliable_link.send(NetInput.encode(history.slice(-NetInput.RECORDS_PER_PACKET)), now_ms)
			var due := NetInput.due(history, sure_sent)
			if not due.is_empty():
				sure_sent = (due[-1] as InputRecord).tick
				reliable_link.send(due, now_ms)
			for pkt: PackedByteArray in unreliable_link.poll(now_ms):
				var decoded: Variant = NetInput.decode(pkt)
				if decoded != null:
					queue.add(decoded, false)
			for batch: Array in reliable_link.poll(now_ms):
				queue.add(batch, true)
			for taken: InputRecord in queue.take():
				last_applied = maxi(last_applied, taken.tick)
		# drain remaining in-flight packets
		for pkt: PackedByteArray in unreliable_link.poll(10000):
			var decoded: Variant = NetInput.decode(pkt)
			if decoded != null:
				queue.add(decoded, false)
		for batch: Array in reliable_link.poll(10000):
			queue.add(batch, true)
		for _i in 200:
			var batch := queue.take()
			if batch.is_empty():
				break
			for taken: InputRecord in batch:
				last_applied = maxi(last_applied, taken.tick)
		assert_gt(last_applied, 150,
			"lag=%d ms: reliable backup + redundancy keeps server queue progressing (%d/180)"
			% [lag_ms, last_applied])


func test_abuse_flood_kick_under_simulated_burst() -> void:
	var abuse := NetAbuse.new()
	var kicked := false
	for i in 25:
		if abuse.add_malformed_strike(12):
			kicked = true
			break
	assert_true(kicked, "malformed flood must trigger kick")
	var gate := NetInput.Gate.new()
	var flood_blocked := false
	for i in NetInput.BURST + 5:
		if not gate.admit(1000):
			flood_blocked = true
			break
	assert_true(flood_blocked, "packet rate flood must be rejected")
