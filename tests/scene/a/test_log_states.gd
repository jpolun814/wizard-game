extends CreatureStage

## The play log marks every state that holds or harms a wizard, each with a letter of its own.


func test_each_state_has_its_letter_in_the_log() -> void:
	var wizard := _wizard(Vector2.ZERO)
	var log_keeper := MatchRecorder.new()
	await wait_physics_frames(2)
	assert_eq(log_keeper._flags(wizard), "-")
	wizard.tangle_time = 9.0
	assert_eq(log_keeper._flags(wizard), "T", "tangled")
	wizard.tangle_time = 0.0
	wizard.sink_time = 9.0
	assert_eq(log_keeper._flags(wizard), "Q", "mired")
	wizard.sink_time = 0.0
	wizard.fear_time = 9.0
	assert_eq(log_keeper._flags(wizard), "N", "on the run")
	wizard.fear_time = 0.0
	for ill: Array in [[Hemorrhage.new(), "I"], [Hex.new(), "X"]]:
		var node: Node2D = ill[0]
		node.set("target", wizard)
		if node is Hex:
			node.set("caster", _lab.player)
		_lab.add_child(node)
		await wait_physics_frames(2)
		assert_eq(log_keeper._flags(wizard), ill[1])
		node.free()
	log_keeper.free()
	wizard.free()
