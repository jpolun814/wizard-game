extends GdUnitTestSuite
## Layer: unit (rules, no world). NetSnapshot (scripts/core/net_snapshot.gd) is what the server sends a client each few ticks, and the client's
## buffer of them. A snapshot that does not survive the packet, a bad one, or an old one must never be used. Rules, not numbers.


func _own() -> Dictionary:
	return {"position": Vector2(12, 34), "stamina": 40.0, "facing": 1}


func test_a_snapshot_comes_back_as_it_went_out() -> void:
	var got: Variant = NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {3: [Vector2(1, 2), Vector2(0, -1)]}))
	assert_bool(got is Dictionary).is_true()
	assert_int(int(got["tick"])).is_equal(30)
	assert_int(int(got["ack"])).is_equal(7)
	assert_bool(got["own"] is Dictionary).is_true()
	assert_bool(got["bodies"].has(3)).is_true()


func test_a_packet_that_is_not_a_snapshot_is_refused() -> void:
	assert_bool(NetSnapshot.decode(var_to_bytes([1, 2, 3]).compress(FileAccess.COMPRESSION_DEFLATE)) == null).is_true()


func test_a_nan_number_is_refused() -> void:
	var bad := _own()
	bad["stamina"] = NAN
	assert_bool(NetSnapshot.decode(NetSnapshot.encode(30, 7, bad, {})) == null).is_true()


func test_a_late_snapshot_is_not_kept() -> void:
	var buffer := NetSnapshot.Buffer.new()
	buffer.add({"tick": 30, "bodies": {}})
	buffer.add({"tick": 24, "bodies": {}})
	buffer.add({"tick": 30, "bodies": {}})
	assert_int(buffer._snaps.size()).is_equal(1)


## A wizard that has not stood anywhere yet (falling in, or flying) says so with Vector2.INF.
func test_a_wizard_that_has_not_stood_yet_is_not_refused() -> void:
	var own := _own()
	own["firm"] = Vector2.INF
	var got: Variant = NetSnapshot.decode(NetSnapshot.encode(30, 7, own, {}))
	assert_bool(got != null and got["own"]["firm"] == Vector2.INF).is_true()


func test_an_infinite_position_is_still_refused() -> void:
	var own := _own()
	own["position"] = Vector2.INF
	assert_bool(NetSnapshot.decode(NetSnapshot.encode(30, 7, own, {})) == null).is_true()


## The three lists a snapshot always carries (Interest): who is shown, who has fallen, and what a fallen person watches.
func test_the_lists_of_names_and_the_watch_come_back_as_they_went_out() -> void:
	var got: Variant = NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {}, PackedStringArray(["Rival1", "Wizard7"]),
		PackedStringArray(["Rival3"]), ["Rival1", Vector2(40, 50)]))
	assert_bool(got != null).is_true()
	assert_array(Array(got["shown"])).is_equal(["Rival1", "Wizard7"])
	assert_array(Array(got["fallen"])).is_equal(["Rival3"])
	assert_str(got["watch"][0]).is_equal("Rival1")
	assert_vector(got["watch"][1]).is_equal(Vector2(40, 50))


func test_a_snapshot_with_a_list_that_is_too_long_or_a_name_that_is_not_one_is_refused() -> void:
	var many := PackedStringArray()
	for i in NetSnapshot.MAX_NAMES + 1:
		many.append("Rival%d" % i)
	assert_bool(NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {}, many)) == null).is_true()
	var long_name := PackedStringArray(["x".repeat(NetSnapshot.MAX_NAME + 1)])
	assert_bool(NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {}, PackedStringArray(), long_name)) == null).is_true()
	assert_bool(NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {}, PackedStringArray(), PackedStringArray(), ["Rival1"])) == null).is_true()
	assert_bool(NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {}, PackedStringArray(), PackedStringArray(), [7, Vector2.ZERO])) == null).is_true()
	assert_bool(NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {}, PackedStringArray(), PackedStringArray(), ["a", Vector2(NAN, 0)])) == null).is_true()


## The boulders near a person: the server's word of where each is, for the person's machine to put its copy there.
func test_the_boulders_come_back_as_they_went_out() -> void:
	var rocks := {"Boulder_Rival1_3": [Vector2(40, 50), 0.5, Vector2(10, -20)]}
	var got: Variant = NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {}, PackedStringArray(), PackedStringArray(), [], rocks))
	assert_bool(got != null).is_true()
	assert_vector(got["rocks"]["Boulder_Rival1_3"][0]).is_equal(Vector2(40, 50))
	assert_float(got["rocks"]["Boulder_Rival1_3"][1]).is_equal(0.5)


