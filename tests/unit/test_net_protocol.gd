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
	rec.tapped = PackedVector2Array([Vector2(-5, 7)])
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
	assert_eq(list[0].tapped, rec.tapped)
	rec.clear_edges()
	assert_eq(rec.tapped.size(), 0, "a double click is asked for once")
	assert_false(NetInput.well_formed({"tapped": PackedVector2Array([Vector2(NAN, 0)])}))
	assert_false(NetInput.well_formed({"tapped": PackedVector2Array([Vector2.ZERO, Vector2.ZERO])}))
	assert_false(NetInput.well_formed({"walk": 99.0}))
	# (#372) a number that is not real is refused wherever it is
	for bad: float in [NAN, INF, -INF]:
		for point: Vector2 in [Vector2(bad, 0.0), Vector2(0.0, bad)]:
			var stroke := PackedVector2Array([Vector2.ZERO, point])
			assert_false(NetInput.well_formed({"cursor": stroke}), "a stroke through %s" % point)
			assert_false(NetInput.well_formed({"tapped": PackedVector2Array([point])}), "%s" % point)
		assert_false(NetInput.well_formed({"walk": bad}), "walk %s" % bad)
	assert_true(NetInput.well_formed({"cursor": PackedVector2Array([Vector2(-9000.0, 12.5)])}))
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


## #440: a stall of the server's brings many records at once. There is time to walk only one a tick,
## so the rest are given out for the hand alone: none is thrown away, and none is left to wait.
func test_records_there_is_no_time_to_walk_are_still_given_out() -> void:
	var queue := NetInput.Queue.new()
	var burst: Array = []
	for tick in range(1, 41):
		var record := InputRecord.new()
		record.tick = tick
		burst.append(record)
	queue.add(burst)
	var given: Array[InputRecord] = queue.take()
	var walked := given.filter(func(rec: InputRecord) -> bool: return not rec.late)
	assert_eq(walked.size(), 1, "a burst buys no extra walking")
	for k in NetInput.RECORDS_PER_PACKET:
		given.append_array(queue.take())
	assert_eq(given.map(func(rec: InputRecord) -> int: return rec.tick), range(1, 41))
	assert_eq(queue.applied, 40)
	assert_eq(queue.take().size(), 0, "no delay is left standing")


## How many of a stroke's held records count toward its charge when they all come at once, `ticks`
## of them with the idle ones before them in the same lot, `msec` after the queue was last read.
func _charging(ticks: int, msec: int) -> int:
	var queue := NetInput.Queue.new()
	queue.take(0)
	var burst: Array = []
	for k in ticks + 10:
		var record := InputRecord.new()
		record.tick = k + 1
		record.buttons = SpellData.LEFT if k >= 10 else 0
		burst.append(record)
	queue.add(burst)
	var given: Array[InputRecord] = queue.take(msec)
	for k in NetInput.RECORDS_PER_PACKET:
		given.append_array(queue.take(msec))
	return given.filter(func(rec: InputRecord) -> bool:
		return rec.buttons != 0 and not rec.beyond_time).size()


## #440: a held tick of a late record counts toward the charge as far as real time has gone by, even
## when the press itself was in the stall. More records than that (a client sending faster than time
## passes) charge nothing.
func test_late_records_charge_no_faster_than_time_passes() -> void:
	assert_eq(_charging(250, 4500), 250, "a stall's records are all counted")
	assert_lt(_charging(500, 100), int(Caster.CHARGE_SECONDS * Engine.physics_ticks_per_second))


## How many of count packets read at one moment are let through.
func _admitted(gates: NetInput.Gates, now_msec: int, count: int) -> int:
	var admitted := 0
	gates.read(now_msec)
	for i in count:
		if gates.of(1).admit(now_msec):
			admitted += 1
	return admitted


## The server's own stall: the client's backlog is let through, whether or not it had sent anything
## before, and read over more than one frame.
func test_net_gate_spares_the_backlog_of_a_server_stall() -> void:
	for sent_before in [0, 60]:
		var gates := NetInput.Gates.new()
		gates.of(1)
		assert_eq(_admitted(gates, 1000, sent_before), sent_before)
		assert_eq(_admitted(gates, 8000, 256), 256)
		assert_eq(_admitted(gates, 8016, 164), 164)


## A client silent while the server was reading saves up no more than BURST, and what a stall saves
## past BURST is no free flood and runs out.
func test_net_gate_still_stops_a_flood() -> void:
	var quiet := NetInput.Gates.new()
	quiet.of(1)
	for msec in range(1000, 8000, 16):
		quiet.read(msec)
	assert_eq(_admitted(quiet, 8000, 1000), NetInput.BURST)

	var stalled := NetInput.Gates.new()
	stalled.of(1)
	stalled.read(1000)
	var saved := NetInput.BURST + NetInput.MAX_PACKETS_PER_SECOND * 7
	assert_eq(_admitted(stalled, 8000, 1000), saved)

	var later := NetInput.Gates.new()
	later.of(1)
	later.read(1000)
	later.read(8000)
	for msec in range(8016, 16000, 16):
		later.read(msec)
	assert_eq(_admitted(later, 16000, 1000), NetInput.BURST)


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


## The first screen shows what `disconnected` says, and clears `farewell` as it does.
func test_a_refused_joiner_is_told_to_update() -> void:
	var heard: Array[String] = []
	var first := func(_why: String) -> void: Net.farewell = ""
	var second := func(why: String) -> void: heard.append(why)
	Net.disconnected.connect(first)
	Net.disconnected.connect(second)
	Net._refused = true
	Net._drop("The host has left the game.")
	Net.disconnected.disconnect(first)
	Net.disconnected.disconnect(second)
	assert_eq(heard, [NetJoin.REFUSED] as Array[String])
