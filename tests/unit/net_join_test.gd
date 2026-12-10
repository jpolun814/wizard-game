extends GdUnitTestSuite
## Layer: unit. The rules a connection meets at the door (NetJoin): a hello on this game's protocol is let in; another protocol, text
## that is not JSON, JSON that is not an object, and an empty hello are all refused; each connection's hidden id has the usual shape
## and no two are alike.


func _hello_of(text: String) -> PackedByteArray:
	return text.to_utf8_buffer()


func test_a_hello_on_this_protocol_is_let_in() -> void:
	assert_bool(NetJoin.accepts(NetJoin.hello())).is_true()


func test_a_hello_on_another_protocol_is_refused() -> void:
	var other := JSON.stringify({"protocol": NetJoin.PROTOCOL + 1})
	assert_bool(NetJoin.accepts(_hello_of(other))).is_false()


func test_a_hello_that_is_not_json_is_refused() -> void:
	assert_bool(NetJoin.accepts(_hello_of("hello there"))).is_false()


func test_json_that_is_not_an_object_is_refused() -> void:
	assert_bool(NetJoin.accepts(_hello_of("[1]"))).is_false()
	assert_bool(NetJoin.accepts(_hello_of("1"))).is_false()


func test_an_object_without_a_protocol_and_an_empty_hello_are_refused() -> void:
	assert_bool(NetJoin.accepts(_hello_of("{}"))).is_false()
	assert_bool(NetJoin.accepts(PackedByteArray())).is_false()


func test_a_protocol_number_given_as_text_is_refused() -> void:
	assert_bool(NetJoin.accepts(_hello_of(JSON.stringify({"protocol": str(NetJoin.PROTOCOL)})))).is_false()


func test_each_hidden_id_has_the_usual_shape_and_none_repeat() -> void:
	var seen := {}
	for n in 50:
		var id := NetJoin.new_uuid()
		var parts := id.split("-")
		assert_int(parts.size()).is_equal(5)
		assert_int(id.length()).is_equal(36)
		assert_bool(seen.has(id)).override_failure_message("a hidden id repeated: %s" % id).is_false()
		seen[id] = true
