extends GutTest


func test_net_join_hello_and_uuid() -> void:
	assert_true(NetJoin.accepts(NetJoin.hello()))
	assert_false(NetJoin.accepts(PackedByteArray()))
	assert_false(NetJoin.accepts("not json".to_utf8_buffer()))
	var bad_ver := JSON.stringify({"protocol": NetJoin.PROTOCOL + 1}).to_utf8_buffer()
	assert_false(NetJoin.accepts(bad_ver))
	var bad_type := JSON.stringify({"protocol": "2"}).to_utf8_buffer()
	assert_false(NetJoin.accepts(bad_type))
	var a := NetJoin.new_uuid()
	var b := NetJoin.new_uuid()
	assert_eq(a.length(), 36)
	assert_ne(a, b)


func test_net_input_roundtrip_and_validation() -> void:
	var rec := InputRecord.new()
	rec.tick = 12
	rec.walk = 0.75
	rec.jump = true
	rec.typed = "sana me"
	rec.cursor = PackedVector2Array([Vector2(10, 20), Vector2(30, 40)])
	var dup := rec.duplicate()
	assert_eq(dup.tick, 12)
	assert_eq(dup.typed, "sana me")
	assert_eq(dup.cursor.size(), 2)

	var encoded := NetInput.encode([rec])
	var decoded: Variant = NetInput.decode(encoded)
	assert_not_null(decoded)
	var list: Array = decoded
	assert_eq(list.size(), 1)
	assert_eq(list[0].tick, 12)
	assert_almost_eq(list[0].walk, 0.75, 0.001)
	assert_true(list[0].jump)
	assert_eq(list[0].typed, "sana me")
	assert_false(NetInput.well_formed({"walk": 99.0}))
	assert_false(NetInput.well_formed({"unknown": 1}))
	assert_null(NetInput.decode(PackedByteArray([1, 2, 3])))
	assert_null(NetInput.decode(var_to_bytes({"not": "an array"})))
	var oversized := PackedByteArray()
	oversized.resize(NetInput.MAX_BYTES + 1)
	assert_null(NetInput.decode(oversized))


func test_net_input_queue_and_gate() -> void:
	var queue := NetInput.Queue.new()
	var r1 := InputRecord.new()
	r1.tick = 1
	var r2 := InputRecord.new()
	r2.tick = 2
	var r3 := InputRecord.new()
	r3.tick = 3
	# Duplicate and dropped packets: r1 sent again, then r2 + r3 arrive together.
	queue.add([r1])
	queue.add([r1, r2])
	assert_eq(queue.take()[0].tick, 1)
	queue.add([r2, r3])
	assert_eq(queue.take()[0].tick, 2)
	assert_eq(queue.applied, 2)

	var gate := NetInput.Gate.new()
	var admitted := 0
	for i in NetInput.BURST + 10:
		if gate.admit(1000):
			admitted += 1
	assert_eq(admitted, NetInput.BURST)


func test_net_snapshot_full_delta_and_loss_recovery() -> void:
	var line := NetSnapshot.Line.new()
	var held := NetSnapshot.Held.new()
	var s1 := NetSnapshot.plain(
		3, 1, {"position": Vector2(10, 20), "stamina": 100.0},
		{2: [Vector2(50, 60), Vector2(0, 0)]},
		PackedStringArray(["P1", "P2"]), PackedStringArray(), [], {}, {}
	)
	var p1 := line.pack(s1)
	var d1: Variant = NetSnapshot.decode(p1, held.snaps)
	assert_not_null(d1)
	held.keep(d1)
	line.ack(3)

	var s2 := NetSnapshot.plain(
		6, 4, {"position": Vector2(14, 20), "stamina": 100.0},
		{2: [Vector2(55, 60), Vector2(10, 0)]},
		PackedStringArray(["P1", "P2"]), PackedStringArray(), [], {}, {}
	)
	var p2 := line.pack(s2)
	var d2: Variant = NetSnapshot.decode(p2, held.snaps)
	assert_not_null(d2)
	assert_eq(d2["tick"], 6)
	assert_eq(d2["own"]["position"], Vector2(14, 20))
	# Delta referencing unknown baseline is safely dropped.
	assert_null(NetSnapshot.decode(p2, {}))
	# Non-finite values are rejected.
	var bad := NetSnapshot.plain(
		9, 7, {"position": Vector2(NAN, 0)}, {}, PackedStringArray(), PackedStringArray(), [], {}, {}
	)
	assert_null(NetSnapshot.decode(NetSnapshot.pack(bad), {}))


func test_snapshot_buffer_and_wizard_predict_agrees() -> void:
	var buf := NetSnapshot.Buffer.new()
	buf.add({"tick": 10, "bodies": {2: [Vector2(0, 0), Vector2.ZERO]}})
	buf.add({"tick": 16, "bodies": {2: [Vector2(60, 0), Vector2.ZERO]}})
	buf.add({"tick": 22, "bodies": {2: [Vector2(120, 0), Vector2.ZERO]}})
	var at := buf.at_delay()
	assert_eq(at[2][0], Vector2(60, 0))

	var mine := {"position": Vector2(10.0, 20.0), "stamina": 100.0}
	var close := {"position": Vector2(10.2, 20.0), "stamina": 100.4}
	var far := {"position": Vector2(15.0, 20.0), "stamina": 100.0}
	assert_true(WizardPredict.agrees(mine, close))
	assert_false(WizardPredict.agrees(mine, far))
	assert_true(WizardPredict.differing(mine, far).has("position"))
