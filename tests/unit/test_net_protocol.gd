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
	rec.sacrifice = "Ignite"
	rec.tapped = PackedVector2Array([Vector2(-5, 7)])
	rec.cursor = PackedVector2Array([Vector2(10, 20), Vector2(30, 40)])
	var dup := rec.duplicate()
	assert_eq(dup.tick, 12)
	assert_eq(dup.typed, "sana me")
	assert_eq(dup.sacrifice, "Ignite")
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
	assert_eq(list[0].sacrifice, "Ignite")
	assert_eq(list[0].tapped, rec.tapped)
	rec.clear_edges()
	assert_eq(rec.tapped.size(), 0, "a double click is asked for once")
	assert_eq(rec.sacrifice, "", "a sacrifice is asked for once")
	assert_false(NetInput.well_formed({"sacrifice": 123}))
	assert_false(NetInput.well_formed({"sacrifice": "x".repeat(NetInput.MAX_TYPED + 1)}))
	assert_true(NetInput.well_formed({"sacrifice": "Ignite"}))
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

	# A 7-record backlog after a brief stall drains in order without dropping a tick (#454).
	var burst := NetInput.Queue.new()
	var recs: Array = []
	for t in range(1, 8):
		var rec := InputRecord.new()
		rec.tick = t
		recs.append(rec)
	burst.add(recs)
	var got: Array[int] = []
	for _i in 8:
		for rec: InputRecord in burst.take():
			got.append(rec.tick)
	assert_eq(got, [1, 2, 3, 4, 5, 6, 7])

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


## #454: when real wall-clock time passed during a server stall, honest waiting records are walked
## (up to Engine.max_physics_steps_per_frame) instead of snapping the prediction behind.
func test_real_time_stall_walks_honest_backlog() -> void:
	var queue := NetInput.Queue.new()
	queue.take(0)
	var burst: Array = []
	for tick in range(1, 7):
		var record := InputRecord.new()
		record.tick = tick
		burst.append(record)
	queue.add(burst)
	# 100 ms elapsed at 60 Hz = 6 ticks of real time passed
	var given: Array[InputRecord] = queue.take(100)
	var walked := given.filter(func(rec: InputRecord) -> bool: return not rec.late)
	assert_eq(walked.size(), 6, "honest stall records are walked within real elapsed time")
	assert_eq(queue.applied, 6)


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
	var body1 := {
		"pos": Vector2(50, 60), "vel": Vector2(0, 0), "facing": 1.0,
		"anim": "idle", "marks": 0, "states": {}, "stroke": PackedVector2Array(),
		"look": "classic", "words": "", "veil": 0, "mod": Color.WHITE,
		"dead": false, "fainted": false, "gone": false,
		"cast_color": Color.WHITE, "casting": false, "look_dir": Vector2.RIGHT,
	}
	var s1 := NetSnapshot.plain(
		3, 1, {"position": Vector2(10, 20), "stamina": 100.0},
		{"Seat1": body1},
		PackedStringArray(["Seat0", "Seat1"]), PackedStringArray(), [], {}, {}
	)
	var p1 := line.pack(s1)
	var d1: Variant = NetSnapshot.decode(p1, held.snaps)
	assert_not_null(d1)
	assert_eq(d1["bodies"]["Seat1"]["pos"], Vector2(50, 60))
	held.keep(d1)
	line.ack(3)

	var body2 := body1.duplicate()
	body2["pos"] = Vector2(55, 60)
	body2["vel"] = Vector2(10, 0)
	var s2 := NetSnapshot.plain(
		6, 4, {"position": Vector2(14, 20), "stamina": 100.0},
		{"Seat1": body2},
		PackedStringArray(["Seat0", "Seat1"]), PackedStringArray(), [], {}, {},
		{"stamina": 72.0, "max_stamina": 100.0, "states": {"wet": 2.0}}
	)
	var p2 := line.pack(s2)
	# Delta should be smaller than full snapshot when only pos/vel changed
	assert_lt(p2.size(), p1.size() + 32)
	var d2: Variant = NetSnapshot.decode(p2, held.snaps)
	assert_not_null(d2)
	assert_eq(d2["tick"], 6)
	assert_eq(d2["own"]["position"], Vector2(14, 20))
	assert_eq(d2["bodies"]["Seat1"]["pos"], Vector2(55, 60))
	assert_eq(d2["bodies"]["Seat1"]["look"], "classic")
	assert_eq(d2["watch_hud"]["stamina"], 72.0)
	# Delta referencing unknown baseline is safely dropped.
	assert_null(NetSnapshot.decode(p2, {}))
	# Non-finite values are rejected.
	var bad := NetSnapshot.plain(
		9, 7, {"position": Vector2(NAN, 0)}, {}, PackedStringArray(), PackedStringArray(), [], {}, {}
	)
	assert_null(NetSnapshot.decode(NetSnapshot.pack(bad), {}))