func test_the_status_bubbles_come_back_and_an_endless_clock_goes_as_minus_one() -> void:
	var states := {"holding": 7.5, "unlimited": INF}
	var got: Variant = NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {}, PackedStringArray(),
		PackedStringArray(), [], {}, states))
	assert_bool(got != null).is_true()
	assert_float(got["states"]["holding"]).is_equal(7.5)
	assert_float(got["states"]["unlimited"]).is_equal(-1.0)


func test_a_status_bubble_that_is_not_one_is_refused() -> void:
	var packet := NetSnapshot.encode(30, 7, _own(), {}, PackedStringArray(), PackedStringArray(), [],
		{}, {"x".repeat(NetSnapshot.MAX_NAME + 1): 1.0})
	assert_bool(NetSnapshot.decode(packet) == null).is_true()


func test_a_boulder_at_an_infinite_place_or_too_many_boulders_are_refused() -> void:
	var bad := {"Boulder_Rival1_3": [Vector2.INF, 0.5, Vector2.ZERO]}
	assert_bool(NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {}, PackedStringArray(), PackedStringArray(), [], bad)) == null).is_true()
	var many := {}
	for k in NetSnapshot.MAX_ROCKS + 1:
		many["Boulder_Rival1_%d" % k] = [Vector2.ZERO, 0.0, Vector2.ZERO]
	assert_bool(NetSnapshot.decode(NetSnapshot.encode(30, 7, _own(), {}, PackedStringArray(), PackedStringArray(), [], many)) == null).is_true()


func _whole(tick: int, own: Dictionary, bodies: Dictionary, shown := PackedStringArray()) -> Dictionary:
	return NetSnapshot.plain(tick, tick - 1, own, bodies, shown, PackedStringArray(), [], {}, {})


## A delta against the snapshot the client holds comes back as the whole one it stands for, and is smaller.
func test_a_delta_comes_back_whole_and_smaller() -> void:
	var own := _own()
	for i in 40:
		own["field_%d" % i] = float(i) * 1.5
	var held := _whole(30, own.duplicate(), {3: [Vector2(1, 2), Vector2(0, -1)], 4: [Vector2(5, 5), Vector2.ZERO]})
	var kept := NetSnapshot.decode(NetSnapshot.pack(held)) as Dictionary
	var next_own := own.duplicate()
	next_own["stamina"] = 41.0
	next_own["field_3"] = 99.0
	next_own.erase("field_9")
	var next := _whole(33, next_own, {3: [Vector2(2, 2), Vector2(0, -1)]}, PackedStringArray(["Rival1"]))
	var delta := NetSnapshot.pack(next, held)
	assert_bool(delta.size() < NetSnapshot.pack(next).size() / 2).override_failure_message("a delta is half the whole or less").is_true()
	var got: Variant = NetSnapshot.decode(delta, {30: kept})
	assert_bool(got != null).is_true()
	assert_int(int(got["tick"])).is_equal(33)
	assert_dict(got["own"]).is_equal(next_own)
	assert_dict(got["bodies"]).is_equal(next["bodies"])
	assert_array(Array(got["shown"])).is_equal(["Rival1"])


## A delta of a snapshot the client does not hold is dropped, never guessed at.
func test_a_delta_from_a_snapshot_not_held_is_refused() -> void:
	var held := _whole(30, _own(), {})
	var next := _whole(33, _own(), {})
	assert_bool(NetSnapshot.decode(NetSnapshot.pack(next, held), {}) == null).is_true()


## What a delta says is checked like any snapshot: a changed field that is not a number is refused.
func test_a_delta_with_a_bad_number_is_refused() -> void:
	var held := _whole(30, _own(), {})
	var bad := _own()
	bad["stamina"] = NAN
	var got: Variant = NetSnapshot.decode(NetSnapshot.pack(_whole(33, bad, {}), held), {30: held})
	assert_bool(got == null).is_true()


## The server sends a delta from what the person has acknowledged, and the whole snapshot before that.
func test_a_line_sends_whole_until_an_acknowledgement_and_a_delta_after() -> void:
	var line := NetSnapshot.Line.new()
	var own := _own()
	for i in 40:
		own["field_%d" % i] = float(i)
	var first := line.pack(_whole(30, own, {}))
	var second := line.pack(_whole(33, own, {}))
	assert_bool(absi(second.size() - first.size()) < 8).override_failure_message("still whole").is_true()
	line.ack(99)  # never sent: changes nothing
	assert_int(line.acked).is_equal(-1)
	line.ack(30)
	var third := line.pack(_whole(36, own, {}))
	assert_bool(third.size() < first.size() / 2).is_true()
