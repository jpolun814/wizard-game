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
