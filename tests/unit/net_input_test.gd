extends GdUnitTestSuite
## Layer: unit (rules, no world). NetInput (scripts/core/net_input.gd) is the wire form of a person's input records: what the server reads from
## a packet must be the records the person sent, and anything malformed is refused, never half used. Rules, not numbers.


func _record(tick: int) -> InputRecord:
	var rec := InputRecord.new()
	rec.tick = tick
	rec.walk = 0.5
	rec.jump = true
	rec.buttons = 3
	rec.cursor = PackedVector2Array([Vector2(10, 20), Vector2(11, 21)])
	return rec


func test_records_come_back_as_they_went_out() -> void:
	var sent := [_record(7), _record(8)]
	var got: Variant = NetInput.decode(NetInput.encode(sent))
	assert_bool(got is Array).is_true()
	assert_int((got as Array).size()).is_equal(2)
	assert_int((got as Array)[1].tick).is_equal(8)
	assert_bool((got as Array)[0].jump).is_true()


func test_a_packet_that_is_not_bytes_of_records_is_refused() -> void:
	assert_bool(NetInput.decode(var_to_bytes(5)) == null).is_true()


func test_too_many_records_in_one_packet_are_refused() -> void:
	var many: Array = []
	for i in range(NetInput.RECORDS_PER_PACKET + 1):
		many.append(_record(i))
	assert_bool(NetInput.decode(NetInput.encode(many)) == null).is_true()


func test_a_field_out_of_range_is_refused() -> void:
	var data := _record(5).to_data()
	data["walk"] = 9.0
	assert_bool(NetInput.well_formed(data)).is_false()


func test_an_unknown_field_is_refused() -> void:
	var data := _record(5).to_data()
	data["teleport"] = true
	assert_bool(NetInput.well_formed(data)).is_false()


func test_too_many_cursor_points_are_refused() -> void:
	var rec := _record(5)
	var points := PackedVector2Array()
	for i in range(NetInput.MAX_CURSOR_POINTS + 1):
		points.append(Vector2(i, i))
	rec.cursor = points
	assert_bool(NetInput.well_formed(rec.to_data())).is_false()


func test_an_honest_client_is_let_through_when_a_hitch_delivers_its_packets_at_once() -> void:
	var gate := NetInput.Gate.new()
	var refused := 0
	for tick in range(60):  # a second of ordinary play, one packet a tick
		refused += 0 if gate.admit(tick * 1000 / 60) else 1
	for i in range(140):  # then everything sent while the server was busy, read in one go
		refused += 0 if gate.admit(2400) else 1
	assert_int(refused).is_equal(0)


func test_a_flood_is_refused() -> void:
	var gate := NetInput.Gate.new()
	var admitted := 0
	for i in range(200):
		admitted += 1 if gate.admit(1000) else 0
	assert_int(admitted).is_equal(NetInput.BURST)


func test_a_client_that_stays_over_the_rate_runs_out() -> void:
	var gate := NetInput.Gate.new()
	var refused := false
	for i in range(1200):  # 200 a second for six seconds
		refused = refused or not gate.admit(i * 5)
	assert_bool(refused).is_true()


func test_a_refused_client_is_admitted_again_after_a_pause() -> void:
	var gate := NetInput.Gate.new()
	for i in range(200):  # a flood empties the bucket
		gate.admit(1000)
	assert_bool(gate.admit(1000)).is_false()
	assert_bool(gate.admit(3000)).is_true()  # two seconds later the bucket has refilled

func _records(from: int, to: int) -> Array:
	var out: Array = []
	for tick in range(from, to + 1):
		var rec := InputRecord.new()
		rec.tick = tick
		out.append(rec)
	return out


func test_records_that_come_late_run_one_a_tick_not_all_at_once() -> void:
	var queue := NetInput.Queue.new()
	for tick in 3:
		assert_int(queue.take().size()).is_equal(0)
	queue.add(_records(1, 4))
	var ran := queue.take()
	assert_int(ran.size()).is_equal(1)  # (a person's time moves with the world's: one record a tick)
	assert_int(ran[0].tick).is_equal(1)
	assert_int(queue.applied).is_equal(1)


func test_nothing_runs_until_a_few_records_are_waiting_and_then_one_a_tick() -> void:
	var queue := NetInput.Queue.new()
	queue.add(_records(1, 1))
	assert_int(queue.take().size()).is_equal(0)  # (kept back, so that a late packet has a record to run)
	queue.add(_records(2, 2))
	assert_int(queue.take().size()).is_equal(1)
	for tick in 20:
		queue.add(_records(3 + tick, 3 + tick))
		assert_int(queue.take().size()).is_equal(1)


func test_a_backlog_is_run_two_a_tick_until_it_is_the_held_few() -> void:
	var queue := NetInput.Queue.new()
	queue.add(_records(1, 4))
	queue.take()
	queue.add(_records(5, 8))
	while queue.applied < 8:
		assert_int(queue.take().size()).is_between(1, 2)


func test_a_record_sent_again_is_run_once() -> void:
	var queue := NetInput.Queue.new()
	queue.add(_records(1, 2))
	queue.add(_records(1, 3))
	var ran := queue.take()
	queue.add(_records(2, 3))
	ran.append_array(queue.take())
	ran.append_array(queue.take())
	assert_int(ran.size()).is_equal(3)


func test_records_sent_faster_than_time_passes_gain_nothing() -> void:
	var queue := NetInput.Queue.new()
	var ran := 0
	var ticks := 600
	for tick in ticks:
		queue.add(_records(tick * 4 + 1, tick * 4 + 4))
		ran += queue.take().size()
	assert_int(ran).is_less_equal(ticks + Engine.max_physics_steps_per_frame)


func test_a_server_that_stalled_does_not_stay_behind() -> void:
	var queue := NetInput.Queue.new()
	queue.add(_records(1, 60))  # a second of records read at once, with no time saved up
	var newest := 60
	for tick in 30:
		queue.take()
		newest += 1
		queue.add(_records(newest, newest))
	assert_int(newest - queue.applied).is_less_equal(NetInput.RECORDS_PER_PACKET + 1)
