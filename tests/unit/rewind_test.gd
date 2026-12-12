extends GdUnitTestSuite
## Layer: unit (rules, no world). Rewind (scripts/wizard/rewind.gd) lets a replay ask a node as it
## was on the tick played over. Rules, not numbers.


class Ager:
	extends Node2D
	var age := 0.0

	func rewind_state() -> Dictionary:
		return {"age": age}

	func rewind_to(state: Dictionary) -> void:
		age = state["age"]


func _ager() -> Ager:
	var node := auto_free(Ager.new()) as Ager
	add_child(node)
	node.add_to_group("touchers")
	return node


func test_a_node_is_asked_as_it_was_on_the_tick_and_then_as_it_is() -> void:
	var node := _ager()
	for tick in range(1, 6):
		node.age = float(tick)
		Rewind.keep(get_tree(), tick)
	node.age = 9.0
	assert_bool(Rewind.at(node, 3)).is_true()
	assert_float(node.age).is_equal(3.0)
	Rewind.back(node)
	assert_float(node.age).is_equal(9.0)


func test_a_node_made_after_the_tick_had_no_hand_in_it() -> void:
	var node := _ager()
	node.set_meta(&"made_at", 10)
	assert_bool(Rewind.at(node, 7)).is_false()
	assert_bool(Rewind.at(node, 10)).is_false()
	assert_bool(Rewind.at(node, 11)).is_true()


func test_a_node_the_server_made_is_asked_as_it_is_for_a_tick_it_has_no_record_of() -> void:
	var node := _ager()
	node.age = 4.0
	assert_bool(Rewind.at(node, 2)).is_true()
	assert_float(node.age).is_equal(4.0)


func test_the_history_does_not_grow_without_end() -> void:
	var node := _ager()
	for tick in range(1, Rewind.KEPT * 2):
		Rewind.keep(get_tree(), tick)
	assert_int((node.get_meta(Rewind.HISTORY) as Dictionary).size()).is_less_equal(Rewind.KEPT)
