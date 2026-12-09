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