func test_net_interp_buffer_interpolates_and_snaps() -> void:
	var interp := NetInterp.new()
	assert_true(interp.is_empty())
	interp.push(3, {"pos": Vector2(0, 0), "vel": Vector2(100, 0), "facing": 1.0, "anim": "run"})
	interp.push(6, {"pos": Vector2(30, 0), "vel": Vector2(100, 0), "facing": 1.0, "anim": "idle"})
	# Out-of-order sample is ignored
	interp.push(4, {"pos": Vector2(999, 0), "vel": Vector2.ZERO, "facing": -1.0, "anim": "death"})
	var mid := interp.sample(4.5)
	assert_almost_eq((mid["pos"] as Vector2).x, 15.0, 0.01)
	assert_eq(mid["anim"], "run")
	# Teleport jump snaps cleanly instead of lerping
	interp.push(9, {"pos": Vector2(1000, 0), "vel": Vector2.ZERO, "facing": -1.0, "anim": "idle"})
	assert_eq(interp.sample(7.5)["pos"], Vector2(1000, 0))
	# Clear empties the buffer
	interp.clear()
	assert_true(interp.is_empty())


func test_wizard_predict_agrees() -> void:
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
	Net._refusal = NetJoin.REFUSED
	Net._drop("The host has left the game.")
	Net.disconnected.disconnect(first)
	Net.disconnected.disconnect(second)
	assert_eq(heard, [NetJoin.REFUSED] as Array[String])


## The points of each stroke a caster reads from the records it is given.
func _reader_of_strokes(into: Array) -> Caster:
	var caster := Caster.new()
	add_child_autofree(caster)
	caster.casts = false
	caster.stroke_read.connect(
		func(_mask: int, points: PackedVector2Array, _gesture: String, _score: float) -> void:
			into.append(points.duplicate()))
	return caster


## One tick of a person drawing a line upward with two buttons from tick 6 to tick 25.
func _drawing_record(tick: int) -> InputRecord:
	var rec := InputRecord.new()
	rec.tick = tick
	if tick >= 6 and tick <= 25:
		rec.buttons = SpellData.LEFT | SpellData.RIGHT
		rec.cursor = PackedVector2Array([Vector2(100.0, 200.0 - 5.0 * (tick - 5))])
	return rec


## #440: ENet threw away nearly every unreliable packet of a client's after the server had stalled,
## for far longer than the four a record rides in, and a whole stroke never reached the server.
## Each record also goes once by the reliable line, which gets there late but always.
func test_a_stroke_arrives_whole_though_every_unreliable_packet_of_it_is_lost() -> void:
	var queue := NetInput.Queue.new()
	var drawn: Array = []
	var read: Array = []
	var client := _reader_of_strokes(drawn)
	var server := _reader_of_strokes(read)
	var unacked: Array = []
	var sure_tick := 0
	var on_the_way: Array = []  # [the tick it arrives, the packet] of the reliable line
	for tick in range(1, 121):
		if tick <= 60:
			var rec := _drawing_record(tick)
			client.read(rec)
			unacked.append(rec)
			if tick < 5 or tick > 40:  # (every packet between is lost)
				queue.add(NetInput.decode(NetInput.encode(
					unacked.slice(-NetInput.RECORDS_PER_PACKET))), false)
			var due := NetInput.due(unacked, sure_tick)
			if not due.is_empty():
				sure_tick = due[-1].tick
				on_the_way.append([tick + 20, NetInput.encode(due)])
		while not on_the_way.is_empty() and on_the_way[0][0] <= tick:
			queue.add(NetInput.decode(on_the_way.pop_front()[1]))
		for rec: InputRecord in queue.take(tick * 1000 / 60):
			server.read(rec)
	assert_eq(drawn.size(), 1)
	assert_eq(read, drawn, "the server read the very stroke that was drawn")


## #440: the unreliable line may not step over a tick, or the reliable copy of what was lost would
## find its place gone.
func test_only_the_reliable_line_steps_over_a_tick() -> void:
	var queue := NetInput.Queue.new()
	var records: Array = []
	for tick in range(1, 9):
		records.append(_drawing_record(tick))
	queue.add(records.slice(0, 2), false)
	assert_eq(queue.add(records.slice(4, 8), false), 0, "a gap on the unreliable line waits")
	assert_eq(queue.take().map(func(rec: InputRecord) -> int: return rec.tick), [1])
	queue.add(records.slice(0, 4))
	queue.add(records.slice(4, 8), false)
	var given: Array = []
	for k in 8:
		given.append_array(queue.take())
	assert_eq(given.map(func(rec: InputRecord) -> int: return rec.tick), range(2, 9))
	assert_eq(queue.add([_drawing_record(20)]), 11, "what was never sent is stepped over")


## What one server told this machine is not carried to the next (#401).
func test_leaving_forgets_what_the_last_server_told() -> void:
	var look := PartsLook.seeded_look(5)
	Net._held.keep({"tick": 6})
	Net._lines[2] = NetSnapshot.Line.new()
	Net.watching = ["P1", Vector2.ZERO]
	Net.looks.chose(2, look)
	assert_eq(Net.looks.look_of(2), look)
	Net.leave()
	assert_eq(Net._held.snaps.size(), 0, "snapshots held")
	assert_eq(Net._lines.size(), 0, "what each person was sent")
	assert_eq(Net.watching, [], "who was watched")
	assert_ne(Net.looks.look_of(2), look, "the look a person chose")
